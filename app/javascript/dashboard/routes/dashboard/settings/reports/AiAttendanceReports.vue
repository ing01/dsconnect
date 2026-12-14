<script setup>
/**
 * "Atendimentos da IA": uma linha por conversa que o Agente de atendimento atendeu,
 * com o desfecho (resolvida, passada ao suporte, assumida, com a IA) e o sinal de
 * que ele não entendeu o cliente. Exporta em PDF (apresentação) e Excel (edição).
 *
 * Os cartões são também o filtro: clicar em um mostra só aquelas conversas, na tela e
 * no arquivo exportado.
 */
import { computed, onBeforeUnmount, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { downloadBlob } from 'dashboard/helper/downloadHelper';
import { frontendURL, conversationUrl } from 'dashboard/helper/URLHelper';
import AiAttendanceReportsAPI from 'dashboard/api/aiAttendanceReports';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import AiConversationDialog from './components/AiConversationDialog.vue';

const { t } = useI18n();
const store = useStore();

const inboxes = useMapGetter('inboxes/getInboxes');
const accountId = useMapGetter('getCurrentAccountId');

// `color` e `badge` identificam cada desfecho nos cartões e nas conversas.
const CARDS = [
  {
    key: '',
    summary: 'total',
    label: 'TOTAL',
    icon: 'i-lucide-messages-square',
    color: 'text-n-slate-12',
  },
  {
    key: 'resolved',
    label: 'RESOLVED',
    icon: 'i-lucide-circle-check',
    color: 'text-n-teal-11',
    badge: 'bg-n-teal-3 text-n-teal-11',
  },
  {
    key: 'handed_off',
    label: 'HANDED_OFF',
    icon: 'i-lucide-headset',
    color: 'text-n-blue-11',
    badge: 'bg-n-blue-3 text-n-blue-11',
  },
  {
    key: 'taken_over',
    label: 'TAKEN_OVER',
    icon: 'i-lucide-user-check',
    color: 'text-n-amber-11',
    badge: 'bg-n-amber-3 text-n-amber-11',
  },
  {
    key: 'with_ai',
    label: 'WITH_AI',
    icon: 'i-lucide-bot',
    color: 'text-n-slate-11',
    badge: 'bg-n-alpha-2 text-n-slate-12',
  },
  {
    key: 'no_request',
    label: 'NO_REQUEST',
    icon: 'i-lucide-hand',
    color: 'text-n-slate-11',
    badge: 'bg-n-alpha-2 text-n-slate-11',
  },
  {
    key: 'not_understood',
    label: 'NOT_UNDERSTOOD',
    icon: 'i-lucide-circle-help',
    color: 'text-n-ruby-11',
  },
];

const badgeOf = outcome =>
  CARDS.find(card => card.key === outcome)?.badge || 'bg-n-alpha-2';

// Quanto esperar entre as consultas, e quantas fazer, pelo arquivo completo.
const POLL_MS = 3000;
const POLL_LIMIT = 200;

const pad = value => String(value).padStart(2, '0');
const isoDate = date =>
  `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;

const defaultFilters = () => {
  const today = new Date();
  return {
    from: isoDate(new Date(today.getFullYear(), today.getMonth(), 1)),
    to: isoDate(today),
    inboxId: '',
    outcome: '',
  };
};

const filters = ref(defaultFilters());
const rows = ref([]);
const summary = ref(null);
const themes = ref([]);
// Linhas com a ficha inteira aberta.
const expanded = ref(new Set());
const meta = ref({ count: 0, page: 1, per_page: 25 });
const isLoading = ref(false);
const exporting = ref('');
const includeMessages = ref(false);
const conversationDialog = ref(null);

const params = () => ({
  from: filters.value.from || undefined,
  to: filters.value.to || undefined,
  inbox_id: filters.value.inboxId || undefined,
  outcome: filters.value.outcome || undefined,
});

const pageCount = computed(() =>
  Math.max(1, Math.ceil(meta.value.count / meta.value.per_page))
);

const load = async (page = 1) => {
  isLoading.value = true;
  try {
    const { data } = await AiAttendanceReportsAPI.fetch({ ...params(), page });
    rows.value = data.payload;
    summary.value = data.summary;
    themes.value = data.themes || [];
    expanded.value = new Set();
    meta.value = data.meta;
  } catch (error) {
    useAlert(error?.response?.data?.error || t('AI_ATTENDANCE_REPORTS.ERROR'));
  } finally {
    isLoading.value = false;
  }
};

const selectOutcome = outcome => {
  filters.value.outcome = outcome;
  load();
};

const clear = () => {
  filters.value = defaultFilters();
  load();
};

// Sair da tela para de consultar.
let isGone = false;
onBeforeUnmount(() => {
  isGone = true;
});

const waitForExport = async (id, attempt = 0) => {
  await new Promise(resolve => {
    setTimeout(resolve, POLL_MS);
  });
  if (isGone) return false;

  const { data } = await AiAttendanceReportsAPI.fullExportStatus(id);
  if (data.status === 'completed') return true;
  if (data.status === 'failed' || attempt >= POLL_LIMIT) {
    useAlert(data.error_message || t('AI_ATTENDANCE_REPORTS.EXPORT_ERROR'));
    return false;
  }
  return waitForExport(id, attempt + 1);
};

// O arquivo é sempre montado em segundo plano: detalhado, passa do tempo limite.
const fetchFile = async format => {
  const { data } = await AiAttendanceReportsAPI.requestFullExport(format, {
    ...params(),
    include_messages: includeMessages.value,
  });
  useAlert(t('AI_ATTENDANCE_REPORTS.PREPARING'));
  if (!(await waitForExport(data.id))) return null;

  return AiAttendanceReportsAPI.downloadFullExport(data.id);
};

const exportFile = async format => {
  if (exporting.value) return;

  exporting.value = format;
  try {
    const response = await fetchFile(format);
    if (!response) return;

    downloadBlob(
      response.data,
      `atendimentos-ia.${format}`,
      response.headers?.['content-disposition']
    );
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('AI_ATTENDANCE_REPORTS.EXPORT_ERROR')
    );
  } finally {
    exporting.value = '';
  }
};

const percent = card => {
  const total = summary.value?.total;
  if (!total || !card.key) return '';

  return `${Math.round((summary.value[card.key] * 100) / total)}%`;
};

const toggleDetails = id => {
  const next = new Set(expanded.value);
  if (!next.delete(id)) next.add(id);
  expanded.value = next;
};

const hasDetails = row =>
  Boolean(row.details || row.steps?.length || row.overview);

// Fechada, a conversa mostra o essencial; aberta, a ficha inteira.
const fieldsOf = row => {
  const isOpen = expanded.value.has(row.id);
  return [
    ['SUBJECT', row.subject],
    ['DETAILS', isOpen && row.details],
    ['DONE', isOpen && row.done],
    ['SITUATION', row.situation],
    ['RESOLUTION', row.resolution],
    ['PENDING', row.pending],
    ['OVERVIEW', isOpen && row.overview],
    ['SIGNAL', row.signal],
    ['REASON', row.handoff_reason],
    ['QUEUE', row.queue],
    ['ASSIGNEE', row.assignee],
    ['TICKET', row.ticket],
  ].filter(([, value]) => value);
};

const conversationLink = row =>
  frontendURL(
    conversationUrl({ accountId: accountId.value, id: row.display_id })
  );

const openConversation = row =>
  conversationDialog.value.open(row, conversationLink(row));

onMounted(() => {
  store.dispatch('inboxes/get');
  load();
});
</script>

<template>
  <div class="flex flex-col gap-4 p-6 overflow-auto min-w-0">
    <div class="flex flex-wrap items-start justify-between gap-3">
      <div class="flex-1 min-w-64">
        <h1 class="text-xl font-medium text-n-slate-12">
          {{ t('AI_ATTENDANCE_REPORTS.TITLE') }}
        </h1>
        <p class="m-0 text-sm text-n-slate-11">
          {{ t('AI_ATTENDANCE_REPORTS.DESC') }}
        </p>
      </div>
      <div class="flex flex-col items-end gap-2 shrink-0">
        <div class="flex gap-2">
          <Button
            type="button"
            icon="i-lucide-file-text"
            :label="t('AI_ATTENDANCE_REPORTS.EXPORT_PDF')"
            :is-loading="exporting === 'pdf'"
            :disabled="!!exporting || meta.count === 0"
            data-testid="ai-export-pdf"
            @click="exportFile('pdf')"
          />
          <Button
            faded
            slate
            type="button"
            icon="i-lucide-sheet"
            :label="t('AI_ATTENDANCE_REPORTS.EXPORT_XLSX')"
            :is-loading="exporting === 'xlsx'"
            :disabled="!!exporting || meta.count === 0"
            data-testid="ai-export-xlsx"
            @click="exportFile('xlsx')"
          />
        </div>
        <label class="flex items-center gap-2 m-0 text-sm text-n-slate-11">
          <input
            v-model="includeMessages"
            type="checkbox"
            class="m-0"
            data-testid="ai-include-messages"
          />
          {{ t('AI_ATTENDANCE_REPORTS.INCLUDE_MESSAGES') }}
        </label>
      </div>
    </div>

    <!-- `!mb-0`: o estilo global dos campos tem margem embaixo, que desalinhava
         as datas do seletor e dos botões. -->
    <div
      class="grid items-end gap-3 p-4 border rounded-xl border-n-weak bg-n-solid-1 sm:grid-cols-2 lg:grid-cols-[1fr_1fr_1.5fr_auto] min-w-0"
    >
      <label class="flex flex-col gap-1 min-w-0">
        <span class="text-xs font-medium text-n-slate-11">
          {{ t('AI_ATTENDANCE_REPORTS.FILTERS.FROM') }}
        </span>
        <input
          v-model="filters.from"
          type="date"
          class="w-full h-10 text-sm !mb-0"
          data-testid="ai-filter-from"
        />
      </label>
      <label class="flex flex-col gap-1 min-w-0">
        <span class="text-xs font-medium text-n-slate-11">
          {{ t('AI_ATTENDANCE_REPORTS.FILTERS.TO') }}
        </span>
        <input
          v-model="filters.to"
          type="date"
          class="w-full h-10 text-sm !mb-0"
          data-testid="ai-filter-to"
        />
      </label>
      <label class="flex flex-col gap-1 min-w-0">
        <span class="text-xs font-medium text-n-slate-11">
          {{ t('AI_ATTENDANCE_REPORTS.FILTERS.INBOX') }}
        </span>
        <select v-model="filters.inboxId" class="w-full h-10 text-sm !mb-0">
          <option value="">
            {{ t('AI_ATTENDANCE_REPORTS.FILTERS.ALL') }}
          </option>
          <option v-for="inbox in inboxes" :key="inbox.id" :value="inbox.id">
            {{ inbox.name }}
          </option>
        </select>
      </label>
      <div class="flex gap-2">
        <Button
          type="button"
          :label="t('AI_ATTENDANCE_REPORTS.FILTERS.APPLY')"
          :is-loading="isLoading"
          data-testid="ai-apply"
          @click="load(1)"
        />
        <Button
          faded
          slate
          type="button"
          :label="t('AI_ATTENDANCE_REPORTS.FILTERS.CLEAR')"
          @click="clear"
        />
      </div>
    </div>

    <div
      v-if="summary"
      class="grid grid-cols-2 gap-3 md:grid-cols-4 2xl:grid-cols-7 min-w-0"
    >
      <button
        v-for="card in CARDS"
        :key="card.label"
        type="button"
        class="flex flex-col justify-between h-auto gap-2 p-4 text-left border rounded-xl bg-n-solid-1 hover:bg-n-alpha-1 min-w-0"
        :class="
          filters.outcome === card.key ? 'border-n-brand' : 'border-n-weak'
        "
        :aria-pressed="filters.outcome === card.key"
        :data-testid="`ai-card-${card.summary || card.key}`"
        @click="selectOutcome(card.key)"
      >
        <span class="flex items-start justify-between w-full gap-2">
          <span class="text-xs leading-4 text-n-slate-11">
            {{ t(`AI_ATTENDANCE_REPORTS.CARDS.${card.label}`) }}
          </span>
          <span class="size-4 shrink-0" :class="[card.icon, card.color]" />
        </span>
        <span class="flex items-baseline gap-2">
          <span class="text-2xl font-medium" :class="card.color">
            {{ summary[card.summary || card.key] }}
          </span>
          <span class="text-xs text-n-slate-11">{{ percent(card) }}</span>
        </span>
      </button>
    </div>

    <div
      v-if="themes.length"
      class="flex flex-wrap items-center gap-2 text-xs text-n-slate-11"
      data-testid="ai-themes"
    >
      <span class="font-medium">{{ t('AI_ATTENDANCE_REPORTS.THEMES') }}</span>
      <span
        v-for="[theme, count] in themes"
        :key="theme"
        class="px-2 py-0.5 rounded-md bg-n-alpha-2 text-n-slate-12"
      >
        {{ theme }} · {{ count }}
      </span>
    </div>

    <p
      v-if="meta.without_summary"
      class="m-0 text-xs text-n-slate-11"
      data-testid="ai-summarizing"
    >
      {{
        t('AI_ATTENDANCE_REPORTS.SUMMARIZING', {
          count: meta.without_summary,
        })
      }}
    </p>

    <div v-if="isLoading" class="flex items-center justify-center p-8">
      <Spinner />
    </div>

    <p
      v-else-if="!rows.length"
      class="p-6 m-0 text-sm text-center border border-dashed rounded-xl border-n-weak text-n-slate-11"
      data-testid="ai-empty"
    >
      {{ t('AI_ATTENDANCE_REPORTS.EMPTY') }}
    </p>

    <div v-else class="flex flex-col gap-2">
      <article
        v-for="row in rows"
        :key="row.id"
        class="flex flex-col gap-2 p-4 border rounded-xl border-n-weak bg-n-solid-1 min-w-0"
        data-testid="ai-row"
      >
        <div class="flex flex-wrap items-center gap-x-3 gap-y-1 text-sm">
          <router-link
            :to="conversationLink(row)"
            class="font-medium text-n-blue-11"
          >
            #{{ row.display_id }}
          </router-link>
          <span class="font-medium text-n-slate-12">{{ row.contact }}</span>
          <span v-if="row.company" class="text-n-slate-11">
            {{ row.company }}
          </span>
          <span class="text-n-slate-11">{{ row.started_at }}</span>
          <Button
            faded
            slate
            xs
            type="button"
            icon="i-lucide-messages-square"
            class="ltr:ml-auto rtl:mr-auto"
            :label="t('AI_ATTENDANCE_REPORTS.CONVERSATION.VIEW')"
            data-testid="ai-view-conversation"
            @click="openConversation(row)"
          />
          <span class="px-2 py-0.5 rounded-md" :class="badgeOf(row.outcome)">
            {{ row.outcome_label }}
          </span>
          <span
            v-if="row.not_understood"
            class="px-2 py-0.5 rounded-md bg-n-ruby-3 text-n-ruby-11"
          >
            {{ t('AI_ATTENDANCE_REPORTS.CARDS.NOT_UNDERSTOOD') }}
          </span>
        </div>
        <div
          v-if="row.headline"
          class="flex flex-wrap items-center gap-2 text-sm"
        >
          <span class="font-medium break-words text-n-slate-12">
            {{ row.headline }}
          </span>
          <span
            v-if="row.theme"
            class="px-2 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-11"
          >
            {{ row.theme }}
          </span>
          <span v-if="row.duration" class="text-xs text-n-slate-11">
            {{ t('AI_ATTENDANCE_REPORTS.DURATION', { value: row.duration }) }}
          </span>
        </div>
        <dl class="grid gap-x-3 gap-y-1 m-0 text-sm md:grid-cols-[10rem_1fr]">
          <template v-for="[label, value] in fieldsOf(row)" :key="label">
            <dt class="text-n-slate-11">
              {{ t(`AI_ATTENDANCE_REPORTS.FIELDS.${label}`) }}
            </dt>
            <dd
              class="m-0 break-words whitespace-pre-line text-n-slate-12"
              :class="{ 'line-clamp-3': !expanded.has(row.id) }"
            >
              {{ value }}
            </dd>
          </template>
        </dl>
        <Button
          v-if="hasDetails(row)"
          link
          xs
          type="button"
          class="self-start"
          :label="
            expanded.has(row.id)
              ? t('AI_ATTENDANCE_REPORTS.LESS')
              : t('AI_ATTENDANCE_REPORTS.MORE')
          "
          data-testid="ai-details"
          @click="toggleDetails(row.id)"
        />
      </article>
    </div>

    <div
      v-if="meta.count > meta.per_page"
      class="flex items-center justify-between gap-3 text-sm text-n-slate-11"
    >
      <span>
        {{
          t('AI_ATTENDANCE_REPORTS.PAGE_OF', {
            page: meta.page,
            pages: pageCount,
            count: meta.count,
          })
        }}
      </span>
      <div class="flex gap-2">
        <Button
          faded
          slate
          sm
          type="button"
          icon="i-lucide-chevron-left"
          :disabled="meta.page <= 1 || isLoading"
          :label="t('AI_ATTENDANCE_REPORTS.PREVIOUS')"
          @click="load(meta.page - 1)"
        />
        <Button
          faded
          slate
          sm
          type="button"
          icon="i-lucide-chevron-right"
          :disabled="meta.page >= pageCount || isLoading"
          :label="t('AI_ATTENDANCE_REPORTS.NEXT')"
          data-testid="ai-next"
          @click="load(meta.page + 1)"
        />
      </div>
    </div>

    <AiConversationDialog ref="conversationDialog" />
  </div>
</template>
