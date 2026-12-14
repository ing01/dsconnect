<script setup>
import { ref, computed, reactive, watch, onMounted } from 'vue';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import { required, requiredIf, helpers, url } from '@vuelidate/validators';
import { useVuelidate } from '@vuelidate/core';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { useToggle } from '@vueuse/core';

import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import AccessToken from 'dashboard/routes/dashboard/settings/profile/AccessToken.vue';
import {
  attendantConfigFromBot,
  attendantPayload,
  needsUrl,
  isAgentUrl,
} from './attendantAgentConfig';

const props = defineProps({
  type: {
    type: String,
    default: 'create',
    validator: value => ['create', 'edit'].includes(value),
  },
  selectedBot: {
    type: Object,
    default: () => ({}),
  },
});

const MODAL_TYPES = {
  CREATE: 'create',
  EDIT: 'edit',
};

const store = useStore();
const { t } = useI18n();
const dialogRef = ref(null);
const uiFlags = useMapGetter('agentBots/getUIFlags');

const formState = reactive({
  botName: '',
  botDescription: '',
  botUrl: '',
  botType: 'webhook',
  conversationFlowId: null,
  botAvatar: null,
  botAvatarUrl: '',
  ...attendantConfigFromBot(),
});

// Agente de atendimento: Mesa/Estagio dos chamados e Fila padrao do handoff.
const teams = useMapGetter('teams/getTeams');
const queues = useMapGetter('queues/getQueues');
const ticketColumns = computed(() =>
  formState.ticketTeamId
    ? store.getters['ticketColumns/getColumns'](formState.ticketTeamId) || []
    : []
);
const activeQueues = computed(() =>
  (queues.value || []).filter(
    queue =>
      queue.active ||
      queue.id === formState.defaultQueueId ||
      queue.id === formState.holdingQueueId
  )
);
watch(
  () => formState.ticketTeamId,
  teamId => {
    if (teamId) store.dispatch('ticketColumns/fetchColumns', teamId);
  }
);

const conversationFlows = useMapGetter(
  'conversationFlows/getConversationFlows'
);
onMounted(() => {
  store.dispatch('conversationFlows/get');
  store.dispatch('teams/get');
  store.dispatch('queues/get');
});

const [showAccessToken, toggleAccessToken] = useToggle();
const accessToken = ref('');
const botSecret = ref('');

const v$ = useVuelidate(
  {
    botName: {
      required: helpers.withMessage(
        () => t('AGENT_BOTS.FORM.ERRORS.NAME'),
        required
      ),
    },
    botUrl: {
      required: helpers.withMessage(
        () => t('AGENT_BOTS.FORM.ERRORS.URL'),
        requiredIf(() => needsUrl(formState.botType))
      ),
      url: helpers.withMessage(
        () => t('AGENT_BOTS.FORM.ERRORS.VALID_URL'),
        value => {
          if (!needsUrl(formState.botType) || !value) return true;
          return formState.botType === 'attendant'
            ? isAgentUrl(value)
            : url(value);
        }
      ),
    },
    conversationFlowId: {
      required: helpers.withMessage(
        () => t('AGENT_BOTS.FORM.ERRORS.FLOW'),
        requiredIf(() => formState.botType === 'flow')
      ),
    },
  },
  formState
);

const isLoading = computed(() =>
  props.type === MODAL_TYPES.CREATE
    ? uiFlags.value.isCreating
    : uiFlags.value.isUpdating
);

const dialogTitle = computed(() => {
  if (showAccessToken.value) {
    return t('AGENT_BOTS.ACCESS_TOKEN.TITLE');
  }

  return props.type === MODAL_TYPES.CREATE
    ? t('AGENT_BOTS.ADD.TITLE')
    : t('AGENT_BOTS.EDIT.TITLE');
});

const dialogDescription = computed(() => {
  if (showAccessToken.value) {
    return t('AGENT_BOTS.ACCESS_TOKEN.DESCRIPTION');
  }
  return '';
});

const confirmButtonLabel = computed(() =>
  props.type === MODAL_TYPES.CREATE
    ? t('AGENT_BOTS.FORM.CREATE')
    : t('AGENT_BOTS.FORM.UPDATE')
);

