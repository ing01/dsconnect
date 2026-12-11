<script setup>
// Teste do Agente de atendimento: conversa com o agente como um cliente da
// empresa escolhida. O servidor so' repassa ao agente e devolve a resposta;
// nada e' gravado nem executado (ver AttendantAgent::Playground).
import { ref, computed, nextTick } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import AgentBotsAPI from 'dashboard/api/agentBots';
import CompanyAPI from 'dashboard/api/companies';
import { createLatestRequestGuard } from 'dashboard/helper/latestRequest';

const props = defineProps({
  bot: { type: Object, default: () => ({}) },
});

const { t } = useI18n();

const suggestions = computed(() => [
  t('AGENT_BOTS.PLAYGROUND.SUGGESTION_LIST.QUESTION'),
  t('AGENT_BOTS.PLAYGROUND.SUGGESTION_LIST.HUMAN'),
  t('AGENT_BOTS.PLAYGROUND.SUGGESTION_LIST.TICKET'),
  t('AGENT_BOTS.PLAYGROUND.SUGGESTION_LIST.OFF_TOPIC'),
  t('AGENT_BOTS.PLAYGROUND.SUGGESTION_LIST.OTHER_COMPANY'),
]);

const dialogRef = ref(null);
const listRef = ref(null);
const messages = ref([]);
const newMessage = ref('');
const isLoading = ref(false);
const companyId = ref('');
const companyOptions = ref([]);
const companiesById = ref({});
const fileInputRef = ref(null);
// Imagem do cliente (anexada ou colada com Ctrl+V): vai ao agente antes do texto.
const imageFile = ref(null);
const imagePreview = ref('');

// Mesmas regras do agente (AttendantAgent::Images): o resto ele recusaria.
const IMAGE_TYPES = ['image/png', 'image/jpeg', 'image/gif', 'image/webp'];
const IMAGE_MAX_BYTES = 3.5 * 1024 * 1024;

const clearImage = () => {
  imageFile.value = null;
  imagePreview.value = '';
  if (fileInputRef.value) fileInputRef.value.value = '';
};

const setImage = file => {
  if (!file) return;
  if (!IMAGE_TYPES.includes(file.type) || file.size > IMAGE_MAX_BYTES) {
    useAlert(t('AGENT_BOTS.PLAYGROUND.IMAGE_INVALID'));
    return;
  }
  imageFile.value = file;
  imagePreview.value = URL.createObjectURL(file);
};

const onFileChange = event => {
  setImage(event.target.files?.[0]);
  if (fileInputRef.value) fileInputRef.value.value = '';
};

const onPaste = event => {
  const file = Array.from(event.clipboardData?.files || []).find(item =>
    item.type.startsWith('image/')
  );
  if (!file) return;
  event.preventDefault();
  setImage(file);
};

const newSessionId = () =>
  `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`;
const sessionId = ref(newSessionId());

const selectedCompany = computed(() => companiesById.value[companyId.value]);

const toCompanyOption = company => ({
  label: company.name,
  badge: company.codigo || undefined,
  value: company.id,
});

const companiesGuard = createLatestRequestGuard();
const fetchCompanies = async query => {
  const token = companiesGuard.next();
  try {
    const {
      data: { payload },
    } = query
      ? await CompanyAPI.search(query)
      : await CompanyAPI.get({ page: 1 });
    if (!companiesGuard.isLatest(token)) return;
    (payload || []).forEach(company => {
      companiesById.value[company.id] = company;
    });
    companyOptions.value = (payload || []).map(toCompanyOption);
  } catch {
    if (!companiesGuard.isLatest(token)) return;
    companyOptions.value = [];
  }
};
const handleCompanyOpen = () => fetchCompanies('');
const handleCompanySearch = useDebounceFn(
  query => fetchCompanies(query?.trim() || ''),
  300
);

const scrollToBottom = async () => {
  await nextTick();
  if (listRef.value) listRef.value.scrollTop = listRef.value.scrollHeight;
};

