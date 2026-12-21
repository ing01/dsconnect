<script setup>
import { computed, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useStore } from 'vuex';
import { useElementSize } from '@vueuse/core';
import BackButton from '../BackButton.vue';
import InboxName from '../InboxName.vue';
import MoreActions from './MoreActions.vue';
import ExtendPauseModal from './ExtendPauseModal.vue';
import Avatar from 'next/avatar/Avatar.vue';
import SLACardLabel from './components/SLACardLabel.vue';
import ConversationCallButton from './ConversationCallButton.vue';
import CustomerBriefingButton from './briefing/CustomerBriefingButton.vue';
import wootConstants from 'dashboard/constants/globals';
import { conversationListPageURL } from 'dashboard/helper/URLHelper';
import { snoozedReopenTime } from 'dashboard/helper/snoozeHelpers';
import { useInbox } from 'dashboard/composables/useInbox';
import { useAlert } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import {
  getUserPermissions,
  isConversationViewOnly,
} from 'dashboard/helper/permissionsHelper';

const props = defineProps({
  chat: {
    type: Object,
    default: () => ({}),
  },
  showBackButton: {
    type: Boolean,
    default: false,
  },
});

const { t } = useI18n();
const store = useStore();
const route = useRoute();
const conversationHeader = ref(null);
const { width } = useElementSize(conversationHeader);
const { isAWebWidgetInbox } = useInbox();

const currentChat = computed(() => store.getters.getSelectedChat);
const accountId = computed(() => store.getters.getCurrentAccountId);
const currentUser = computed(() => store.getters.getCurrentUser);

// "Apenas visualizar" junto de "participantes": quem participa responde, entao a
// lista de participantes precisa estar carregada mesmo com o painel fechado.
watch(
  () => currentChat.value?.id,
  conversationId => {
    const permissions = getUserPermissions(currentUser.value, accountId.value);
    if (
      conversationId &&
      permissions.includes('conversation_view') &&
      permissions.includes('conversation_participating_manage')
    ) {
      store.dispatch('conversationWatchers/show', { conversationId });
    }
  },
  { immediate: true }
);

// Funcao personalizada so' com "conversation_view": sem acoes no cabecalho
// (Resolver, Silenciar, Enviar transcricao, etc.) - ver MessagesView.vue para
// a mesma checagem escondendo a caixa de resposta.
const isReadOnlyConversation = computed(() =>
  isConversationViewOnly(
    currentUser.value,
    accountId.value,
    currentChat.value,
    store.getters['conversationWatchers/getByConversationId'](
      currentChat.value?.id
    )
  )
);

const chatMetadata = computed(() => props.chat.meta);

const backButtonUrl = computed(() => {
  const {
    params: { inbox_id: inboxId, label, teamId, id: customViewId },
    name,
  } = route;

  const conversationTypeMap = {
    conversation_through_mentions: 'mention',
    conversation_through_participating: 'participating',
    conversation_through_unattended: 'unattended',
  };
  return conversationListPageURL({
    accountId: accountId.value,
    inboxId,
    label,
    teamId,
    conversationType: conversationTypeMap[name],
    customViewId,
  });
});

const isHMACVerified = computed(() => {
  if (!isAWebWidgetInbox.value) {
    return true;
  }
  return chatMetadata.value.hmac_verified;
});

const currentContact = computed(() =>
  store.getters['contacts/getContact'](props.chat.meta.sender.id)
);

// Mesmo padrao do item da lista de conversas (`ConversationCard.vue`): o
// contato carrega a lista de empresas vinculadas e aqui mostramos a
// primeira, pra identificar de qual empresa e' o chamado direto no
// cabecalho, sem precisar abrir a aba de detalhes do contato.
const currentContactCompanyName = computed(
  () => currentContact.value?.companies?.[0]?.name
);

const contactDisplayName = computed(() => {
  const name = currentContact.value.name;
  return currentContactCompanyName.value
    ? `${name} | ${currentContactCompanyName.value}`
    : name;
});

const isSnoozed = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.SNOOZED
);

// Pausa por inatividade (status "snoozed" + prazo em additional_attributes):
// mostra ate quando o cliente pode retomar e deixa o analista estender o prazo.
const pauseDeadline = computed(
  () => currentChat.value.additional_attributes?.pause_deadline
);
const isPausedByInactivity = computed(
  () => isSnoozed.value && !!pauseDeadline.value
);
const showExtendPause = ref(false);