const botNameError = computed(() =>
  v$.value.botName.$error ? v$.value.botName.$errors[0]?.$message : ''
);

const botUrlError = computed(() =>
  v$.value.botUrl.$error ? v$.value.botUrl.$errors[0]?.$message : ''
);

const showAccessTokenInput = computed(
  () =>
    showAccessToken.value ||
    props.type === MODAL_TYPES.EDIT ||
    accessToken.value
);

const resetForm = () => {
  Object.assign(formState, {
    botName: '',
    botDescription: '',
    botUrl: '',
    botType: 'webhook',
    conversationFlowId: null,
    botAvatar: null,
    botAvatarUrl: '',
    ...attendantConfigFromBot(),
  });
  v$.value.$reset();
};

const handleImageUpload = ({ file, url: avatarUrl }) => {
  formState.botAvatar = file;
  formState.botAvatarUrl = avatarUrl;
};

const handleAvatarDelete = async () => {
  if (props.selectedBot?.id) {
    try {
      await store.dispatch(
        'agentBots/deleteAgentBotAvatar',
        props.selectedBot.id
      );
      formState.botAvatar = null;
      formState.botAvatarUrl = '';
      useAlert(t('AGENT_BOTS.AVATAR.SUCCESS_DELETE'));
    } catch (error) {
      useAlert(t('AGENT_BOTS.AVATAR.ERROR_DELETE'));
    }
  } else {
    formState.botAvatar = null;
    formState.botAvatarUrl = '';
  }
};

const handleSubmit = async () => {
  v$.value.$touch();
  if (v$.value.$invalid) return;
  if (showAccessToken.value) return;

  const botData = {
    name: formState.botName,
    description: formState.botDescription,
    outgoing_url: needsUrl(formState.botType) ? formState.botUrl : '',
    bot_type: formState.botType,
    conversation_flow_id:
      formState.botType === 'flow' ? formState.conversationFlowId : null,
    avatar: formState.botAvatar,
    ...attendantPayload(formState),
  };

  const isCreate = props.type === MODAL_TYPES.CREATE;

  try {
    const actionPayload = isCreate
      ? botData
      : { id: props.selectedBot.id, data: botData };

    const response = await store.dispatch(
      `agentBots/${isCreate ? 'create' : 'update'}`,
      actionPayload
    );

    const alertKey = isCreate
      ? t('AGENT_BOTS.ADD.API.SUCCESS_MESSAGE')
      : t('AGENT_BOTS.EDIT.API.SUCCESS_MESSAGE');
    useAlert(alertKey);

    // Show access token and secret after creation
    if (isCreate) {
      const {
        access_token: responseAccessToken,
        secret: responseSecret,
        id,
      } = response || {};

      if (id && responseAccessToken) {
        accessToken.value = responseAccessToken;
        botSecret.value = responseSecret || '';
        toggleAccessToken(true);
      } else {
        accessToken.value = '';
        botSecret.value = '';
        dialogRef.value.close();
      }
    } else {
      dialogRef.value.close();
    }

    resetForm();
  } catch (error) {
    const errorKey = isCreate
      ? t('AGENT_BOTS.ADD.API.ERROR_MESSAGE')
      : t('AGENT_BOTS.EDIT.API.ERROR_MESSAGE');
    useAlert(errorKey);
  }
};

const initializeForm = () => {
  if (props.selectedBot && Object.keys(props.selectedBot).length) {
    const {
      name,
      description,
      outgoing_url: botUrl,
      thumbnail,
      bot_config: botConfig,
      access_token: botAccessToken,
      secret: botSecretValue,
      bot_type: botType,
      conversation_flow_id: conversationFlowId,
    } = props.selectedBot;
    formState.botName = name || '';
    formState.botDescription = description || '';
    formState.botUrl = botUrl || botConfig?.webhook_url || '';
    formState.botType = botType || 'webhook';
    formState.conversationFlowId = conversationFlowId || null;
    formState.botAvatarUrl = thumbnail || '';
    Object.assign(formState, attendantConfigFromBot(props.selectedBot));

    if (props.type === MODAL_TYPES.EDIT) {
      if (botAccessToken) accessToken.value = botAccessToken;
      if (botSecretValue) botSecret.value = botSecretValue;
    }
  } else {
    resetForm();
  }
};

