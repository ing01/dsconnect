<script setup>
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TicketRequesterCard from './TicketRequesterCard.vue';
import TicketRelationshipsCard from './TicketRelationshipsCard.vue';
import TicketCatalogCard from './TicketCatalogCard.vue';
import TicketCompanyTicketsAccordion from './TicketCompanyTicketsAccordion.vue';
import TicketDescriptionCard from './TicketDescriptionCard.vue';
import TicketObservationCard from './TicketObservationCard.vue';
import TicketDevFieldsCard from './TicketDevFieldsCard.vue';
import TicketAttachmentsAccordion from './TicketAttachmentsAccordion.vue';
import TicketPropertiesCard from './TicketPropertiesCard.vue';
import TicketSlaAccordion from './TicketSlaAccordion.vue';
import TicketTimerCard from './TicketTimerCard.vue';
import { defaultCategoryFor } from '../../helpers/timeEntryFormat';

defineProps({
  ticket: { type: Object, required: true },
  columns: { type: Array, default: () => [] },
  agents: { type: Array, default: () => [] },
  usesAssigneeLevels: { type: Boolean, default: false },
  assigneeLevels: { type: Array, default: () => [] },
  categories: { type: Array, default: () => [] },
  complexities: { type: Array, default: () => [] },
  sprints: { type: Array, default: () => [] },
  isDevMesa: { type: Boolean, default: false },
  canUpdate: { type: Boolean, default: true },
  isSavingDescription: { type: Boolean, default: false },
  isSavingObservation: { type: Boolean, default: false },
});

defineEmits([
  'editCatalog',
  'saveDescription',
  'saveObservation',
  'updateProperty',
  'updateCustomAttribute',
  'moveToColumn',
  'changeStatus',
  'editCompany',
  'editContact',
]);
</script>

