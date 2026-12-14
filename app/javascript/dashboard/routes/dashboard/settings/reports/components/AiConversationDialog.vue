<script setup>
/**
 * A conversa inteira, lida de dentro do relatório "Atendimentos da IA": cliente à
 * esquerda, IA e equipe à direita, notas internas destacadas e atividades no meio.
 * Só leitura; para responder, há o link para a conversa.
 */
import { nextTick, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AiAttendanceReportsAPI from 'dashboard/api/aiAttendanceReports';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import AttendanceRecordView from 'dashboard/components/widgets/conversation/AttendanceRecordView.vue';

const { t } = useI18n();

const dialog = ref(null);
const scroller = ref(null);
const conversation = ref(null);
const title = ref('');
const link = ref('');
const isLoading = ref(false);

const bubbleClass = message => {
  if (message.private) return 'bg-n-amber-3';
  if (message.role === 'customer') return 'bg-n-alpha-2';
  return message.role === 'ai' ? 'bg-n-blue-3' : 'bg-n-teal-3';
};

const senderOf = message =>
  message.sender ||
  t(`AI_ATTENDANCE_REPORTS.CONVERSATION.${message.role.toUpperCase()}`);

const open = async (row, url) => {
  title.value = `#${row.display_id} · ${row.contact || ''}`;
  link.value = url;
  conversation.value = null;
  isLoading.value = true;
  dialog.value.open();
  try {
    const { data } = await AiAttendanceReportsAPI.conversation(row.display_id);
    // Outra conversa pode ter sido aberta enquanto esta carregava.
    if (link.value !== url) return;
    conversation.value = data;
  } catch (error) {
    useAlert(t('AI_ATTENDANCE_REPORTS.CONVERSATION.ERROR'));
  } finally {
    isLoading.value = false;
  }
  await nextTick();
  if (scroller.value) scroller.value.scrollTop = 0;
};

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialog"
    width="3xl"
    :title="title"
    :cancel-button-label="t('AI_ATTENDANCE_REPORTS.CONVERSATION.CLOSE')"
    :show-confirm-button="false"
  >
    <router-link :to="link" class="text-sm text-n-blue-11">
      {{ t('AI_ATTENDANCE_REPORTS.CONVERSATION.OPEN_FULL') }}
    </router-link>
    <div v-if="isLoading" class="flex items-center justify-center p-8">
      <Spinner />
    </div>
    <div
      v-else-if="conversation"
      ref="scroller"
      class="flex flex-col gap-2 overflow-y-auto max-h-[60vh] min-w-0"
      data-testid="ai-conversation"
    >
      <div
        v-if="conversation.record"
        class="p-3 border rounded-xl border-n-weak bg-n-solid-1 shrink-0"
      >
        <AttendanceRecordView
          :record="conversation.record"
          :handoff="conversation.handoff"
        />
      </div>
      <template v-for="message in conversation.messages" :key="message.id">
        <p
          v-if="message.role === 'activity'"
          class="m-0 text-xs text-center text-n-slate-10"
        >
          {{ message.content }} · {{ message.created_at }}
        </p>
        <div
          v-else
          class="flex flex-col max-w-[85%] gap-1 px-3 py-2 rounded-xl text-n-slate-12"
          :class="[
            bubbleClass(message),
            message.role === 'customer' ? 'self-start' : 'self-end',
          ]"
        >
          <span class="text-xs font-medium text-n-slate-11">
            {{ senderOf(message) }}
            <template v-if="message.private">
              · {{ t('AI_ATTENDANCE_REPORTS.CONVERSATION.PRIVATE') }}
            </template>
          </span>
          <p
            v-if="message.content"
            class="m-0 text-sm break-words whitespace-pre-wrap"
          >
            {{ message.content }}
          </p>
          <template
            v-for="(attachment, index) in message.attachments"
            :key="index"
          >
            <a
              v-if="attachment.type === 'image'"
              :href="attachment.url"
              target="_blank"
              rel="noopener noreferrer"
            >
              <img
                :src="attachment.url"
                :alt="attachment.name"
                class="rounded-lg max-h-48"
              />
            </a>
            <audio
              v-else-if="attachment.type === 'audio'"
              :src="attachment.url"
              controls
              preload="none"
              class="w-72 max-w-full"
            />
            <a
              v-else
              :href="attachment.url"
              target="_blank"
              rel="noopener noreferrer"
              class="text-sm underline text-n-blue-11 break-all"
            >
              {{ attachment.name || attachment.type }}
            </a>
            <p
              v-if="attachment.transcript"
              class="m-0 text-sm italic text-n-slate-11"
            >
              {{ attachment.transcript }}
            </p>
          </template>
          <span class="text-xs text-n-slate-10">{{ message.created_at }}</span>
        </div>
      </template>
    </div>
  </Dialog>
</template>
