<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { debounce } from '@chatwoot/utils';
import { useAlert } from 'dashboard/composables';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { dynamicTime } from 'shared/helpers/timeHelper';

import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import CompanyModulesField from 'dashboard/components-next/Companies/CompanyDetail/CompanyModulesField.vue';
import CompanyNicheField from 'dashboard/components-next/Companies/CompanyDetail/CompanyNicheField.vue';
import CompanySubNicheField from 'dashboard/components-next/Companies/CompanyDetail/CompanySubNicheField.vue';
import { useCompaniesStore } from 'dashboard/stores/companies';

const props = defineProps({
  company: { type: Object, default: () => ({}) },
  isLoading: { type: Boolean, default: false },
});

const { t } = useI18n();
const companiesStore = useCompaniesStore();
const store = useStore();
const agents = useMapGetter('agents/getAgents');
const queues = useMapGetter('queues/getQueues');

const FISCAL_FIELDS = [
  'legalName',
  'cnpj',
  'ie',
  'im',
  'addressZipCode',
  'addressStreet',
  'addressNumber',
  'addressComplement',
  'addressNeighborhood',
  'addressCity',
  'addressState',
];

const classificationLevelOptions = computed(() => [
  { value: 0, label: t('COMPANIES.DETAIL.PROFILE.CLASSIFICATION_LEVEL.NONE') },
  ...[1, 2, 3, 4, 5].map(level => ({
    value: level,
    label: t(`COMPANIES.DETAIL.PROFILE.CLASSIFICATION_LEVEL.L${level}`),
  })),
]);
const statusOptions = computed(() => [
  { value: 'active', label: t('COMPANIES.MANAGEMENT.STATUS.ACTIVE') },
  { value: 'inactive', label: t('COMPANIES.MANAGEMENT.STATUS.INACTIVE') },
]);
const specialistOptions = computed(() => [
  { value: 0, label: t('COMPANIES.DETAIL.PROFILE.SPECIALIST.NONE') },
  ...agents.value.map(agent => ({ value: agent.id, label: agent.name })),
]);

// Fila padrao (pedido da Ingrid, 2026-12-01): o cliente cai direto nela,
// qualquer que seja a caixa. So' as ativas - a inativa o servidor ignora. A
// atual entra mesmo inativa, para o campo nao aparecer vazio.
const defaultQueueOptions = computed(() => [
  { value: 0, label: t('COMPANIES.DETAIL.PROFILE.DEFAULT_QUEUE.NONE') },
  ...(queues.value || [])
    .filter(queue => queue.active || queue.id === props.company?.defaultQueueId)
    .map(queue => ({ value: queue.id, label: queue.name })),
]);

const form = reactive({
  name: '',
  domain: '',
  description: '',
  legalName: '',
  cnpj: '',
  ie: '',
  im: '',
  addressZipCode: '',
  addressStreet: '',
  addressNumber: '',
  addressComplement: '',
  addressNeighborhood: '',
  addressCity: '',
  addressState: '',
  companyNicheId: 0,
  companySubNicheId: 0,
  specialistId: 0,
  defaultQueueId: 0,
  classificationLevel: 0,
  duerulesClient: '',
  status: 'active',
  campaignOptIn: false,
  systemModuleIds: [],
});
const avatarPreviewUrl = ref('');
const isUploadingAvatar = ref(false);
const cnpjLookupState = ref('idle'); // idle | success | error
const cnpjLookupErrorMessage = ref('');

const uiFlags = computed(() => companiesStore.getUIFlags);
const isUpdating = computed(() => uiFlags.value.updatingItem);
const isAvatarBusy = computed(
  () =>
    isUploadingAvatar.value || uiFlags.value.deletingAvatar || isUpdating.value
);

