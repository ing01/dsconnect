<script setup>
// Aba Exportar (Configuracoes > Dados): escolhe a planilha, filtra e pede. O
// arquivo e' montado em segundo plano; a lista de baixo mostra o andamento e o
// botao de baixar quando fica pronto. So' administrador chega aqui.
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import DataExportsAPI from 'dashboard/api/dataExports';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import ClearableDateInput from 'dashboard/components-next/input/ClearableDateInput.vue';
import { formatDate, statusDotClass } from '../importStatus';
import {
  EXPORT_KINDS,
  POLL_EXPORTS_MS,
  STATUS_VALUES,
  buildFilters,
  emptyFilters,
  isActiveExport,
} from '../exportKinds';

const { t } = useI18n();
const teams = useMapGetter('teams/getTeams');
const inboxes = useMapGetter('inboxes/getInboxes');

const exportsList = ref([]);
const isLoading = ref(true);
const submittingKind = ref(null);
const forms = reactive(
  Object.fromEntries(EXPORT_KINDS.map(kind => [kind.key, emptyFilters()]))
);
let pollTimer = null;

const kindLabel = key =>
  t(`DATA_IMPORTS.EXPORT.KINDS.${key.toUpperCase()}.TITLE`);

const statusOptions = key => [
  { value: '', label: t('DATA_IMPORTS.EXPORT.FILTERS.ANY_STATUS') },
  ...(STATUS_VALUES[key] || []).map(value => ({
    value,
    label: t(`DATA_IMPORTS.EXPORT.STATUS_OPTIONS.${value.toUpperCase()}`),
  })),
];
const teamOptions = computed(() => [
  { value: '', label: t('DATA_IMPORTS.EXPORT.FILTERS.ANY_TEAM') },
  ...teams.value.map(team => ({ value: String(team.id), label: team.name })),
]);
const inboxOptions = computed(() => [
  { value: '', label: t('DATA_IMPORTS.EXPORT.FILTERS.ANY_INBOX') },
  ...inboxes.value.map(inbox => ({
    value: String(inbox.id),
    label: inbox.name,
  })),
]);

const hasActive = computed(() => exportsList.value.some(isActiveExport));

const fetchExports = async () => {
  try {
    const { data } = await DataExportsAPI.get();
    exportsList.value = data.payload || [];
  } finally {
    isLoading.value = false;
  }
};

const stopPolling = () => {
  if (pollTimer) window.clearInterval(pollTimer);
  pollTimer = null;
};

const startPolling = () => {
  if (pollTimer) return;
  pollTimer = window.setInterval(async () => {
    if (document.hidden) return;
    await fetchExports();
    if (!hasActive.value) stopPolling();
  }, POLL_EXPORTS_MS);
};

const requestExport = async kind => {
  submittingKind.value = kind;
  try {
    await DataExportsAPI.create({
      kind,
      filters: buildFilters(kind, forms[kind]),
    });
    useAlert(t('DATA_IMPORTS.EXPORT.REQUESTED'));
    await fetchExports();
    startPolling();
  } catch (error) {
    useAlert(
      error?.response?.data?.message || t('DATA_IMPORTS.EXPORT.REQUEST_ERROR')
    );
  } finally {
    submittingKind.value = null;
  }
};

const download = async item => {
  try {
    const { data } = await DataExportsAPI.download(item.id);
    const url = URL.createObjectURL(data);
    const link = document.createElement('a');
    link.href = url;
    link.download = `${item.kind}-${item.id}.xlsx`;
    link.click();
    URL.revokeObjectURL(url);
  } catch (error) {
    useAlert(t('DATA_IMPORTS.EXPORT.DOWNLOAD_ERROR'));
  }
};

const when = seconds => formatDate(seconds ? seconds * 1000 : null);
const filterSummary = item =>
  Object.entries(item.filters || {})
    .map(([key, value]) => `${key}: ${value}`)
    .join(' · ');

onMounted(async () => {
  await fetchExports();
  if (hasActive.value) startPolling();
});
onBeforeUnmount(stopPolling);
</script>

