<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import TicketsAPI from 'dashboard/api/tickets';
import NextButton from 'dashboard/components-next/button/Button.vue';
import TicketPicker from 'dashboard/routes/dashboard/tickets/components/detail/actions/TicketPicker.vue';

const props = defineProps({
  conversationId: { type: [Number, String], required: true },
  // As Empresas ({ id, name }) em que o contato da conversa atua. So' os tickets
  // delas podem ser vinculados, entao sem nenhuma nao ha o que oferecer.
  companies: { type: Array, default: () => [] },
  // A conversation already linked to a ticket must not be offered it again -
  // the join row is unique, and re-linking would just fail.
  linkedTicketIds: { type: Array, default: () => [] },
});

const emit = defineEmits(['close', 'linked']);

const { t } = useI18n();

const ticketId = ref(null);
const isSubmitting = ref(false);

const hasCompany = computed(() => props.companies.length > 0);
const companyIds = computed(() => props.companies.map(company => company.id));
const companyNames = computed(() =>
  props.companies
    .map(company => company.name)
    .filter(Boolean)
    .join(', ')
);

const link = async () => {
  if (!ticketId.value) return;

  isSubmitting.value = true;
  try {
    // Adds a link; it never replaces one. A ticket carries many conversations
    // and this conversation keeps whatever it was already linked to.
    await TicketsAPI.linkConversation(ticketId.value, props.conversationId);
    emit('linked');
  } catch (error) {
    useAlert(t('TICKET.API.ERROR_MESSAGE'));
  } finally {
    isSubmitting.value = false;
  }
};
</script>

<template>
  <div class="flex flex-col h-auto overflow-auto">
    <woot-modal-header
      :header-title="t('TICKET.CONVERSATION_PANEL.LINK_EXISTING')"
    />
    <div class="flex flex-col gap-4 px-8 pb-8">
      <p v-if="companyNames" class="text-sm text-n-slate-11">
        {{
          t('TICKET.CONVERSATION_PANEL.LINK_COMPANY_SCOPE', {
            company: companyNames,
          })
        }}
      </p>

      <!-- No Empresa on the contact means no list to scope: say so instead of
           offering every ticket in the account. -->
      <p v-if="!hasCompany" class="text-sm text-n-slate-11">
        {{ t('TICKET.CONVERSATION_PANEL.LINK_NEEDS_COMPANY') }}
      </p>

      <TicketPicker
        v-else
        v-model="ticketId"
        open-only
        :company-ids="companyIds"
        :exclude-ids="linkedTicketIds"
        :placeholder="t('TICKET.CONVERSATION_PANEL.SEARCH_PLACEHOLDER')"
      />

      <div class="flex items-center justify-end gap-2">
        <NextButton
          faded
          slate
          type="button"
          :label="t('TICKET.FORM.CANCEL')"
          @click="emit('close')"
        />
        <NextButton
          type="button"
          :is-loading="isSubmitting"
          :disabled="!ticketId"
          :label="t('TICKET.CONVERSATION_PANEL.LINK_ACTION')"
          @click="link"
        />
      </div>
    </div>
  </div>
</template>
