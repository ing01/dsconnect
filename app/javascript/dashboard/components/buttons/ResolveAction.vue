<script setup>
import { ref, computed, nextTick } from 'vue';
import { useAlert } from 'dashboard/composables';
import { useToggle } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import { statusErrorMessage } from 'dashboard/helper/conversationList';
import { useStore, useStoreGetters } from 'dashboard/composables/store';
import { useEmitter } from 'dashboard/composables/emitter';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import { useConversationRequiredAttributes } from 'dashboard/composables/useConversationRequiredAttributes';
import TicketsAPI from 'dashboard/api/tickets';

import WootDropdownItem from 'shared/components/ui/dropdown/DropdownItem.vue';
import WootDropdownMenu from 'shared/components/ui/dropdown/DropdownMenu.vue';
import wootConstants from 'dashboard/constants/globals';
import {
  CMD_REOPEN_CONVERSATION,
  CMD_RESOLVE_CONVERSATION,
} from 'dashboard/helper/commandbar/events';

import ButtonGroup from 'dashboard/components-next/buttonGroup/ButtonGroup.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ConversationResolveAttributesModal from 'dashboard/components-next/ConversationWorkflow/ConversationResolveAttributesModal.vue';
import TicketCloseDialog from 'dashboard/routes/dashboard/tickets/components/detail/actions/TicketCloseDialog.vue';
import ConversationCancelDialog from './ConversationCancelDialog.vue';
import ConversationAPI from 'dashboard/api/inbox/conversation';

const store = useStore();
const getters = useStoreGetters();
const { t } = useI18n();
const { checkMissingAttributes } = useConversationRequiredAttributes();

const arrowDownButtonRef = ref(null);
const isLoading = ref(false);
const resolveAttributesModalRef = ref(null);

// Gates "Resolver" behind the ticket closing screen when the conversation has
// a Ticket still open - closing it is where Catalogo/Area/Item and the
// Resolucao actually get recorded, and a resolved conversation with its
// Ticket left open is easy to lose track of. Fetched on demand (full detail,
// not the lean list row `TicketsAPI.getByConversation` returns) only once an
// open Ticket is actually found - this component mounts on every
// conversation header, so it must not fetch anything by default.
const pendingTicket = ref(null);
const ticketCloseDialogRef = ref(null);
// Set right before the fetch so the handlers below know which attempt they're
// settling.
let onTicketGateSettled = null;
// `TicketCloseDialog` emits `cancel` on ANY close of its inner Dialog,
// including the ones `closed`/`left-open` trigger right after deciding
// something - so `cancel` only means "nothing happened" when neither of those
// has already fired for this same attempt.
let ticketGateDecided = false;

// Resolves 'closed' once the open Ticket is closed, 'left-open' if the agent
// chose to leave it open (only the conversation resolves), or 'cancel' if
// they backed out instead (Cancelar, Escape, or clicking outside) - in which
// case the Ticket, and the conversation, both stay exactly as they were.
const gateOnOpenTicket = async ticketId => {
  const data = await store.dispatch('tickets/fetchTicket', ticketId);
  pendingTicket.value = data || null;
  if (!pendingTicket.value) return 'closed';

  await nextTick();
  ticketGateDecided = false;
  return new Promise(resolve => {
    onTicketGateSettled = resolve;
    ticketCloseDialogRef.value?.open();
  });
};

const onTicketCloseDialogClosed = () => {
  ticketGateDecided = true;
  onTicketGateSettled?.('closed');
};

const onTicketCloseDialogLeftOpen = () => {
  ticketGateDecided = true;
  onTicketGateSettled?.('left-open');
};

const onTicketCloseDialogCancel = () => {
  if (ticketGateDecided) return;
  onTicketGateSettled?.('cancel');
};

// Only an open Ticket blocks the resolve - one already closed/cancelled (or
// resolved on its own) has nothing left for this screen to collect.
const findOpenLinkedTicketId = async conversationId => {
  try {
    const { data } = await TicketsAPI.getByConversation(conversationId);
    const openTicket = (data?.payload || []).find(
      ticket => ticket.status === 'open'
    );
    return openTicket?.id || null;
  } catch (error) {
    // A failed lookup must not block resolving - the ticket panel already
    // surfaces linked tickets, this is just a gate on top of it.
    return null;
  }
};

const [showActionsDropdown, toggleDropdown] = useToggle();
const closeDropdown = () => toggleDropdown(false);
const openDropdown = () => toggleDropdown(true);

const currentChat = computed(() => getters.getSelectedChat.value);

const isOpen = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.OPEN
);
const isPending = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.PENDING
);
const isResolved = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.RESOLVED
);
const isSnoozed = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.SNOOZED
);

const showAdditionalActions = computed(
  () => !isPending.value && !isSnoozed.value
);

const showOpenButton = computed(() => {
  return isPending.value || isSnoozed.value;
});

const getConversationParams = () => {
  const allConversations = document.querySelectorAll(
    '.conversations-list .conversation'
  );

  const activeConversation = document.querySelector(
    'div.conversations-list div.conversation.active'
  );
  const activeConversationIndex = [...allConversations].indexOf(
    activeConversation
  );
  const lastConversationIndex = allConversations.length - 1;

  return {
    all: allConversations,
    activeIndex: activeConversationIndex,
    lastIndex: lastConversationIndex,
  };
};

