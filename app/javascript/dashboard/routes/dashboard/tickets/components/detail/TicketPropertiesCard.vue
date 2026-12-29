<script setup>
import { computed, getCurrentInstance, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { format, parseISO } from 'date-fns';
import { formatMesaName } from 'dashboard/helper/mesaName';
import { INBOX_TYPES } from 'dashboard/helper/inbox';
import { removedOriginLabel } from 'dashboard/helper/ticketOrigin';
import { canFlagPhoneCall } from '../../helpers/phoneCall';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import TicketSelect from '../TicketSelect.vue';
import TicketPropertyRow from './TicketPropertyRow.vue';

const props = defineProps({
  ticket: { type: Object, required: true },
  columns: { type: Array, default: () => [] },
  // Categories of this ticket's own Mesa, the same rule the stages follow.
  categories: { type: Array, default: () => [] },
  // So os niveis de Complexidade que a Mesa DESTE ticket oferece - a pagina
  // recorta, do mesmo jeito que faz com as Categorias.
  complexities: { type: Array, default: () => [] },
  agents: { type: Array, default: () => [] },
  // Quando a Mesa usa niveis, o responsavel vira Responsavel 1 e aparece um
  // campo por nivel seguinte. Sem isso a tela fica exatamente como sempre foi.
  usesAssigneeLevels: { type: Boolean, default: false },
  // Os niveis desta Mesa, ja resolvidos pelo servidor. Chega vazio nas Mesas sem
  // niveis, e ai `usesAssigneeLevels` ja mantem a tela como era.
  assigneeLevels: { type: Array, default: () => [] },
  // Sprints nao-concluidos da Mesa deste ticket - so' usado quando `isDevMesa`.
  sprints: { type: Array, default: () => [] },
  isDevMesa: { type: Boolean, default: false },
  canUpdate: { type: Boolean, default: true },
});
const emit = defineEmits([
  'updateProperty',
  'updateCustomAttribute',
  'moveToColumn',
  'changeStatus',
]);
const PRIORITIES = ['low', 'medium', 'high', 'urgent'];
const DEVELOPMENT_TYPES = ['bug', 'task', 'story'];
const RESOLUCOES = ['Definitiva', 'Paliativa'];
// `cancelled` is terminal and distinct from `closed` - a closed ticket was
// dealt with, a cancelled one never will be.
const STATUSES = ['open', 'resolved', 'closed', 'cancelled'];

// The API returns the raw `Channel::` class name; nobody wants to read
// "Channel::WebWidget" as the origin of a ticket.
const CHANNEL_LABELS = {
  [INBOX_TYPES.WEB]: 'Webchat',
  [INBOX_TYPES.FB]: 'Facebook',
  [INBOX_TYPES.TWITTER]: 'X',
  [INBOX_TYPES.TWILIO]: 'SMS',
  [INBOX_TYPES.WHATSAPP]: 'WhatsApp',
  [INBOX_TYPES.API]: 'API',
  [INBOX_TYPES.EMAIL]: 'E-mail',
  [INBOX_TYPES.TELEGRAM]: 'Telegram',
  [INBOX_TYPES.LINE]: 'LINE',
  [INBOX_TYPES.SMS]: 'SMS',
  [INBOX_TYPES.INSTAGRAM]: 'Instagram',
  [INBOX_TYPES.TIKTOK]: 'TikTok',
};

const { t } = useI18n();

// As listas no formato do TicketSelect, o seletor padrao do modulo.
const priorityOptions = computed(() =>
  PRIORITIES.map(priority => ({
    value: priority,
    label: t(`TICKET.FORM.PRIORITY.${priority.toUpperCase()}`),
  }))
);

// "Cancelado" so' aparece para quem pode cancelar (ou se o ticket ja esta cancelado): oferecer a
// opcao a quem o servidor vai recusar so' leva a um erro de permissao.
const statusOptions = computed(() =>
  STATUSES.filter(
    status =>
      status !== 'cancelled' ||
      props.ticket.can_cancel ||
      props.ticket.status === 'cancelled'
  ).map(status => ({
    value: status,
    label: t(`TICKET.STATUS.${status.toUpperCase()}`),
  }))
);

const columnOptions = computed(() =>
  props.columns.map(column => ({ value: column.id, label: column.name }))
);

const complexityOptions = computed(() =>
  props.complexities.map(complexity => ({
    value: complexity.id,
    label: complexity.name,
  }))
);

const categoryOptions = computed(() =>
  props.categories.map(category => ({
    value: category.id,
    label: category.name,
  }))
);

const toOption = agent => ({
  value: agent.id,
  label: agent.name,
  thumbnail: { name: agent.name, src: agent.thumbnail },
});

// Sem niveis, todo membro da Mesa serve. Com niveis, so quem esta habilitado
// naquele nivel - a mesma regra que o servidor valida, para a tela nao oferecer
// uma escolha que a API vai recusar.
const agentsForLevel = level =>
  props.usesAssigneeLevels
    ? props.agents.filter(agent => (agent.levels || []).includes(level))
    : props.agents;

const agentOptions = computed(() => agentsForLevel(1).map(toOption));

const selectedAgent = computed(() =>
  props.agents.find(agent => agent.id === props.ticket.assignee_id)
);

// Um campo por nivel do Nivel 2 em diante. Cada um sabe so o proprio numero: e o
// que faz um Nivel 3 aparecer ao subir a Mesa, sem codigo novo nesta tela.
const higherLevels = computed(() =>
  props.assigneeLevels.filter(level => level > 1)
);

const levelField = level => `assignee_${level}_id`;

const levelRows = computed(() =>
  higherLevels.value.map(level => ({
    level,
    label: t('TICKET.FORM.ASSIGNEE.LEVEL', { level }),
    value: props.ticket[levelField(level)] || null,
    options: agentsForLevel(level).map(toOption),
    selected: props.agents.find(
      agent => agent.id === props.ticket[levelField(level)]
    ),
  }))
);

// O rotulo muda de "Responsavel" para "Responsavel 1" so onde ha niveis.
const firstAssigneeLabel = computed(() =>
  props.usesAssigneeLevels
    ? t('TICKET.FORM.ASSIGNEE.LEVEL', { level: 1 })
    : t('TICKET.FORM.ASSIGNEE.LABEL')
);

const followers = computed(() => props.ticket.followers || []);

// A ticket opened straight from the Kanban has no conversation, so its origin
// is manual rather than a channel.
const origin = computed(() => {
  const conversation = (props.ticket.conversations || [])[0];
  if (!conversation) {
    return (
      removedOriginLabel(props.ticket.origin_conversation, t) ||
      t('TICKET.DETAIL.ORIGIN.MANUAL')
    );
  }
  return (
    conversation.inbox_name ||
    CHANNEL_LABELS[conversation.channel] ||
    conversation.channel ||
    '—'
  );
});

const createdAt = computed(() =>
  props.ticket.created_at
    ? new Date(props.ticket.created_at * 1000).toLocaleString('pt-BR')
    : '—'
);

const onPriority = value => emit('updateProperty', { priority: value || null });

const onStatus = value => emit('changeStatus', value);

const onColumn = value => emit('moveToColumn', Number(value));

// Persisted straight away, like the other properties; the backend also refuses
// a Categoria that belongs to another Mesa.
const onCategory = value =>
  emit('updateProperty', { ticket_category_id: value ? Number(value) : null });

// O servidor tambem recusa um nivel que a Mesa nao oferece, e e ele que decide:
// a lista filtrada aqui e conveniencia.
const onComplexity = value =>
  emit('updateProperty', {
    ticket_complexity_id: value ? Number(value) : null,
  });

// Quem esta logado, lido do store so se ele existir: o card tambem e montado
// sem store (nos testes), e ai o botao simplesmente nao aparece.
const instance = getCurrentInstance();
const currentUserId = computed(
  () => instance?.proxy?.$store?.getters?.getCurrentUserID ?? null
);

// Modulos a compilar: a mesma lista do Catalogo de Servicos que o "[Modulo]" do
// titulo usa (so' os ativos). Um modulo ja gravado no ticket que saiu do
// catalogo continua na lista, senao sumiria da tela sem ninguem desmarcar.
const catalogNames = computed(() =>
  (
    instance?.proxy?.$store?.getters?.['serviceCatalogs/getActiveCatalogs'] ??
    []
  ).map(catalog => catalog.name)
);
const compileModuleOptions = computed(() =>
  [
    ...new Set([
      ...catalogNames.value,
      ...(props.ticket.compile_modules || []),
    ]),
  ].map(name => ({ value: name, label: name }))
);
onMounted(() => {
  if (props.isDevMesa)
    instance?.proxy?.$store?.dispatch?.('serviceCatalogs/fetch');
});
const onCompileModules = values =>
  emit('updateProperty', { compile_modules: values || [] });
const onCompileDll = checked =>
  emit('updateProperty', { compile_dll: !!checked });

// Atendimento por telefone: so' na Mesa de Suporte (ou em ticket ja marcado, para a
// marca nao ficar presa se a Mesa mudar).
const showPhoneCall = computed(() =>
  canFlagPhoneCall(props.ticket.team_name, props.ticket.phone_call)
);
const onPhoneCall = checked =>
  emit('updateProperty', { phone_call: !!checked });

// "Atribuir a mim" so aparece onde faz sentido: a pessoa pode editar o ticket, ainda
// nao e a responsavel daquele nivel e esta habilitada nele (a mesma regra que o
// servidor valida - no Nivel 2 em diante, so quem foi habilitado naquele nivel).
const canAssignToMe = (level, currentAssigneeId) =>
  props.canUpdate &&
  !!currentUserId.value &&
  currentAssigneeId !== currentUserId.value &&
  agentsForLevel(level).some(agent => agent.id === currentUserId.value);

const onAssignee = value =>
  emit('updateProperty', { assignee_id: value ? Number(value) : null });

const onLevelAssignee = (level, value) =>
  emit('updateProperty', {
    [levelField(level)]: value ? Number(value) : null,
  });

// `datetime-local` reads/writes "yyyy-MM-ddTHH:mm" in the browser's own
// timezone; the API stores/returns ISO 8601. An empty string clears the field
// (Vencimento/Agendamento are both optional at the model level - only a
// column's require_due_date/require_scheduled_at rule makes them mandatory).
const toLocalInputValue = iso =>
  iso ? format(parseISO(iso), "yyyy-MM-dd'T'HH:mm") : '';

const dueDateLocal = computed(() => toLocalInputValue(props.ticket.due_date));
const scheduledAtLocal = computed(() =>
  toLocalInputValue(props.ticket.scheduled_at)
);

const onDueDate = value =>
  emit('updateProperty', {
    due_date: value ? new Date(value).toISOString() : null,
  });

const onScheduledAt = value =>
  emit('updateProperty', {
    scheduled_at: value ? new Date(value).toISOString() : null,
  });

const developmentTypeOptions = computed(() =>
  DEVELOPMENT_TYPES.map(type => ({
    value: type,
    label: t(`TICKET.DEVELOPMENT_FIELDS.TYPE.${type.toUpperCase()}`),
  }))
);

const resolucaoOptions = computed(() =>
  RESOLUCOES.map(value => ({ value, label: value }))
);

const sprintOptions = computed(() =>
  props.sprints.map(sprint => ({ value: sprint.id, label: sprint.name }))
);

const customAttributes = computed(() => props.ticket.custom_attributes || {});

// Listas curtas digitadas separadas por virgula - o mesmo jeito usado na
// criacao do ticket, sem montar um seletor novo so para isso.
const listToText = list => (Array.isArray(list) ? list.join(', ') : '');
const textToList = text =>
  String(text || '')
    .split(',')
    .map(item => item.trim())
    .filter(Boolean);

const onDevelopmentType = value =>
  emit('updateProperty', { development_type: value || null });

const onSprint = value =>
  emit('updateProperty', { sprint_id: value ? Number(value) : null });

const onCustomAttribute = (key, value) =>
  emit('updateCustomAttribute', key, value);

const onCustomListAttribute = (key, text) =>
  onCustomAttribute(key, textToList(text));
</script>

<template>
  <!-- One card rather than four: everything an agent operates on the ticket is
       here, and Seguidores and Origem sit at the foot of it instead of taking
       cards of their own. -->
  <section
    class="rounded-xl border border-n-weak p-4 flex flex-col gap-4 min-w-0"
  >
    <h2 class="text-sm font-medium text-n-slate-12">
      {{ t('TICKET.DETAIL.PROPERTIES.TITLE') }}
    </h2>

    <!-- Mesa is read-only here: moving a ticket between Mesas means moving it
         into a stage of that Mesa, which the Kanban owns. -->
    <TicketPropertyRow :label="t('TICKET.SETTINGS.MESA_LABEL')">
      <span class="text-sm truncate text-n-slate-12" :title="ticket.team_name">
        {{ formatMesaName(ticket.team_name) }}
      </span>
    </TicketPropertyRow>

    <TicketPropertyRow :label="t('TICKET.FORM.PRIORITY.LABEL')">
      <TicketSelect
        :model-value="ticket.priority || null"
        :options="priorityOptions"
        :disabled="!canUpdate"
        clearable
        :clear-label="t('TICKET.FORM.PRIORITY.NONE')"
        :placeholder="t('TICKET.FORM.PRIORITY.NONE')"
        :aria-label="t('TICKET.FORM.PRIORITY.LABEL')"
        @update:model-value="onPriority"
      />
    </TicketPropertyRow>

    <!-- Ticket para atender o cliente por ligacao (Mesa de Suporte). -->
    <TicketPropertyRow
      v-if="showPhoneCall"
      :label="t('TICKET.PHONE_CALL.LABEL')"
    >
      <!-- Contêiner proprio: o checkbox solto numa coluna flex estica na largura
           toda e vai para a ponta direita. Altura de um campo (h-9) para ficar
           alinhado aos demais e acompanhar o layout em qualquer tela. -->
      <div class="flex items-center justify-start h-9 min-w-0">
        <input
          type="checkbox"
          :checked="!!ticket.phone_call"
          :disabled="!canUpdate"
          data-testid="phone-call-checkbox"
          class="flex-shrink-0 m-0 size-4 cursor-pointer disabled:cursor-not-allowed"
          :aria-label="t('TICKET.PHONE_CALL.LABEL')"
          @change="onPhoneCall($event.target.checked)"
        />
      </div>
    </TicketPropertyRow>

    <TicketPropertyRow :label="t('TICKET.DETAIL.PROPERTIES.STATUS')">
      <TicketSelect
        :model-value="ticket.status"
        :options="statusOptions"
        :disabled="!canUpdate"
        :aria-label="t('TICKET.DETAIL.PROPERTIES.STATUS')"
        @update:model-value="onStatus"
      />
    </TicketPropertyRow>

    <!-- Only stages of this ticket's own Mesa. -->
    <TicketPropertyRow :label="t('TICKET.DETAIL.PROPERTIES.STAGE')">
      <TicketSelect
        :model-value="ticket.ticket_column_id"
        :options="columnOptions"
        :disabled="!canUpdate || !columns.length"
        :aria-label="t('TICKET.DETAIL.PROPERTIES.STAGE')"
        @update:model-value="onColumn"
      />
    </TicketPropertyRow>

    <!-- O modulo e a versao em que o desenvolvimento terminou: preenchido ao enviar o filho para
         o Finalizado, e copiado para o pai. -->
    <TicketPropertyRow
      v-if="ticket.module_version"
      :label="t('TICKET.MODULE_VERSION.LABEL')"
    >
      <span
        class="text-sm whitespace-pre-line break-words text-n-slate-12"
        data-testid="module-version-value"
      >
        {{ ticket.module_version }}
      </span>
    </TicketPropertyRow>

    <!-- Only categories of this ticket's own Mesa. Distinct from the Catalogo
         de Servicos, which classifies the attendance. -->
    <TicketPropertyRow :label="t('TICKET.CREATE.CATEGORY')">
      <TicketSelect
        :model-value="ticket.ticket_category_id || null"
        :options="categoryOptions"
        :disabled="!canUpdate || !categories.length"
        clearable
        :clear-label="t('TICKET.DETAIL.PROPERTIES.NO_CATEGORY')"
        :placeholder="t('TICKET.DETAIL.PROPERTIES.NO_CATEGORY')"
        :aria-label="t('TICKET.CREATE.CATEGORY')"
        @update:model-value="onCategory"
      />
    </TicketPropertyRow>

    <!-- Complexidade. Nao e exigida para o ticket existir; e exigida para ele ser
         ENCERRADO, e o modal de fechamento diz isso quando falta. -->
    <TicketPropertyRow :label="t('TICKET.COMPLEXITY.LABEL')">
      <TicketSelect
        :model-value="ticket.ticket_complexity_id || null"
        :options="complexityOptions"
        :disabled="!canUpdate || !complexities.length"
        clearable
        :clear-label="t('TICKET.COMPLEXITY.NONE')"
        :placeholder="
          complexities.length
            ? t('TICKET.COMPLEXITY.NONE')
            : t('TICKET.COMPLEXITY.EMPTY_FOR_MESA')
        "
        :aria-label="t('TICKET.COMPLEXITY.LABEL')"
        @update:model-value="onComplexity"
      />
    </TicketPropertyRow>

    <!-- Members of the Mesa, not every agent in the account. -->
    <TicketPropertyRow :label="firstAssigneeLabel">
      <!-- O botao "Atribuir a mim" fica embaixo do seletor, na largura toda: ao lado,
           a coluna estreita espremia o nome do responsavel e o proprio botao. -->
      <div class="flex flex-col min-w-0 gap-2">
        <div class="flex items-center w-full min-w-0 gap-2">
          <Avatar
            v-if="selectedAgent"
            :name="selectedAgent.name"
            :src="selectedAgent.thumbnail"
            :size="24"
            rounded-full
            hide-offline-status
            class="flex-shrink-0"
          />
          <TicketSelect
            :model-value="ticket.assignee_id || null"
            :options="agentOptions"
            :disabled="!canUpdate"
            clearable
            :clear-label="t('TICKET.FORM.ASSIGNEE.NONE')"
            :placeholder="t('TICKET.FORM.ASSIGNEE.NONE')"
            :aria-label="firstAssigneeLabel"
            @update:model-value="onAssignee"
          />
        </div>
        <Button
          v-if="canAssignToMe(1, ticket.assignee_id)"
          type="button"
          variant="faded"
          color="blue"
          size="xs"
          icon="i-lucide-user-check"
          class="justify-center w-full"
          data-testid="assign-to-me-1"
          :label="t('TICKET.FORM.ASSIGNEE.ASSIGN_TO_ME')"
          :title="
            t('TICKET.FORM.ASSIGNEE.ASSIGN_TO_ME_TITLE', {
              label: firstAssigneeLabel,
            })
          "
          @click="onAssignee(currentUserId)"
        />
      </div>
      <p v-if="!agents.length" class="text-xs text-n-slate-10">
        {{ t('TICKET.FILTERS.NO_MESA_MEMBERS') }}
      </p>
    </TicketPropertyRow>

    <!-- Os niveis acima do primeiro so existem onde a Mesa usa niveis, e cada um
         pode ficar vazio enquanto o ticket nao for escalado ate ele. -->
    <TicketPropertyRow
      v-for="row in levelRows"
      :key="row.level"
      :label="row.label"
    >
      <div class="flex flex-col min-w-0 gap-2">
        <div class="flex items-center w-full min-w-0 gap-2">
          <Avatar
            v-if="row.selected"
            :name="row.selected.name"
            :src="row.selected.thumbnail"
            :size="24"
            rounded-full
            hide-offline-status
            class="flex-shrink-0"
          />
          <TicketSelect
            :model-value="row.value"
            :options="row.options"
            :disabled="!canUpdate"
            clearable
            :clear-label="t('TICKET.FORM.ASSIGNEE.NONE')"
            :placeholder="t('TICKET.FORM.ASSIGNEE.NONE')"
            :aria-label="row.label"
            @update:model-value="value => onLevelAssignee(row.level, value)"
          />
        </div>
        <Button
          v-if="canAssignToMe(row.level, row.value)"
          type="button"
          variant="faded"
          color="blue"
          size="xs"
          icon="i-lucide-user-check"
          class="justify-center w-full"
          :data-testid="`assign-to-me-${row.level}`"
          :label="t('TICKET.FORM.ASSIGNEE.ASSIGN_TO_ME')"
          :title="
            t('TICKET.FORM.ASSIGNEE.ASSIGN_TO_ME_TITLE', { label: row.label })
          "
          @click="onLevelAssignee(row.level, currentUserId)"
        />
      </div>
      <p v-if="!row.options.length" class="text-xs text-n-slate-10">
        {{ t('TICKET.FORM.ASSIGNEE.NO_LEVEL_MEMBERS') }}
      </p>
    </TicketPropertyRow>

    <TicketPropertyRow :label="t('TICKET.DETAIL.PROPERTIES.DUE_DATE')">
      <input
        type="datetime-local"
        :value="dueDateLocal"
        :disabled="!canUpdate"
        class="h-9 w-full px-2.5 rounded-lg border border-n-weak bg-n-solid-1 text-sm text-n-slate-12 focus:border-n-brand focus:outline-none"
        @change="onDueDate($event.target.value)"
      />
    </TicketPropertyRow>

    <TicketPropertyRow :label="t('TICKET.DETAIL.PROPERTIES.SCHEDULED_AT')">
      <input
        type="datetime-local"
        :value="scheduledAtLocal"
        :disabled="!canUpdate"
        class="h-9 w-full px-2.5 rounded-lg border border-n-weak bg-n-solid-1 text-sm text-n-slate-12 focus:border-n-brand focus:outline-none"
        @change="onScheduledAt($event.target.value)"
      />
    </TicketPropertyRow>

    <!-- Horas estimadas: o mesmo campo da Estimativa original do Desenvolvimento (a Mesa de
         Desenvolvimento ja o mostra no bloco abaixo). Entra na mensagem ao cliente como
         {{horas}}. -->
    <TicketPropertyRow
      v-if="!isDevMesa"
      :label="t('TICKET.DETAIL.PROPERTIES.ESTIMATED_HOURS')"
    >
      <input
        type="number"
        min="0"
        step="0.5"
        :value="customAttributes.estimativa_original_horas || ''"
        :disabled="!canUpdate"
        class="h-9 w-full px-2.5 rounded-lg border border-n-weak bg-n-solid-1 text-sm text-n-slate-12 focus:border-n-brand focus:outline-none"
        data-testid="estimated-hours"
        @change="
          onCustomAttribute(
            'estimativa_original_horas',
            $event.target.value ? Number($event.target.value) : null
          )
        "
      />
    </TicketPropertyRow>

    <!-- So' aparece em Mesa com o Modulo de Desenvolvimento ligado - nas demais
         este bloco nem existe, nada muda ali. -->
    <template v-if="isDevMesa">
      <div class="h-px bg-n-weak" />

      <h3 class="text-xs font-medium tracking-wide uppercase text-n-slate-10">
        {{ t('TICKET.DEVELOPMENT_FIELDS.TITLE') }}
      </h3>

      <TicketPropertyRow :label="t('TICKET.DEVELOPMENT_FIELDS.TYPE.LABEL')">
        <TicketSelect
          :model-value="ticket.development_type || null"
          :options="developmentTypeOptions"
          :disabled="!canUpdate"
          clearable
          :clear-label="t('TICKET.DEVELOPMENT_FIELDS.TYPE.NONE')"
          :placeholder="t('TICKET.DEVELOPMENT_FIELDS.TYPE.NONE')"
          :aria-label="t('TICKET.DEVELOPMENT_FIELDS.TYPE.LABEL')"
          @update:model-value="onDevelopmentType"
        />
      </TicketPropertyRow>

      <TicketPropertyRow :label="t('TICKET.DEVELOPMENT_FIELDS.SPRINT.LABEL')">
        <TicketSelect
          :model-value="ticket.sprint_id || null"
          :options="sprintOptions"
          :disabled="!canUpdate"
          clearable
          :clear-label="t('TICKET.DEVELOPMENT_FIELDS.SPRINT.BACKLOG')"
          :placeholder="t('TICKET.DEVELOPMENT_FIELDS.SPRINT.BACKLOG')"
          :aria-label="t('TICKET.DEVELOPMENT_FIELDS.SPRINT.LABEL')"
          @update:model-value="onSprint"
        />
      </TicketPropertyRow>

      <!-- Modulos que o dev alterou, pra quem compila (Ingrid, 2026-12-02). A
           caixinha vale pro ticket todo: a DLL tem compilacao propria. -->
      <TicketPropertyRow :label="t('TICKET.DEVELOPMENT_FIELDS.COMPILE.LABEL')">
        <div class="flex flex-wrap items-center gap-3">
          <div class="flex-1 min-w-40">
            <TicketSelect
              :model-value="ticket.compile_modules || []"
              :options="compileModuleOptions"
              :disabled="!canUpdate"
              multiple
              show-search
              :search-placeholder="
                t('TICKET.DEVELOPMENT_FIELDS.COMPILE.SEARCH')
              "
              :placeholder="t('TICKET.DEVELOPMENT_FIELDS.COMPILE.PLACEHOLDER')"
              :aria-label="t('TICKET.DEVELOPMENT_FIELDS.COMPILE.LABEL')"
              @update:model-value="onCompileModules"
            />
          </div>
          <label class="flex items-center gap-2 text-sm whitespace-nowrap">
            <input
              type="checkbox"
              :checked="!!ticket.compile_dll"
              :disabled="!canUpdate"
              @change="onCompileDll($event.target.checked)"
            />
            {{ t('TICKET.DEVELOPMENT_FIELDS.COMPILE.DLL') }}
          </label>
        </div>
      </TicketPropertyRow>

      <TicketPropertyRow
        :label="t('TICKET.DEVELOPMENT_FIELDS.RESOLUCAO.LABEL')"
      >
        <TicketSelect
          :model-value="customAttributes.resolucao || null"
          :options="resolucaoOptions"
          :disabled="!canUpdate"
          clearable
          :clear-label="t('TICKET.DEVELOPMENT_FIELDS.RESOLUCAO.NONE')"
          :placeholder="t('TICKET.DEVELOPMENT_FIELDS.RESOLUCAO.NONE')"
          :aria-label="t('TICKET.DEVELOPMENT_FIELDS.RESOLUCAO.LABEL')"
          @update:model-value="value => onCustomAttribute('resolucao', value)"
        />
      </TicketPropertyRow>

      <TicketPropertyRow :label="t('TICKET.DEVELOPMENT_FIELDS.FEATURE.LABEL')">
        <input
          type="text"
          :value="listToText(customAttributes.feature)"
          :disabled="!canUpdate"
          class="h-9 w-full px-2.5 rounded-lg border border-n-weak bg-n-solid-1 text-sm text-n-slate-12 focus:border-n-brand focus:outline-none"
          :placeholder="t('TICKET.DEVELOPMENT_FIELDS.FEATURE.PLACEHOLDER')"
          @change="onCustomListAttribute('feature', $event.target.value)"
        />
      </TicketPropertyRow>

      <TicketPropertyRow
        :label="t('TICKET.DEVELOPMENT_FIELDS.DETALHES_OCULTOS.LABEL')"
      >
        <input
          type="text"
          :value="listToText(customAttributes.detalhes_ocultos)"
          :disabled="!canUpdate"
          class="h-9 w-full px-2.5 rounded-lg border border-n-weak bg-n-solid-1 text-sm text-n-slate-12 focus:border-n-brand focus:outline-none"
          :placeholder="
            t('TICKET.DEVELOPMENT_FIELDS.DETALHES_OCULTOS.PLACEHOLDER')
          "
          @change="
            onCustomListAttribute('detalhes_ocultos', $event.target.value)
          "
        />
      </TicketPropertyRow>

      <TicketPropertyRow
        :label="t('TICKET.DEVELOPMENT_FIELDS.ESTIMATIVA_HORAS')"
      >
        <input
          type="number"
          min="0"
          step="0.5"
          :value="customAttributes.estimativa_original_horas || ''"
          :disabled="!canUpdate"
          class="h-9 w-full px-2.5 rounded-lg border border-n-weak bg-n-solid-1 text-sm text-n-slate-12 focus:border-n-brand focus:outline-none"
          @change="
            onCustomAttribute(
              'estimativa_original_horas',
              $event.target.value ? Number($event.target.value) : null
            )
          "
        />
      </TicketPropertyRow>

      <TicketPropertyRow
        :label="t('TICKET.DEVELOPMENT_FIELDS.TEMPO_TESTE_HORAS')"
      >
        <input
          type="number"
          min="0"
          step="0.5"
          :value="customAttributes.tempo_teste_horas || ''"
          :disabled="!canUpdate"
          class="h-9 w-full px-2.5 rounded-lg border border-n-weak bg-n-solid-1 text-sm text-n-slate-12 focus:border-n-brand focus:outline-none"
          @change="
            onCustomAttribute(
              'tempo_teste_horas',
              $event.target.value ? Number($event.target.value) : null
            )
          "
        />
      </TicketPropertyRow>

      <TicketPropertyRow :label="t('TICKET.DEVELOPMENT_FIELDS.DATA_LIMITE')">
        <input
          type="date"
          :value="customAttributes.data_limite || ''"
          :disabled="!canUpdate"
          class="h-9 w-full px-2.5 rounded-lg border border-n-weak bg-n-solid-1 text-sm text-n-slate-12 focus:border-n-brand focus:outline-none"
          @change="
            onCustomAttribute('data_limite', $event.target.value || null)
          "
        />
      </TicketPropertyRow>

      <div class="flex flex-wrap items-center gap-4">
        <label class="flex items-center gap-2">
          <input
            type="checkbox"
            :checked="!!customAttributes.retrabalho"
            :disabled="!canUpdate"
            @change="onCustomAttribute('retrabalho', $event.target.checked)"
          />
          {{ t('TICKET.DEVELOPMENT_FIELDS.RETRABALHO') }}
        </label>
        <label class="flex items-center gap-2">
          <input
            type="checkbox"
            :checked="!!customAttributes.feito_triagem"
            :disabled="!canUpdate"
            @change="onCustomAttribute('feito_triagem', $event.target.checked)"
          />
          {{ t('TICKET.DEVELOPMENT_FIELDS.FEITO_TRIAGEM') }}
        </label>
      </div>
    </template>

    <div class="h-px bg-n-weak" />

    <!-- Read-only context, side by side on anything but a phone. -->
    <div class="grid grid-cols-1 gap-4 sm:grid-cols-2 min-w-0">
      <div class="flex flex-col gap-1 min-w-0">
        <span class="text-xs tracking-wide uppercase text-n-slate-10">
          {{ t('TICKET.DETAIL.FOLLOWERS.TITLE') }}
        </span>
        <span
          v-if="followers.length"
          class="text-sm truncate text-n-slate-12"
          :title="followers.map(follower => follower.name).join(', ')"
        >
          {{ followers.map(follower => follower.name).join(', ') }}
        </span>
        <span v-else class="text-sm text-n-slate-10">
          {{ t('TICKET.DETAIL.FOLLOWERS.EMPTY') }}
        </span>
      </div>

      <div class="flex flex-col gap-1 min-w-0">
        <span class="text-xs tracking-wide uppercase text-n-slate-10">
          {{ t('TICKET.DETAIL.ORIGIN.TITLE') }}
        </span>
        <span class="text-sm text-n-slate-12">{{ createdAt }}</span>
        <span class="text-sm truncate text-n-slate-11" :title="origin">
          {{ origin }}
        </span>
        <span
          v-if="ticket.created_by"
          class="text-sm truncate text-n-slate-11"
          :title="ticket.created_by.name"
        >
          {{ ticket.created_by.name }}
        </span>
      </div>
    </div>
  </section>
</template>
