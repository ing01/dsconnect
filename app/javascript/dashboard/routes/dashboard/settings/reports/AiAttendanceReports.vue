<script setup>
/**
 * "Atendimentos da IA": uma linha por conversa que o Agente de atendimento atendeu,
 * com o desfecho (resolvida, passada ao suporte, assumida, com a IA) e o sinal de
 * que ele não entendeu o cliente. Exporta em PDF (apresentação) e Excel (edição).
 *
 * Os cartões são também o filtro: clicar em um mostra só aquelas conversas, na tela e
 * no arquivo exportado.
 */
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { downloadBlob } from 'dashboard/helper/downloadHelper';
import { frontendURL, conversationUrl } from 'dashboard/helper/URLHelper';
import AiAttendanceReportsAPI from 'dashboard/api/aiAttendanceReports';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';

const { t } = useI18n();
const store = useStore();

const inboxes = useMapGetter('inboxes/getInboxes');
const accountId = useMapGetter('getCurrentAccountId');

const CARDS = [
  { key: '', summary: 'total', label: 'TOTAL', color: 'text-n-slate-12' },
  { key: 'resolved', label: 'RESOLVED', color: 'text-n-teal-11' },
  { key: 'handed_off', label: 'HANDED_OFF', color: 'text-n-blue-11' },
  { key: 'taken_over', label: 'TAKEN_OVER', color: 'text-n-amber-11' },
  { key: 'with_ai', label: 'WITH_AI', color: 'text-n-slate-11' },
  { key: 'not_understood', label: 'NOT_UNDERSTOOD', color: 'text-n-ruby-11' },
];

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
const meta = ref({ count: 0, page: 1, per_page: 25 });
const isLoading = ref(false);
const exporting = ref('');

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

const exportFile = async format => {
  if (exporting.value) return;

  exporting.value = format;
  try {
    const response = await AiAttendanceReportsAPI.exportFile(format, params());
    downloadBlob(
      response.data,
      `atendimentos-ia.${format}`,
      response.headers?.['content-disposition']
    );
  } catch (error) {
    useAlert(t('AI_ATTENDANCE_REPORTS.EXPORT_ERROR'));
  } finally {
    exporting.value = '';
  }
};

const conversationLink = row =>
  frontendURL(
    conversationUrl({ accountId: accountId.value, id: row.display_id })
  );

onMounted(() => {
  store.dispatch('inboxes/get');
  load();
});
</script>

<template>
  <div class="flex flex-col gap-4 p-6 overflow-auto min-w-0">
    <div class="flex flex-wrap items-start justify-between gap-3">
      <div>
        <h1 class="text-xl font-medium text-n-slate-12">
          {{ t('AI_ATTENDANCE_REPORTS.TITLE') }}
        </h1>
        <p class="text-sm text-n-slate-11">
          {{ t('AI_ATTENDANCE_REPORTS.DESC') }}
        </p>
      </div>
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
    </div>

    <div class="flex flex-wrap items-end gap-3 min-w-0">
      <label class="flex flex-col gap-1">
        <span class="text-xs font-medium text-n-slate-11">
          {{ t('AI_ATTENDANCE_REPORTS.FILTERS.FROM') }}
        </span>
        <input
          v-model="filters.from"
          type="date"
          class="mb-0 text-sm"
          data-testid="ai-filter-from"
        />
      </label>
      <label class="flex flex-col gap-1">
        <span class="text-xs font-medium text-n-slate-11">
          {{ t('AI_ATTENDANCE_REPORTS.FILTERS.TO') }}
        </span>
        <input
          v-model="filters.to"
          type="date"
          class="mb-0 text-sm"
          data-testid="ai-filter-to"
        />
      </label>
      <label class="flex flex-col gap-1">
        <span class="text-xs font-medium text-n-slate-11">
          {{ t('AI_ATTENDANCE_REPORTS.FILTERS.INBOX') }}
        </span>
        <select v-model="filters.inboxId" class="mb-0 text-sm min-w-48">
          <option value="">
            {{ t('AI_ATTENDANCE_REPORTS.FILTERS.ALL') }}
          </option>
          <option v-for="inbox in inboxes" :key="inbox.id" :value="inbox.id">
            {{ inbox.name }}
          </option>
        </select>
      </label>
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

    <div
      v-if="summary"
      class="grid grid-cols-2 gap-3 sm:grid-cols-3 xl:grid-cols-6 min-w-0"
    >
      <button
        v-for="card in CARDS"
        :key="card.label"
        type="button"
        class="flex flex-col gap-1 p-3 text-left border rounded-xl bg-n-solid-1 min-w-0"
        :class="
          filters.outcome === card.key ? 'border-n-brand' : 'border-n-weak'
        "
        :aria-pressed="filters.outcome === card.key"
        :data-testid="`ai-card-${card.summary || card.key}`"
        @click="selectOutcome(card.key)"
      >
        <span class="text-xs text-n-slate-11 truncate">
          {{ t(`AI_ATTENDANCE_REPORTS.CARDS.${card.label}`) }}
        </span>
        <span class="text-2xl font-medium" :class="card.color">
          {{ summary[card.summary || card.key] }}
        </span>
      </button>
    </div>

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
          <span class="px-2 py-0.5 rounded-md bg-n-alpha-2 text-n-slate-12">
            {{ row.outcome_label }}
          </span>
          <span
            v-if="row.not_understood"
            class="px-2 py-0.5 rounded-md bg-n-ruby-3 text-n-ruby-11"
          >
            {{ t('AI_ATTENDANCE_REPORTS.CARDS.NOT_UNDERSTOOD') }}
          </span>
        </div>
        <dl class="grid gap-x-3 gap-y-1 m-0 text-sm md:grid-cols-[10rem_1fr]">
          <template
            v-for="field in [
              ['SUBJECT', row.subject],
              ['SIGNAL', row.signal],
              ['REASON', row.handoff_reason],
              ['QUEUE', row.queue],
              ['ASSIGNEE', row.assignee],
              ['LAST_REPLY', row.last_reply],
              ['TICKET', row.ticket],
            ]"
            :key="field[0]"
          >
            <template v-if="field[1]">
              <dt class="text-n-slate-11">
                {{ t(`AI_ATTENDANCE_REPORTS.FIELDS.${field[0]}`) }}
              </dt>
              <dd class="m-0 break-words text-n-slate-12 line-clamp-3">
                {{ field[1] }}
              </dd>
            </template>
          </template>
        </dl>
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
  </div>
</template>