const openSnoozeModal = () => {
  const ninja = document.querySelector('ninja-keys');
  ninja.open({ parent: 'snooze_conversation' });
};

// `conversationId` e' a conversa em que a pessoa clicou: quem passa por uma
// consulta ou uma janela antes nao pode agir na que estiver aberta depois.
const toggleStatus = (
  status,
  snoozedUntil,
  customAttributes = null,
  conversationId = currentChat.value.id
) => {
  closeDropdown();
  isLoading.value = true;

  const payload = {
    conversationId,
    status,
    snoozedUntil,
  };

  if (customAttributes) {
    payload.customAttributes = customAttributes;
  }

  return store
    .dispatch('toggleStatus', payload)
    .then(() => {
      useAlert(t('CONVERSATION.CHANGE_STATUS'));
    })
    .catch(error => {
      useAlert(statusErrorMessage(error, t));
    })
    .finally(() => {
      isLoading.value = false;
    });
};

// "Cancelar conversa": resolve em silencio - sem mensagem de encerramento nem
// pesquisa de satisfacao pro cliente, e sem passar pelos requisitos de
// fechamento (ticket, atributos obrigatorios). Pede o MOTIVO e cancela, junto, os
// tickets em andamento ligados a conversa (o servidor faz isso na mesma operacao,
// com o mesmo motivo) - por isso a lista deles aparece antes de confirmar.
const cancelDialogRef = ref(null);
const ticketsToCancel = ref([]);
let conversationToCancel = null;

const findLinkedTicketsToCancel = async conversationId => {
  try {
    const { data } = await ConversationAPI.getLinkedTickets(conversationId);
    return data?.payload || [];
  } catch (error) {
    // Sem a lista a confirmacao continua valendo: o servidor cancela do mesmo
    // jeito, so' nao da' para mostrar quais antes.
    return [];
  }
};

const cancelConversation = async () => {
  closeDropdown();
  conversationToCancel = currentChat.value.id;
  ticketsToCancel.value = await findLinkedTicketsToCancel(conversationToCancel);
  await nextTick();
  cancelDialogRef.value?.open();
};

const confirmCancelConversation = ({ reason, cancelTicketIds }) => {
  isLoading.value = true;
  store
    .dispatch('toggleStatus', {
      conversationId: conversationToCancel,
      status: wootConstants.STATUS_TYPE.RESOLVED,
      cancelled: true,
      cancelReason: reason,
      cancelTicketIds,
    })
    .then(() => {
      cancelDialogRef.value?.close();
      useAlert(t('CONVERSATION.RESOLVE_DROPDOWN.CANCEL_DONE'));
    })
    .catch(error => {
      useAlert(
        error?.response?.data?.error ||
          t('CONVERSATION.RESOLVE_DROPDOWN.CANCEL_ERROR')
      );
    })
    .finally(() => {
      isLoading.value = false;
    });
};

const handleResolveWithAttributes = ({ attributes, context }) => {
  if (context) {
    const mergedAttributes = { ...context.customAttributes, ...attributes };
    toggleStatus(
      wootConstants.STATUS_TYPE.RESOLVED,
      context.snoozedUntil,
      mergedAttributes,
      context.id
    );
  }
};

const onCmdOpenConversation = () => {
  toggleStatus(wootConstants.STATUS_TYPE.OPEN);
};

const resolveConversation = chat => {
  const customAttributes = chat.custom_attributes || {};
  const { hasMissing, missing } = checkMissingAttributes(customAttributes);

  if (hasMissing) {
    resolveAttributesModalRef.value?.open(missing, customAttributes, {
      id: chat.id,
      snoozedUntil: null,
      customAttributes,
    });
  } else {
    toggleStatus(wootConstants.STATUS_TYPE.RESOLVED, undefined, null, chat.id);
  }
};

const onCmdResolveConversation = async () => {
  if (isLoading.value) return;

  // A conversa do clique: no atalho que pula para a proxima, a aberta muda antes
  // de a consulta do ticket voltar.
  const chat = currentChat.value;
  isLoading.value = true;
  try {
    const openTicketId = await findOpenLinkedTicketId(chat.id);
    if (openTicketId) {
      const outcome = await gateOnOpenTicket(openTicketId);
      // Cancelado: o Ticket - e a conversa - continuam exatamente como estavam.
      // Fechado ou deixado em aberto: a conversa resolve do mesmo jeito, o que
      // muda e' so' o estado em que o Ticket fica.
      if (outcome === 'cancel') return;
    }
  } catch (error) {
    // Sem o ticket vinculado a janela de fechamento nao abre: avisa e deixa a
    // conversa como esta.
    useAlert(
      error?.response?.data?.error ||
        t('CONVERSATION.RESOLVE_TICKET_LOAD_ERROR')
    );
    return;
  } finally {
    pendingTicket.value = null;
    isLoading.value = false;
  }

  resolveConversation(chat);
};