const snoozedDisplayText = computed(() => {
  if (isPausedByInactivity.value) {
    return `${t('CONVERSATION.EXTEND_PAUSE.PAUSED_UNTIL')} ${new Date(pauseDeadline.value).toLocaleString('pt-BR')}`;
  }
  const { snoozed_until: snoozedUntil } = currentChat.value;
  if (snoozedUntil) {
    return `${t('CONVERSATION.HEADER.SNOOZED_UNTIL')} ${snoozedReopenTime(snoozedUntil)}`;
  }
  return t('CONVERSATION.HEADER.SNOOZED_UNTIL_NEXT_REPLY');
});

const inbox = computed(() => {
  const { inbox_id: inboxId } = props.chat;
  return store.getters['inboxes/getInbox'](inboxId);
});

const hasMultipleInboxes = computed(
  () => store.getters['inboxes/getInboxes'].length > 1
);

const hasSlaPolicyId = computed(
  () => props.chat?.applied_sla?.id && !currentContact.value?.blocked
);

const copyConversationId = async () => {
  try {
    await copyTextToClipboard(String(props.chat.id));
    useAlert(t('CONVERSATION.HEADER.COPY_ID_SUCCESS'));
  } catch (error) {
    // error
  }
};
</script>

<template>
  <div
    ref="conversationHeader"
    class="flex flex-col gap-3 items-center justify-between flex-1 w-full min-w-0 xl:flex-row px-3 pt-3 pb-2 h-24 xl:h-12"
  >
    <div
      class="flex items-center justify-start w-full xl:w-auto max-w-full min-w-0 xl:flex-1"
    >
      <BackButton
        v-if="showBackButton"
        :back-url="backButtonUrl"
        class="me-2"
      />
      <Avatar
        :name="currentContact.name"
        :src="currentContact.thumbnail"
        :size="32"
        :status="currentContact.availability_status"
        hide-offline-status
      />
      <div class="flex flex-col items-start min-w-0 ms-2 overflow-hidden">
        <div class="flex flex-row items-center max-w-full gap-1 p-0 m-0">
          <span
            class="text-sm font-medium truncate leading-tight text-n-slate-12"
            :title="contactDisplayName"
          >
            {{ contactDisplayName }}
          </span>
          <fluent-icon
            v-if="!isHMACVerified"
            v-tooltip="$t('CONVERSATION.UNVERIFIED_SESSION')"
            size="14"
            class="text-n-amber-10 my-0 mx-0 min-w-[14px] flex-shrink-0"
            icon="warning"
          />
        </div>

        <div
          class="flex items-center gap-1 overflow-hidden text-xs conversation--header--actions text-n-slate-11 text-ellipsis whitespace-nowrap"
        >
          <button
            type="button"
            class="truncate text-label-small text-n-slate-11 hover:text-n-slate-12 !p-0 cucursor-pointer"
            @click="copyConversationId"
          >
            {{ `#${chat.id}` }}
          </button>
          <span v-if="hasMultipleInboxes">•</span>
          <InboxName v-if="hasMultipleInboxes" :inbox="inbox" class="!mx-0" />
          <span v-if="isSnoozed">•</span>
          <span v-if="isSnoozed" class="font-medium text-n-amber-10">
            {{ snoozedDisplayText }}
          </span>
          <button
            v-if="isPausedByInactivity"
            type="button"
            class="font-medium text-n-brand hover:underline !p-0"
            @click="showExtendPause = true"
          >
            {{ t('CONVERSATION.EXTEND_PAUSE.BUTTON') }}
          </button>
        </div>
      </div>
    </div>
    <div
      class="flex flex-row items-center justify-start xl:justify-end flex-shrink-0 gap-2 w-full xl:w-auto header-actions-wrap"
    >
      <SLACardLabel
        v-if="hasSlaPolicyId"
        :chat="chat"
        show-extended-info
        :parent-width="width"
        class="hidden md:flex"
      />
      <CustomerBriefingButton
        :conversation-id="currentChat.id"
        :assignee-id="currentChat.meta?.assignee?.id"
        :status="currentChat.status"
      />
      <template v-if="!isReadOnlyConversation">
        <ConversationCallButton :inbox="inbox" :chat="currentChat" />
        <MoreActions :conversation-id="currentChat.id" />
      </template>
    </div>
    <ExtendPauseModal
      v-if="showExtendPause"
      :conversation-id="currentChat.id"
      @close="showExtendPause = false"
    />
  </div>
</template>