const onCopyToken = async value => {
  await copyTextToClipboard(value);
  useAlert(t('AGENT_BOTS.ACCESS_TOKEN.COPY_SUCCESSFUL'));
};

const onCopySecret = async value => {
  await copyTextToClipboard(value || botSecret.value);
  useAlert(t('AGENT_BOTS.SECRET.COPY_SUCCESS'));
};

const onResetSecret = async () => {
  const response = await store.dispatch(
    'agentBots/resetSecret',
    props.selectedBot.id
  );
  if (response) {
    botSecret.value = response.secret;
    useAlert(t('AGENT_BOTS.SECRET.RESET_SUCCESS'));
  } else {
    useAlert(t('AGENT_BOTS.SECRET.RESET_ERROR'));
  }
};

const onResetToken = async () => {
  const response = await store.dispatch(
    'agentBots/resetAccessToken',
    props.selectedBot.id
  );
  if (response) {
    accessToken.value = response.access_token;
    useAlert(t('AGENT_BOTS.ACCESS_TOKEN.RESET_SUCCESS'));
  } else {
    useAlert(t('AGENT_BOTS.ACCESS_TOKEN.RESET_ERROR'));
  }
};

const closeModal = () => {
  if (!showAccessToken.value) v$.value?.$reset();
  accessToken.value = '';
  botSecret.value = '';
  toggleAccessToken(false);
};

const onClickClose = () => {
  closeModal();
  dialogRef.value.close();
};

watch(() => props.selectedBot, initializeForm, { immediate: true, deep: true });

defineExpose({ dialogRef });
</script>