<template>
  <div class="flex flex-col gap-8">
    <p class="max-w-2xl text-body-main text-n-slate-11">
      {{ t('DATA_IMPORTS.EXPORT.INTRO') }}
    </p>

    <div class="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
      <section
        v-for="kind in EXPORT_KINDS"
        :key="kind.key"
        class="flex flex-col gap-4 rounded-xl border border-n-weak bg-n-solid-1 p-5"
        :data-testid="`export-card-${kind.key}`"
      >
        <header class="flex items-start gap-3">
          <span
            class="flex size-9 shrink-0 items-center justify-center rounded-lg bg-n-alpha-2"
          >
            <Icon :icon="kind.icon" class="size-4 text-n-slate-11" />
          </span>
          <div class="flex flex-col gap-0.5">
            <h3 class="text-heading-3 text-n-slate-12">
              {{ kindLabel(kind.key) }}
            </h3>
            <p class="text-body-main text-n-slate-11">
              {{
                t(
                  `DATA_IMPORTS.EXPORT.KINDS.${kind.key.toUpperCase()}.DESCRIPTION`
                )
              }}
            </p>
          </div>
        </header>

        <div v-if="kind.filters.length" class="flex flex-col gap-2">
          <div v-if="kind.filters.includes('period')" class="flex gap-2">
            <ClearableDateInput
              v-model="forms[kind.key].createdFrom"
              class="flex-1"
              :aria-label="t('DATA_IMPORTS.EXPORT.FILTERS.FROM')"
              :title="t('DATA_IMPORTS.EXPORT.FILTERS.FROM')"
            />
            <ClearableDateInput
              v-model="forms[kind.key].createdTo"
              class="flex-1"
              :aria-label="t('DATA_IMPORTS.EXPORT.FILTERS.TO')"
              :title="t('DATA_IMPORTS.EXPORT.FILTERS.TO')"
            />
          </div>
          <Select
            v-if="kind.filters.includes('status')"
            v-model="forms[kind.key].status"
            class="w-full"
            :options="statusOptions(kind.key)"
            :aria-label="t('DATA_IMPORTS.EXPORT.FILTERS.STATUS')"
          />
          <Select
            v-if="kind.filters.includes('team')"
            v-model="forms[kind.key].teamId"
            class="w-full"
            :options="teamOptions"
            :aria-label="t('DATA_IMPORTS.EXPORT.FILTERS.TEAM')"
          />
          <Select
            v-if="kind.filters.includes('inbox')"
            v-model="forms[kind.key].inboxId"
            class="w-full"
            :options="inboxOptions"
            :aria-label="t('DATA_IMPORTS.EXPORT.FILTERS.INBOX')"
          />
        </div>

        <Button
          class="mt-auto self-start"
          icon="i-lucide-file-spreadsheet"
          :label="t('DATA_IMPORTS.EXPORT.ACTION')"
          :is-loading="submittingKind === kind.key"
          :disabled="submittingKind !== null"
          @click="requestExport(kind.key)"
        />
      </section>
    </div>

    <section class="flex flex-col gap-3">
      <h3 class="text-heading-2 text-n-slate-12">
        {{ t('DATA_IMPORTS.EXPORT.RECENT.TITLE') }}
      </h3>
      <p
        v-if="!isLoading && !exportsList.length"
        class="text-body-main text-n-slate-11"
      >
        {{ t('DATA_IMPORTS.EXPORT.RECENT.EMPTY') }}
      </p>
      <ul
        v-else
        class="flex flex-col divide-y divide-n-weak rounded-xl border border-n-weak"
      >
        <li
          v-for="item in exportsList"
          :key="item.id"
          class="flex flex-wrap items-center justify-between gap-3 px-4 py-3"
          :data-testid="`export-row-${item.id}`"
        >
          <div class="flex min-w-0 flex-col gap-0.5">
            <span class="text-label text-n-slate-12">
              {{ kindLabel(item.kind) }}
            </span>
            <span class="text-body-main text-n-slate-11">
              {{
                t('DATA_IMPORTS.EXPORT.RECENT.META', {
                  user: item.requested_by || '-',
                  date: when(item.created_at),
                })
              }}
            </span>
            <span
              v-if="filterSummary(item)"
              class="text-body-main text-n-slate-10"
            >
              {{ filterSummary(item) }}
            </span>
            <span
              v-if="item.error_message"
              class="text-body-main text-n-ruby-11"
            >
              {{ item.error_message }}
            </span>
          </div>
          <div class="flex items-center gap-3">
            <span
              class="inline-flex items-center gap-1.5 text-body-main text-n-slate-11"
            >
              <span
                class="size-2 rounded-full"
                :class="statusDotClass(item.status)"
              />
              {{ t(`DATA_IMPORTS.EXPORT.STATUS.${item.status.toUpperCase()}`) }}
            </span>
            <span
              v-if="item.row_count != null"
              class="text-body-main text-n-slate-11"
            >
              {{
                t('DATA_IMPORTS.EXPORT.RECENT.ROWS', { count: item.row_count })
              }}
            </span>
            <Button
              v-if="item.downloadable"
              sm
              faded
              icon="i-lucide-download"
              :label="t('DATA_IMPORTS.EXPORT.RECENT.DOWNLOAD')"
              @click="download(item)"
            />
            <span
              v-else-if="item.status === 'completed'"
              class="text-body-main text-n-slate-10"
            >
              {{ t('DATA_IMPORTS.EXPORT.RECENT.EXPIRED') }}
            </span>
          </div>
        </li>
      </ul>
      <p class="text-body-main text-n-slate-10">
        {{ t('DATA_IMPORTS.EXPORT.RECENT.NOTE') }}
      </p>
    </section>
  </div>
</template>