const displayName = computed(
  () => props.company?.name || t('COMPANIES.UNNAMED')
);
const avatarSource = computed(
  () => avatarPreviewUrl.value || props.company?.avatarUrl || ''
);
const isFormInvalid = computed(() => !form.name.trim());
const companyModuleIds = computed(() =>
  (props.company?.systemModules || []).map(m => m.id)
);
const sameModuleSelection = computed(() => {
  const current = [...form.systemModuleIds].map(Number).sort();
  const original = [...companyModuleIds.value].sort();
  return (
    current.length === original.length &&
    current.every((id, index) => id === original[index])
  );
});
const hasChanges = computed(
  () =>
    form.name.trim() !== (props.company?.name || '').trim() ||
    form.domain.trim() !== (props.company?.domain || '').trim() ||
    form.description.trim() !== (props.company?.description || '').trim() ||
    FISCAL_FIELDS.some(
      field => (form[field] || '').trim() !== (props.company?.[field] || '')
    ) ||
    (form.companyNicheId || 0) !== (props.company?.companyNicheId || 0) ||
    (form.companySubNicheId || 0) !== (props.company?.companySubNicheId || 0) ||
    (form.specialistId || 0) !== (props.company?.specialistId || 0) ||
    (form.defaultQueueId || 0) !== (props.company?.defaultQueueId || 0) ||
    (form.classificationLevel || 0) !==
      (props.company?.classificationLevel || 0) ||
    form.duerulesClient.trim() !== (props.company?.duerulesClient || '') ||
    form.status !== (props.company?.status || 'active') ||
    form.campaignOptIn !== Boolean(props.company?.campaignOptIn) ||
    !sameModuleSelection.value
);
const isLookingUpCnpj = computed(() => uiFlags.value.lookingUpCnpj);

const summary = computed(() => {
  const { createdAt, lastActivityAt } = props.company || {};
  return [
    createdAt &&
      t('COMPANIES.DETAIL.PROFILE.CREATED_AT', {
        date: dynamicTime(createdAt),
      }),
    lastActivityAt &&
      t('COMPANIES.DETAIL.PROFILE.LAST_ACTIVE', {
        date: dynamicTime(lastActivityAt),
      }),
  ]
    .filter(Boolean)
    .join(' • ');
});

const syncForm = company => {
  form.name = company?.name || '';
  form.domain = company?.domain || '';
  form.description = company?.description || '';
  FISCAL_FIELDS.forEach(field => {
    form[field] = company?.[field] || '';
  });
  form.companyNicheId = company?.companyNicheId || 0;
  form.companySubNicheId = company?.companySubNicheId || 0;
  form.specialistId = company?.specialistId || 0;
  form.defaultQueueId = company?.defaultQueueId || 0;
  form.classificationLevel = company?.classificationLevel || 0;
  form.duerulesClient = company?.duerulesClient || '';
  form.status = company?.status || 'active';
  form.campaignOptIn = Boolean(company?.campaignOptIn);
  form.systemModuleIds = (company?.systemModules || []).map(m => m.id);
  cnpjLookupState.value = 'idle';
  cnpjLookupErrorMessage.value = '';
};

const isCurrentCompany = companyId => Number(props.company?.id) === companyId;

watch(
  () => [
    props.company?.id,
    props.company?.name,
    props.company?.domain,
    props.company?.description,
    props.company?.avatarUrl,
    ...FISCAL_FIELDS.map(field => props.company?.[field]),
    props.company?.companyNicheId,
    props.company?.companySubNicheId,
    props.company?.specialistId,
    props.company?.defaultQueueId,
    props.company?.classificationLevel,
    props.company?.duerulesClient,
    props.company?.status,
    props.company?.campaignOptIn,
    JSON.stringify(props.company?.systemModules || []),
  ],
  () => {
    avatarPreviewUrl.value = '';
    syncForm(props.company);
  },
  { immediate: true }
);

const handleAvatarUpload = async ({ file, url }) => {
  avatarPreviewUrl.value = url;
  isUploadingAvatar.value = true;
  try {
    await companiesStore.update({ id: props.company.id, avatar: file });
    useAlert(t('COMPANIES.DETAIL.AVATAR.UPLOAD_SUCCESS'));
  } catch {
    avatarPreviewUrl.value = '';
    useAlert(t('COMPANIES.DETAIL.AVATAR.UPLOAD_ERROR'));
  } finally {
    isUploadingAvatar.value = false;
  }
};