<template>
  <Dialog
    ref="dialogRef"
    type="edit"
    :title="dialogTitle"
    :description="dialogDescription"
    :show-cancel-button="false"
    :show-confirm-button="false"
    overflow-y-auto
    @close="closeModal"
  >
    <form class="flex flex-col gap-4" @submit.prevent="handleSubmit">
      <div
        v-if="!showAccessToken || type === MODAL_TYPES.EDIT"
        class="flex flex-col gap-4"
      >
        <div class="mb-2 flex flex-col items-start">
          <span class="mb-2 text-sm font-medium text-n-slate-12">
            {{ $t('AGENT_BOTS.FORM.AVATAR.LABEL') }}
          </span>
          <Avatar
            :src="formState.botAvatarUrl"
            :name="formState.botName"
            :size="68"
            allow-upload
            icon-name="i-lucide-bot-message-square"
            @upload="handleImageUpload"
            @delete="handleAvatarDelete"
          />
        </div>

        <Input
          id="bot-name"
          v-model="formState.botName"
          :label="$t('AGENT_BOTS.FORM.NAME.LABEL')"
          :placeholder="$t('AGENT_BOTS.FORM.NAME.PLACEHOLDER')"
          :message="botNameError"
          :message-type="botNameError ? 'error' : 'info'"
          @blur="v$.botName.$touch()"
        />

        <TextArea
          id="bot-description"
          v-model="formState.botDescription"
          :label="$t('AGENT_BOTS.FORM.DESCRIPTION.LABEL')"
          :placeholder="$t('AGENT_BOTS.FORM.DESCRIPTION.PLACEHOLDER')"
        />

        <div class="flex flex-col gap-1">
          <label class="mb-0.5 text-sm font-medium text-n-slate-12">
            {{ $t('AGENT_BOTS.FORM.BOT_TYPE.LABEL') }}
          </label>
          <select v-model="formState.botType">
            <option value="webhook">
              {{ $t('AGENT_BOTS.FORM.BOT_TYPE.WEBHOOK') }}
            </option>
            <option value="flow">
              {{ $t('AGENT_BOTS.FORM.BOT_TYPE.FLOW') }}
            </option>
            <option value="attendant">
              {{ $t('AGENT_BOTS.FORM.BOT_TYPE.ATTENDANT') }}
            </option>
          </select>
        </div>

        <Input
          v-if="needsUrl(formState.botType)"
          id="bot-url"
          v-model="formState.botUrl"
          :label="
            formState.botType === 'attendant'
              ? $t('AGENT_BOTS.FORM.ATTENDANT.URL')
              : $t('AGENT_BOTS.FORM.WEBHOOK_URL.LABEL')
          "
          :placeholder="$t('AGENT_BOTS.FORM.WEBHOOK_URL.PLACEHOLDER')"
          :message="botUrlError"
          :message-type="botUrlError ? 'error' : 'info'"
          @blur="v$.botUrl.$touch()"
        />

        <!-- Agente de atendimento: token fixo, tempo de espera, Mesa/Estagio dos
             chamados que o DSConnect abre por ele e a Fila padrao do handoff. -->
        <div
          v-if="formState.botType === 'attendant'"
          class="flex flex-col gap-4"
          data-testid="attendant-config"
        >
          <p class="text-sm text-n-slate-11">
            {{ $t('AGENT_BOTS.FORM.ATTENDANT.HELP') }}
          </p>
          <Input
            id="bot-auth-token"
            v-model="formState.authToken"
            type="password"
            autocomplete="new-password"
            :label="$t('AGENT_BOTS.FORM.ATTENDANT.TOKEN')"
            :placeholder="
              formState.authTokenConfigured
                ? $t('AGENT_BOTS.FORM.ATTENDANT.TOKEN_KEEP')
                : $t('AGENT_BOTS.FORM.ATTENDANT.TOKEN_PLACEHOLDER')
            "
          />
          <Input
            id="bot-timeout"
            v-model="formState.timeoutSeconds"
            type="number"
            min="5"
            max="120"
            :label="$t('AGENT_BOTS.FORM.ATTENDANT.TIMEOUT')"
            :message="$t('AGENT_BOTS.FORM.ATTENDANT.TIMEOUT_HELP')"
          />
          <div class="flex flex-col gap-1">
            <label class="mb-0.5 text-sm font-medium text-n-slate-12">
              {{ $t('AGENT_BOTS.FORM.ATTENDANT.DEFAULT_QUEUE') }}
            </label>
            <select v-model="formState.defaultQueueId">
              <option :value="null">
                {{ $t('AGENT_BOTS.FORM.ATTENDANT.DEFAULT_QUEUE_NONE') }}
              </option>
              <option
                v-for="queue in activeQueues"
                :key="queue.id"
                :value="queue.id"
              >
                {{ queue.name }}
              </option>
            </select>
            <span class="text-xs text-n-slate-11">
              {{ $t('AGENT_BOTS.FORM.ATTENDANT.DEFAULT_QUEUE_HELP') }}
            </span>
          </div>
          <div class="flex flex-col gap-1">
            <label class="mb-0.5 text-sm font-medium text-n-slate-12">
              {{ $t('AGENT_BOTS.FORM.ATTENDANT.HOLDING_QUEUE') }}
            </label>
            <select v-model="formState.holdingQueueId">
              <option :value="null">
                {{ $t('AGENT_BOTS.FORM.ATTENDANT.HOLDING_QUEUE_NONE') }}
              </option>
              <option
                v-for="queue in activeQueues"
                :key="queue.id"
                :value="queue.id"
              >
                {{ queue.name }}
              </option>
            </select>
            <span class="text-xs text-n-slate-11">
              {{ $t('AGENT_BOTS.FORM.ATTENDANT.HOLDING_QUEUE_HELP') }}
            </span>
          </div>
          <div class="flex flex-col gap-1">
            <label class="mb-0.5 text-sm font-medium text-n-slate-12">
              {{ $t('AGENT_BOTS.FORM.ATTENDANT.TICKET_TEAM') }}
            </label>
            <select v-model="formState.ticketTeamId">
              <option :value="null">
                {{ $t('AGENT_BOTS.FORM.ATTENDANT.NONE') }}
              </option>
              <option v-for="team in teams" :key="team.id" :value="team.id">
                {{ team.name }}
              </option>
            </select>
          </div>
          <div class="flex flex-col gap-1">
            <label class="mb-0.5 text-sm font-medium text-n-slate-12">
              {{ $t('AGENT_BOTS.FORM.ATTENDANT.TICKET_COLUMN') }}
            </label>
            <select
              v-model="formState.ticketColumnId"
              :disabled="!formState.ticketTeamId"
            >
              <option :value="null">
                {{ $t('AGENT_BOTS.FORM.ATTENDANT.FIRST_COLUMN') }}
              </option>
              <option
                v-for="column in ticketColumns"
                :key="column.id"
                :value="column.id"
              >
                {{ column.name }}
              </option>
            </select>
            <span class="text-xs text-n-slate-11">
              {{ $t('AGENT_BOTS.FORM.ATTENDANT.TICKET_HELP') }}
            </span>
          </div>
          <div class="flex flex-col gap-1">
            <label class="mb-0.5 text-sm font-medium text-n-slate-12">
              {{ $t('AGENT_BOTS.FORM.ATTENDANT.HANDOFF_COLUMN') }}
            </label>
            <select
              v-model="formState.handoffColumnId"
              :disabled="!formState.ticketTeamId"
            >
              <option :value="null">
                {{ $t('AGENT_BOTS.FORM.ATTENDANT.HANDOFF_COLUMN_NONE') }}
              </option>
              <option
                v-for="column in ticketColumns"
                :key="column.id"
                :value="column.id"
              >
                {{ column.name }}
              </option>
            </select>
            <span class="text-xs text-n-slate-11">
              {{ $t('AGENT_BOTS.FORM.ATTENDANT.HANDOFF_COLUMN_HELP') }}
            </span>
          </div>
        </div>

        <div v-if="formState.botType === 'flow'" class="flex flex-col gap-1">
          <label class="mb-0.5 text-sm font-medium text-n-slate-12">
            {{ $t('AGENT_BOTS.FORM.CONVERSATION_FLOW.LABEL') }}
          </label>
          <select v-model="formState.conversationFlowId">
            <option :value="null" disabled>
              {{ $t('AGENT_BOTS.FORM.CONVERSATION_FLOW.PLACEHOLDER') }}
            </option>
            <option
              v-for="flow in conversationFlows"
              :key="flow.id"
              :value="flow.id"
            >
              {{ flow.name }}
            </option>
          </select>
          <router-link
            :to="{ name: 'conversation_flows_list' }"
            class="text-sm text-n-blue-11"
          >
            {{ $t('AGENT_BOTS.FORM.CONVERSATION_FLOW.MANAGE_LINK') }}
          </router-link>
        </div>
      </div>

      <div
        v-if="botSecret && type === MODAL_TYPES.EDIT"
        class="flex flex-col gap-1"
      >
        <label class="mb-0.5 text-sm font-medium text-n-slate-12">
          {{ $t('AGENT_BOTS.SECRET.LABEL') }}
        </label>
        <AccessToken
          :value="botSecret"
          @on-copy="onCopySecret"
          @on-reset="onResetSecret"
        />
      </div>

      <div v-if="showAccessTokenInput" class="flex flex-col gap-1">
        <label
          v-if="type === MODAL_TYPES.EDIT"
          class="mb-0.5 text-sm font-medium text-n-slate-12"
        >
          {{ $t('AGENT_BOTS.ACCESS_TOKEN.TITLE') }}
        </label>
        <AccessToken
          v-if="type === MODAL_TYPES.EDIT"
          :value="accessToken"
          @on-copy="onCopyToken"
          @on-reset="onResetToken"
        />
        <AccessToken
          v-else
          :value="accessToken"
          :show-reset-button="false"
          @on-copy="onCopyToken"
        />
      </div>

      <div
        v-if="botSecret && showAccessToken && type === MODAL_TYPES.CREATE"
        class="flex flex-col gap-1"
      >
        <p class="text-sm text-n-slate-11">
          {{ $t('AGENT_BOTS.SECRET.CREATED_DESC') }}
        </p>
        <label class="mb-0.5 text-sm font-medium text-n-slate-12">
          {{ $t('AGENT_BOTS.SECRET.LABEL') }}
        </label>
        <AccessToken
          :value="botSecret"
          :show-reset-button="false"
          @on-copy="onCopySecret"
        />
      </div>

      <div class="flex items-center justify-end w-full gap-2 px-0 py-2">
        <NextButton
          faded
          slate
          type="reset"
          :label="$t('AGENT_BOTS.FORM.CANCEL')"
          @click="onClickClose()"
        />
        <NextButton
          v-if="!showAccessToken"
          type="submit"
          data-testid="label-submit"
          :label="confirmButtonLabel"
          :is-loading="isLoading"
          :disabled="v$.$invalid"
        />
      </div>
    </form>
  </Dialog>
</template>