<template>
  <div class="flex flex-col gap-4 w-full min-w-0">
    <!-- O motivo do impedimento fica ACIMA das tres regioes e ocupa a largura
         toda: e a primeira coisa que precisa ser lida, e ela explica por que o
         ticket nao anda. Dentro de uma coluna, ficaria perdido entre cards. -->
    <div
      v-if="ticket.blocked"
      class="flex flex-col gap-1 p-4 border rounded-lg border-n-amber-4 bg-n-amber-2"
    >
      <div class="flex items-center gap-2 flex-wrap">
        <Icon icon="i-lucide-octagon-pause" class="size-4 text-n-amber-11" />
        <span class="text-sm font-medium text-n-amber-11">
          {{ $t('TICKET.IMPEDIMENT.TITLE') }}
        </span>
        <span v-if="blockedMeta" class="text-xs text-n-amber-11/80">
          {{ blockedMeta }}
        </span>
      </div>
      <p class="m-0 text-sm whitespace-pre-line text-n-slate-12">
        {{ ticket.blocked_reason }}
      </p>
    </div>

    <!-- Three regions on wide screens, two on tablets, one stacked column on
         phones. `min-w-0` on every region so a long value truncates instead of
         widening the grid. -->
    <div
      class="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-[28fr_44fr_28fr] gap-4 w-full min-w-0"
    >
      <!-- On tablets the requester sits beside the properties, below the
         description, which is the reading order that matters there. -->
      <div class="flex flex-col gap-4 min-w-0 order-2 md:order-1 xl:order-none">
        <TicketRequesterCard
          :ticket="ticket"
          :can-update="canUpdate"
          @edit-company="$emit('editCompany')"
          @edit-contact="$emit('editContact')"
        />
        <!-- O cronometro do apontamento (play/pause) logo na primeira aba da Mesa de
             Desenvolvimento: e o mesmo da aba Apontamento, o tempo e do servidor. -->
        <!-- O ticket de atendimento por telefone (Suporte) tambem tem o cronometro aqui:
             o tempo da ligacao e' marcado sem sair da primeira aba. -->
        <TicketTimerCard
          v-if="isDevMesa || ticket.phone_call"
          compact
          :ticket-id="ticket.id"
          :phone-call="!!ticket.phone_call"
          :default-category="
            defaultCategoryFor(
              ticket.team_name,
              !!ticket.phone_call,
              'desenvolvimento'
            )
          "
        />
        <TicketCatalogCard
          :ticket="ticket"
          :can-update="canUpdate"
          @edit-catalog="$emit('editCatalog')"
        />
        <TicketRelationshipsCard :ticket="ticket" />
        <TicketCompanyTicketsAccordion :ticket="ticket" />
        <TicketSlaAccordion :ticket="ticket" />
      </div>

      <div
        class="flex flex-col gap-4 min-w-0 order-1 md:order-none md:col-span-2 xl:col-span-1"
      >
        <TicketDescriptionCard
          :ticket="ticket"
          :can-update="canUpdate"
          :is-saving="isSavingDescription"
          @save="$emit('saveDescription', $event)"
        />
        <!-- Observacao livre: so' nas Mesas comuns. A Mesa de Desenvolvimento tem os
             campos proprios do card do Jira (TicketDevFieldsCard). -->
        <TicketObservationCard
          v-if="!isDevMesa"
          :ticket="ticket"
          :can-update="canUpdate"
          :is-saving="isSavingObservation"
          @save="$emit('saveObservation', $event)"
        />
        <!-- O que foi feito para resolver, escrito ao fechar. So aparece quando
             existe: um ticket aberto ainda nao tem resolucao para mostrar. -->
        <section
          v-if="ticket.resolution"
          class="flex flex-col gap-2 p-4 border rounded-lg border-n-weak"
        >
          <h3
            class="flex items-center gap-2 m-0 text-sm font-medium text-n-slate-12"
          >
            <Icon
              icon="i-lucide-check-check"
              class="flex-shrink-0 size-4 text-n-teal-11"
            />
            {{ $t('TICKET.DETAIL.RESOLUTION') }}
          </h3>
          <p class="m-0 text-sm whitespace-pre-line text-n-slate-11">
            {{ ticket.resolution }}
          </p>
        </section>
        <!-- Por que foi cancelado. "cancelled" e' o valor gravado quando o
             cancelamento veio de uma automacao, sem motivo escrito. -->
        <section
          v-if="ticket.status === 'cancelled'"
          class="flex flex-col gap-2 p-4 border rounded-lg border-n-weak"
          data-testid="ticket-cancel-reason"
        >
          <h3
            class="flex items-center gap-2 m-0 text-sm font-medium text-n-slate-12"
          >
            <Icon
              icon="i-lucide-ban"
              class="flex-shrink-0 size-4 text-n-ruby-11"
            />
            {{ $t('TICKET.DETAIL.CANCEL_REASON') }}
          </h3>
          <p class="m-0 text-sm whitespace-pre-line text-n-slate-11">
            {{
              ticket.close_reason && ticket.close_reason !== 'cancelled'
                ? ticket.close_reason
                : $t('TICKET.DETAIL.CANCEL_REASON_EMPTY')
            }}
          </p>
        </section>
        <TicketAttachmentsAccordion
          :ticket-id="ticket.id"
          :can-update="canUpdate"
        />
        <!-- Os campos do card do Jira (Observacoes, Documentacao, Instrucoes,
             Analise) - so' na Mesa com o Modulo de Desenvolvimento. -->
        <TicketDevFieldsCard
          v-if="isDevMesa"
          :ticket="ticket"
          :can-update="canUpdate"
          @save="(...args) => $emit('updateCustomAttribute', ...args)"
        />
      </div>

      <div class="flex flex-col gap-4 min-w-0 order-3 xl:order-none">
        <TicketPropertiesCard
          :ticket="ticket"
          :columns="columns"
          :categories="categories"
          :complexities="complexities"
          :sprints="sprints"
          :agents="agents"
          :uses-assignee-levels="usesAssigneeLevels"
          :assignee-levels="assigneeLevels"
          :is-dev-mesa="isDevMesa"
          :can-update="canUpdate"
          @update-property="$emit('updateProperty', $event)"
          @update-custom-attribute="
            (...args) => $emit('updateCustomAttribute', ...args)
          "
          @move-to-column="$emit('moveToColumn', $event)"
          @change-status="$emit('changeStatus', $event)"
        />
      </div>
    </div>
  </div>
</template>