const handleAvatarDelete = async () => {
  try {
    await companiesStore.deleteCompanyAvatar(props.company.id);
    avatarPreviewUrl.value = '';
    useAlert(t('COMPANIES.DETAIL.AVATAR.DELETE_SUCCESS'));
  } catch {
    useAlert(t('COMPANIES.DETAIL.AVATAR.DELETE_ERROR'));
  }
};

const handleUpdateCompany = async () => {
  const companyId = Number(props.company.id);

  try {
    const updated = await companiesStore.update({
      id: companyId,
      name: form.name.trim(),
      domain: form.domain.trim() || null,
      description: form.description.trim() || null,
      ...FISCAL_FIELDS.reduce((attrs, field) => {
        attrs[field] = form[field].trim() || null;
        return attrs;
      }, {}),
      companyNicheId: form.companyNicheId || null,
      companySubNicheId: form.companySubNicheId || null,
      specialistId: form.specialistId || null,
      defaultQueueId: form.defaultQueueId || null,
      classificationLevel: form.classificationLevel || null,
      duerulesClient: form.duerulesClient.trim() || null,
      status: form.status,
      campaignOptIn: form.campaignOptIn,
      systemModuleIds: form.systemModuleIds,
    });
    if (!isCurrentCompany(companyId)) return;

    syncForm(updated);
    useAlert(t('COMPANIES.DETAIL.PROFILE.MESSAGES.UPDATE_SUCCESS'));
  } catch {
    if (!isCurrentCompany(companyId)) return;

    syncForm(props.company);
    useAlert(t('COMPANIES.DETAIL.PROFILE.MESSAGES.UPDATE_ERROR'));
  }
};

const handleCnpjLookup = async () => {
  const digitsOnly = form.cnpj.replace(/\D/g, '');
  if (digitsOnly.length !== 14) return;

  try {
    const data = await companiesStore.lookupCnpj(digitsOnly);
    form.cnpj = data.cnpj;
    form.legalName = data.legalName || form.legalName;
    if (!form.name.trim()) form.name = data.name || '';
    form.addressZipCode = data.addressZipCode || form.addressZipCode;
    form.addressStreet = data.addressStreet || form.addressStreet;
    form.addressNumber = data.addressNumber || form.addressNumber;
    form.addressComplement = data.addressComplement || form.addressComplement;
    form.addressNeighborhood =
      data.addressNeighborhood || form.addressNeighborhood;
    form.addressCity = data.addressCity || form.addressCity;
    form.addressState = data.addressState || form.addressState;
    cnpjLookupState.value = 'success';
  } catch (error) {
    cnpjLookupErrorMessage.value =
      error.message || t('COMPANIES.DETAIL.PROFILE.CNPJ_LOOKUP.ERROR');
    cnpjLookupState.value = 'error';
  }
};

const debouncedCnpjLookup = debounce(handleCnpjLookup, 400);

watch(
  () => form.cnpj,
  value => {
    if (value.replace(/\D/g, '').length === 14) debouncedCnpjLookup();
  }
);

onMounted(() => {
  if (!agents.value.length) store.dispatch('agents/get');
  if (!queues.value?.length) store.dispatch('queues/get');
});
</script>