// O agente guarda o contexto pela sessao: recomecar limpa la' e abre outra.
const resetConversation = () => {
  if (messages.value.length && props.bot?.id) {
    AgentBotsAPI.playgroundReset(props.bot.id, sessionId.value).catch(() => {});
  }
  messages.value = [];
  newMessage.value = '';
  clearImage();
  sessionId.value = newSessionId();
};

const onCompanyChange = value => {
  companyId.value = value;
  resetConversation();
};

const historyForApi = () =>
  messages.value
    .filter(message => !message.error)
    .map(message => ({
      role: message.sender === 'customer' ? 'customer' : 'assistant',
      // So' imagem: o agente ja' a tem no contexto do chat; aqui so' marca o turno.
      text: message.content || (message.image ? '[imagem]' : ''),
    }));

// O servidor roda o teste em segundo plano; aqui a tela busca o resultado ate
// ele ficar pronto. O limite cobre o tempo maximo do agente (120 s) com folga.
const POLL_INTERVAL_MS = 1500;
const POLL_LIMIT_MS = 150000;
const wait = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });

class PlaygroundError extends Error {}

const waitForResult = async (requestId, session) => {
  const startedAt = Date.now();
  while (Date.now() - startedAt < POLL_LIMIT_MS) {
    // eslint-disable-next-line no-await-in-loop
    await wait(POLL_INTERVAL_MS);
    // Recomecou ou fechou no meio: a resposta antiga nao interessa mais.
    if (session !== sessionId.value) return null;
    // eslint-disable-next-line no-await-in-loop
    const { data } = await AgentBotsAPI.playgroundResult(
      props.bot.id,
      requestId
    );
    if (data.status === 'done') return data.data;
    if (data.status === 'error') throw new PlaygroundError(data.error);
  }
  throw new PlaygroundError(t('AGENT_BOTS.PLAYGROUND.SEND_ERROR'));
};

const sendMessage = async text => {
  const content = (text ?? newMessage.value).trim();
  // Sugestao clicada vai sem a imagem anexada.
  const image = text === undefined ? imageFile.value : null;
  const preview = image ? imagePreview.value : '';
  if ((!content && !image) || isLoading.value) return;

  const history = historyForApi();
  messages.value.push({ sender: 'customer', content, image: preview });
  newMessage.value = '';
  if (image) {
    imageFile.value = null;
    imagePreview.value = '';
  }
  scrollToBottom();

  isLoading.value = true;
  const session = sessionId.value;
  try {
    const {
      data: { request_id: requestId },
    } = await AgentBotsAPI.playground(props.bot.id, {
      sessionId: session,
      companyId: companyId.value,
      text: content,
      history,
      image,
    });
    const data = await waitForResult(requestId, session);
    if (!data) return;
    messages.value.push({
      sender: 'agent',
      content: data.reply,
      handoff: data.handoff,
      handoffQueue: data.handoff_queue,
      actions: (data.actions || []).filter(action => action.type !== 'handoff'),
      lookups: data.knowledge_lookups || [],
      durationMs: data.meta?.durationMs,
    });
  } catch (error) {
    if (session !== sessionId.value) return;
    messages.value.pop();
    newMessage.value = content;
    if (image) {
      imageFile.value = image;
      imagePreview.value = preview;
    }
    useAlert(
      (error instanceof PlaygroundError && error.message) ||
        error?.response?.data?.error ||
        t('AGENT_BOTS.PLAYGROUND.SEND_ERROR')
    );
  } finally {
    isLoading.value = false;
    scrollToBottom();
  }
};

const handleEnter = event => {
  if (event.isComposing) return;
  event.preventDefault();
  sendMessage();
};

const handoffText = message => {
  const asked = message.handoff?.queue || message.handoff?.queueName;
  const queue =
    message.handoffQueue?.name || t('AGENT_BOTS.PLAYGROUND.HANDOFF_NO_QUEUE');
  const suffix = asked
    ? ` (${t('AGENT_BOTS.PLAYGROUND.HANDOFF_ASKED', { queue: asked })})`
    : '';
  return t('AGENT_BOTS.PLAYGROUND.HANDOFF', { queue }) + suffix;
};