const keyboardEvents = {
  'Alt+KeyM': {
    action: () => arrowDownButtonRef.value?.$el.click(),
    allowOnFocusedInput: true,
  },
  'Alt+KeyE': {
    action: async event => {
      // Chrome on Windows treats Alt+E as a legacy shortcut for its own
      // menu (Alt+E / Alt+F both open "Customize and control Google
      // Chrome"). Without preventDefault, our resolve action still runs,
      // but Chrome's menu also opens on top of it.
      event.preventDefault();
      onCmdResolveConversation();
    },
  },
  '$mod+Alt+KeyE': {
    action: async event => {
      const { all, activeIndex, lastIndex } = getConversationParams();
      onCmdResolveConversation();

      if (activeIndex < lastIndex) {
        all[activeIndex + 1].click();
      } else if (all.length > 1) {
        all[0].click();
        document.querySelector('.conversations-list').scrollTop = 0;
      }
      event.preventDefault();
    },
  },
};

useKeyboardEvents(keyboardEvents);

useEmitter(CMD_REOPEN_CONVERSATION, onCmdOpenConversation);
useEmitter(CMD_RESOLVE_CONVERSATION, onCmdResolveConversation);
</script>

<template>
  <div class="flex relative justify-end items-center resolve-actions">
    <ButtonGroup
      class="flex-shrink-0 rounded-lg shadow outline-1 outline"
      :class="!showOpenButton ? 'outline-n-container' : 'outline-transparent'"
    >
      <Button
        v-if="isOpen"
        :label="t('CONVERSATION.HEADER.RESOLVE_ACTION')"
        size="sm"
        color="slate"
        no-animation
        class="ltr:rounded-r-none rtl:rounded-l-none !outline-0"
        :is-loading="isLoading"
        @click="onCmdResolveConversation"
      />
      <Button
        v-else-if="isResolved"
        :label="t('CONVERSATION.HEADER.REOPEN_ACTION')"
        size="sm"
        color="slate"
        no-animation
        class="ltr:rounded-r-none rtl:rounded-l-none !outline-0"
        :is-loading="isLoading"
        @click="onCmdOpenConversation"
      />
      <Button
        v-else-if="showOpenButton"
        :label="t('CONVERSATION.HEADER.OPEN_ACTION')"
        size="sm"
        color="slate"
        no-animation
        :is-loading="isLoading"
        @click="onCmdOpenConversation"
      />
      <Button
        v-if="showAdditionalActions"
        ref="arrowDownButtonRef"
        icon="i-lucide-chevron-down"
        :disabled="isLoading"
        size="sm"
        no-animation
        class="ltr:rounded-l-none rtl:rounded-r-none !outline-0"
        color="slate"
        trailing-icon
        @click="openDropdown"
      />
    </ButtonGroup>
    <div
      v-if="showActionsDropdown"
      v-on-clickaway="closeDropdown"
      class="border rounded-lg shadow-lg border-n-strong dark:border-n-strong box-content p-2 w-fit z-10 bg-n-alpha-3 backdrop-blur-[100px] absolute block left-auto top-full mt-0.5 start-0 xl:start-auto xl:end-0 max-w-[12.5rem] min-w-[9.75rem] [&_ul>li]:mb-0"
    >
      <WootDropdownMenu class="mb-0">
        <WootDropdownItem v-if="!isPending">
          <Button
            :label="t('CONVERSATION.RESOLVE_DROPDOWN.SNOOZE_UNTIL')"
            ghost
            slate
            sm
            start
            icon="i-lucide-alarm-clock-minus"
            class="w-full"
            @click="() => openSnoozeModal()"
          />
        </WootDropdownItem>
        <WootDropdownItem v-if="!isPending">
          <Button
            :label="t('CONVERSATION.RESOLVE_DROPDOWN.MARK_PENDING')"
            ghost
            slate
            sm
            start
            icon="i-lucide-circle-dot-dashed"
            class="w-full"
            @click="() => toggleStatus(wootConstants.STATUS_TYPE.PENDING)"
          />
        </WootDropdownItem>
        <WootDropdownItem v-if="isOpen">
          <Button
            :label="t('CONVERSATION.RESOLVE_DROPDOWN.CANCEL_CONVERSATION')"
            ghost
            ruby
            sm
            start
            icon="i-lucide-ban"
            class="w-full"
            @click="cancelConversation"
          />
        </WootDropdownItem>
      </WootDropdownMenu>
    </div>
    <ConversationCancelDialog
      ref="cancelDialogRef"
      :tickets="ticketsToCancel"
      :is-loading="isLoading"
      @submit="confirmCancelConversation"
    />
    <ConversationResolveAttributesModal
      ref="resolveAttributesModalRef"
      @submit="handleResolveWithAttributes"
    />
    <TicketCloseDialog
      v-if="pendingTicket"
      ref="ticketCloseDialogRef"
      :ticket="pendingTicket"
      allow-edit-details
      @closed="onTicketCloseDialogClosed"
      @left-open="onTicketCloseDialogLeftOpen"
      @cancel="onTicketCloseDialogCancel"
    />
  </div>
</template>