<template>
  <div v-if="isLoading && !company?.id" class="text-sm text-n-slate-11">
    {{ t('COMPANIES.DETAIL.LOADING') }}
  </div>

  <div v-else-if="company?.id" class="flex flex-col items-start gap-8 pb-6">
    <div class="flex flex-col items-start gap-3">
      <Avatar
        :name="displayName"
        :src="avatarSource"
        :size="72"
        :allow-upload="!isAvatarBusy"
        hide-offline-status
        @upload="handleAvatarUpload"
        @delete="handleAvatarDelete"
      />

      <div class="flex flex-col gap-1">
        <div class="flex items-center gap-2">
          <h3 class="text-base font-medium text-n-slate-12">
            {{ displayName }}
          </h3>
          <span
            v-if="company?.codigo"
            v-tooltip="t('COMPANIES.DETAIL.PROFILE.FIELDS.CODIGO')"
            class="px-1.5 py-0.5 rounded text-xs font-mono leading-none text-n-slate-11 bg-n-slate-3 select-all"
          >
            {{ company.codigo }}
          </span>
        </div>
        <span class="text-sm leading-6 text-n-slate-11">{{ summary }}</span>
        <p
          v-if="isUploadingAvatar || uiFlags.deletingAvatar"
          class="text-sm text-n-slate-11"
        >
          {{ t('COMPANIES.DETAIL.AVATAR.UPDATING') }}
        </p>
      </div>
    </div>

    <div class="flex flex-col items-start w-full gap-6">
      <span class="py-1 text-sm font-medium text-n-slate-12">
        {{ t('COMPANIES.DETAIL.PROFILE.TITLE') }}
      </span>

      <div class="grid w-full gap-4 sm:grid-cols-2">
        <Input
          v-model="form.name"
          :placeholder="t('COMPANIES.DETAIL.PROFILE.FIELDS.NAME')"
          :disabled="isUpdating"
          custom-input-class="h-8 !pt-1 !pb-1"
        />
        <Input
          v-model="form.domain"
          :placeholder="t('COMPANIES.DETAIL.PROFILE.FIELDS.DOMAIN')"
          :disabled="isUpdating"
          custom-input-class="h-8 !pt-1 !pb-1"
        />
      </div>

      <div class="flex flex-col items-start w-full gap-3">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('COMPANIES.DETAIL.PROFILE.SECTIONS.FISCAL') }}
        </span>
        <div class="grid w-full gap-4 sm:grid-cols-2">
          <div class="flex items-end gap-1">
            <Input
              v-model="form.cnpj"
              :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.CNPJ')"
              :disabled="isUpdating"
              custom-input-class="h-8 !pt-1 !pb-1"
              class="flex-1"
            />
            <Button
              :label="t('COMPANIES.DETAIL.PROFILE.CNPJ_LOOKUP.BUTTON')"
              size="sm"
              variant="faded"
              color="slate"
              :is-loading="isLookingUpCnpj"
              :disabled="
                isUpdating || form.cnpj.replace(/\D/g, '').length !== 14
              "
              @click="handleCnpjLookup"
            />
          </div>
          <Input
            v-model="form.legalName"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.LEGAL_NAME')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
          <Input
            v-model="form.ie"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.IE')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
          <Input
            v-model="form.im"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.IM')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
        </div>
        <p v-if="cnpjLookupState === 'success'" class="text-xs text-n-teal-11">
          {{ t('COMPANIES.DETAIL.PROFILE.CNPJ_LOOKUP.SUCCESS') }}
        </p>
        <p
          v-else-if="cnpjLookupState === 'error'"
          class="text-xs text-n-ruby-11"
        >
          {{ cnpjLookupErrorMessage }}
        </p>
      </div>

      <div class="flex flex-col items-start w-full gap-3">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('COMPANIES.DETAIL.PROFILE.SECTIONS.CLASSIFICATION') }}
        </span>
        <div class="grid w-full gap-4 sm:grid-cols-2">
          <div class="flex flex-col gap-1">
            <label class="text-sm text-n-slate-11">
              {{ t('COMPANIES.DETAIL.PROFILE.FIELDS.NICHE') }}
            </label>
            <CompanyNicheField
              v-model="form.companyNicheId"
              :disabled="isUpdating"
            />
          </div>
          <div class="flex flex-col gap-1">
            <label class="text-sm text-n-slate-11">
              {{ t('COMPANIES.DETAIL.PROFILE.FIELDS.SUB_NICHE') }}
            </label>
            <CompanySubNicheField
              v-model="form.companySubNicheId"
              :disabled="isUpdating"
            />
          </div>
          <div class="flex flex-col gap-1">
            <label class="text-sm text-n-slate-11">
              {{ t('COMPANIES.DETAIL.PROFILE.FIELDS.SPECIALIST') }}
            </label>
            <Select
              v-model="form.specialistId"
              :options="specialistOptions"
              :disabled="isUpdating"
            />
          </div>
          <div class="flex flex-col gap-1">
            <label class="text-sm text-n-slate-11">
              {{ t('COMPANIES.DETAIL.PROFILE.FIELDS.DEFAULT_QUEUE') }}
            </label>
            <Select
              v-model="form.defaultQueueId"
              v-tooltip.top="t('COMPANIES.DETAIL.PROFILE.DEFAULT_QUEUE.HELP')"
              :options="defaultQueueOptions"
              :disabled="isUpdating"
            />
          </div>
          <div class="flex flex-col gap-1">
            <label class="text-sm text-n-slate-11">
              {{ t('COMPANIES.DETAIL.PROFILE.FIELDS.CLASSIFICATION_LEVEL') }}
            </label>
            <Select
              v-model="form.classificationLevel"
              :options="classificationLevelOptions"
              :disabled="isUpdating"
            />
          </div>
          <!-- O nome da empresa no DueRules, que o Agente de atendimento usa para
               consultar a base certa. Nao da para deduzir: precisa ser informado. -->
          <Input
            v-model="form.duerulesClient"
            v-tooltip.top="t('COMPANIES.DETAIL.PROFILE.DUERULES_CLIENT.HELP')"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.DUERULES_CLIENT')"
            :placeholder="
              t('COMPANIES.DETAIL.PROFILE.DUERULES_CLIENT.PLACEHOLDER')
            "
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
            data-testid="company-duerules-client"
          />
          <div class="flex flex-col gap-1">
            <label class="text-sm text-n-slate-11">
              {{ t('COMPANIES.DETAIL.PROFILE.FIELDS.STATUS') }}
            </label>
            <Select
              v-model="form.status"
              :options="statusOptions"
              :disabled="isUpdating"
            />
          </div>
        </div>
        <div class="flex items-center gap-2">
          <input
            id="campaign-opt-in"
            v-model="form.campaignOptIn"
            type="checkbox"
            :disabled="isUpdating"
          />
          <label for="campaign-opt-in" class="text-sm text-n-slate-11">
            {{ t('COMPANIES.DETAIL.PROFILE.FIELDS.CAMPAIGN_OPT_IN') }}
          </label>
        </div>
        <div class="flex flex-col w-full gap-1">
          <label class="text-sm text-n-slate-11">
            {{ t('COMPANIES.DETAIL.PROFILE.FIELDS.MODULES') }}
          </label>
          <CompanyModulesField
            v-model="form.systemModuleIds"
            :disabled="isUpdating"
          />
        </div>
      </div>

      <div class="flex flex-col items-start w-full gap-3">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('COMPANIES.DETAIL.PROFILE.SECTIONS.ADDRESS') }}
        </span>
        <div class="grid w-full gap-4 sm:grid-cols-2">
          <Input
            v-model="form.addressZipCode"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.ADDRESS_ZIP_CODE')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
          <Input
            v-model="form.addressStreet"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.ADDRESS_STREET')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
          <Input
            v-model="form.addressNumber"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.ADDRESS_NUMBER')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
          <Input
            v-model="form.addressComplement"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.ADDRESS_COMPLEMENT')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
          <Input
            v-model="form.addressNeighborhood"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.ADDRESS_NEIGHBORHOOD')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
          <Input
            v-model="form.addressCity"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.ADDRESS_CITY')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
          <Input
            v-model="form.addressState"
            :label="t('COMPANIES.DETAIL.PROFILE.FIELDS.ADDRESS_STATE')"
            :disabled="isUpdating"
            custom-input-class="h-8 !pt-1 !pb-1"
          />
        </div>
      </div>

      <TextArea
        v-model="form.description"
        :placeholder="t('COMPANIES.DETAIL.PROFILE.DESCRIPTION_PLACEHOLDER')"
        :disabled="isUpdating"
        :max-length="280"
        class="w-full"
        show-character-count
        auto-height
      />

      <Button
        :label="t('COMPANIES.DETAIL.PROFILE.ACTIONS.SAVE')"
        size="sm"
        :is-loading="isUpdating"
        :disabled="isUpdating || isFormInvalid || !hasChanges"
        @click="handleUpdateCompany"
      />
    </div>
  </div>
</template>