const actionLabel = action =>
  [action.type, action.status].filter(Boolean).join(' · ');

const open = () => {
  messages.value = [];
  newMessage.value = '';
  companyId.value = '';
  sessionId.value = newSessionId();
  dialogRef.value?.open();
};

const onClose = () => resetConversation();

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="3xl"
    :title="t('AGENT_BOTS.PLAYGROUND.TITLE', { name: bot?.name || '' })"
    :description="t('AGENT_BOTS.PLAYGROUND.DESCRIPTION')"
    :show-cancel-button="false"
    :show-confirm-button="false"
    @close="onClose"
  >
    <div class="flex flex-col gap-4 min-w-0">
      <div class="flex flex-col gap-1.5">
        <label class="text-xs font-medium text-n-slate-12">
          {{ t('AGENT_BOTS.PLAYGROUND.COMPANY') }}
        </label>
        <div class="flex items-center gap-2">
          <ComboBox
            :model-value="companyId"
            :options="companyOptions"
            :display-label="selectedCompany?.name || ''"
            :placeholder="t('AGENT_BOTS.PLAYGROUND.COMPANY_NONE')"
            :search-placeholder="t('AGENT_BOTS.PLAYGROUND.COMPANY_SEARCH')"
            use-api-results
            class="flex-1 min-w-0"
            @open="handleCompanyOpen"
            @search="handleCompanySearch"
            @update:model-value="onCompanyChange"
          />
          <Button
            v-tooltip.top="t('AGENT_BOTS.PLAYGROUND.RESET')"
            type="button"
            icon="i-lucide-rotate-ccw"
            slate
            faded
            sm
            :aria-label="t('AGENT_BOTS.PLAYGROUND.RESET')"
            @click="resetConversation"
          />
        </div>
        <p
          v-if="selectedCompany && selectedCompany.duerules_client"
          class="mb-0 text-xs text-n-slate-11"
        >
          {{
            t('AGENT_BOTS.PLAYGROUND.DUERULES', {
              name: selectedCompany.duerules_client,
            })
          }}
        </p>
        <p v-else-if="selectedCompany" class="mb-0 text-xs text-n-amber-11">
          {{ t('AGENT_BOTS.PLAYGROUND.DUERULES_MISSING') }}
        </p>
      </div>

      <div
        ref="listRef"
        class="flex flex-col gap-4 h-[22rem] overflow-y-auto rounded-xl border border-n-weak bg-n-background p-4"
      >
        <div
          v-if="!messages.length && !isLoading"
          class="flex flex-col gap-2 m-auto items-center text-center"
        >
          <span class="text-xs text-n-slate-11">
            {{ t('AGENT_BOTS.PLAYGROUND.SUGGESTIONS') }}
          </span>
          <div class="flex flex-wrap justify-center gap-2">
            <button
              v-for="suggestion in suggestions"
              :key="suggestion"
              type="button"
              class="px-3 py-1.5 text-xs rounded-full border border-n-weak text-n-slate-12 hover:bg-n-alpha-2"
              @click="sendMessage(suggestion)"
            >
              {{ suggestion }}
            </button>
          </div>
        </div>

        <div
          v-for="(message, index) in messages"
          :key="index"
          class="flex flex-col gap-1 max-w-[85%]"
          :class="
            message.sender === 'customer'
              ? 'self-end items-end'
              : 'self-start items-start'
          "
        >
          <span class="text-xs text-n-slate-10">
            {{
              message.sender === 'customer'
                ? t('AGENT_BOTS.PLAYGROUND.CUSTOMER')
                : t('AGENT_BOTS.PLAYGROUND.AGENT')
            }}
          </span>
          <img
            v-if="message.image"
            :src="message.image"
            :alt="t('AGENT_BOTS.PLAYGROUND.IMAGE_ALT')"
            class="max-h-40 max-w-full rounded-xl border border-n-weak object-contain"
          />
          <div
            v-if="message.content || message.sender === 'agent'"
            class="px-3 py-2 text-sm text-n-slate-12 whitespace-pre-wrap [overflow-wrap:anywhere] rounded-xl"
            :class="
              message.sender === 'customer'
                ? 'bg-n-solid-blue rounded-br-sm'
                : 'bg-n-solid-iris rounded-bl-sm'
            "
          >
            {{ message.content || t('AGENT_BOTS.PLAYGROUND.EMPTY_REPLY') }}
          </div>
          <div
            v-if="message.sender === 'agent'"
            class="flex flex-col gap-0.5 text-xs text-n-slate-11"
          >
            <span>
              {{
                message.lookups.length
                  ? t('AGENT_BOTS.PLAYGROUND.LOOKUPS', {
                      list: message.lookups.join(', '),
                    })
                  : t('AGENT_BOTS.PLAYGROUND.NO_LOOKUPS')
              }}
              <template v-if="message.durationMs">
                {{
                  t('AGENT_BOTS.PLAYGROUND.DURATION', {
                    seconds: Math.round(message.durationMs / 100) / 10,
                  })
                }}
              </template>
            </span>
            <span v-if="message.handoff" class="font-medium text-n-amber-11">
              {{ handoffText(message) }}
            </span>
            <span v-if="message.handoff?.reason">
              {{
                t('AGENT_BOTS.PLAYGROUND.HANDOFF_REASON', {
                  reason: message.handoff.reason,
                })
              }}
            </span>
            <span v-if="message.actions.length">
              {{
                t('AGENT_BOTS.PLAYGROUND.ACTIONS', {
                  list: message.actions.map(actionLabel).join(', '),
                })
              }}
            </span>
          </div>
        </div>

        <div v-if="isLoading" class="self-start text-xs text-n-slate-11">
          {{ t('AGENT_BOTS.PLAYGROUND.THINKING') }}
        </div>
      </div>

      <div
        v-if="imagePreview"
        class="flex items-center gap-2 self-start rounded-xl border border-n-weak p-1.5"
      >
        <img
          :src="imagePreview"
          :alt="t('AGENT_BOTS.PLAYGROUND.IMAGE_ALT')"
          class="size-12 rounded-lg object-cover"
        />
        <span class="max-w-[14rem] truncate text-xs text-n-slate-11">
          {{ imageFile?.name }}
        </span>
        <Button
          v-tooltip.top="t('AGENT_BOTS.PLAYGROUND.REMOVE_IMAGE')"
          type="button"
          icon="i-lucide-x"
          slate
          ghost
          xs
          :aria-label="t('AGENT_BOTS.PLAYGROUND.REMOVE_IMAGE')"
          @click="clearImage"
        />
      </div>

      <div
        class="flex items-center gap-2 rounded-xl bg-n-background outline outline-1 outline-n-weak p-2"
      >
        <input
          ref="fileInputRef"
          type="file"
          :accept="IMAGE_TYPES.join(',')"
          class="hidden"
          data-test="playground-image-input"
          @change="onFileChange"
        />
        <Button
          v-tooltip.top="t('AGENT_BOTS.PLAYGROUND.ATTACH_IMAGE')"
          type="button"
          icon="i-lucide-image-plus"
          slate
          ghost
          sm
          :aria-label="t('AGENT_BOTS.PLAYGROUND.ATTACH_IMAGE')"
          :disabled="isLoading"
          @click="fileInputRef?.click()"
        />
        <input
          v-model="newMessage"
          class="flex-1 mb-0 bg-transparent border-none text-sm text-n-slate-12 placeholder:text-n-slate-10 focus:outline-none"
          :placeholder="t('AGENT_BOTS.PLAYGROUND.PLACEHOLDER')"
          :disabled="isLoading"
          @keydown.enter.exact="handleEnter"
          @paste="onPaste"
        />
        <Button
          type="button"
          icon="i-lucide-send"
          ghost
          sm
          :aria-label="t('AGENT_BOTS.PLAYGROUND.SEND')"
          :disabled="(!newMessage.trim() && !imageFile) || isLoading"
          :is-loading="isLoading"
          @click="sendMessage()"
        />
      </div>
    </div>
  </Dialog>
</template>
