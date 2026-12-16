<script setup>
import { ref, reactive, computed, onMounted } from 'vue';
import { useStore } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import { useVuelidate } from '@vuelidate/core';
import { required, minLength } from '@vuelidate/validators';
import { useAlert } from 'dashboard/composables';
import {
  MANAGE_ALL_CONVERSATION_PERMISSIONS,
  CONVERSATION_UNASSIGNED_PERMISSIONS,
  CONVERSATION_PARTICIPATING_PERMISSIONS,
} from 'dashboard/constants/permissions.js';
import {
  AGENT_PRESET_PERMISSIONS,
  PERMISSION_GROUPS,
  SENSITIVE_PERMISSIONS,
  conversationAccess,
  conversationWarnings,
  groupSections,
  selectableInGroup,
} from '../permissionCatalog';
import { NOTIFICATION_VIEW_PERMISSION } from 'dashboard/routes/dashboard/inbox/permissions';

import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  mode: {
    type: String,
    default: 'add',
    validator: value => ['add', 'edit'].includes(value),
  },
  selectedRole: {
    type: Object,
    default: () => ({}),
  },
});

const emit = defineEmits(['close']);

const store = useStore();
const { t } = useI18n();

const name = ref('');
const description = ref('');
const selectedPermissions = ref([]);

const nameInput = ref(null);

const addCustomRole = reactive({
  showLoading: false,
  message: '',
});

const rules = computed(() => ({
  name: { required, minLength: minLength(2) },
  description: { required },
  selectedPermissions: { required, minLength: minLength(1) },
}));

const v$ = useVuelidate(rules, { name, description, selectedPermissions });

// A aba de Notificacoes vem marcada em toda funcao nova (e' o que a equipe espera ver).
const DEFAULT_PERMISSIONS = [NOTIFICATION_VIEW_PERMISSION];

const resetForm = () => {
  name.value = '';
  description.value = '';
  selectedPermissions.value = [...DEFAULT_PERMISSIONS];
  v$.value.$reset();
};

const populateForm = () => {
  name.value = props.selectedRole.name || '';
  description.value = props.selectedRole.description || '';
  selectedPermissions.value = [...(props.selectedRole.permissions || [])];
};

const addPermissions = permissions => {
  selectedPermissions.value = [
    ...new Set([...selectedPermissions.value, ...permissions]),
  ];
};

// So' no clique: abrir um perfil para editar nao pode acrescentar nada ao que esta gravado.
const onToggle = (permission, event) => {
  if (
    permission === MANAGE_ALL_CONVERSATION_PERMISSIONS &&
    event.target.checked
  ) {
    addPermissions([
      CONVERSATION_UNASSIGNED_PERMISSIONS,
      CONVERSATION_PARTICIPATING_PERMISSIONS,
    ]);
  }
};

const isGroupSelected = group =>
  selectableInGroup(group).every(p => selectedPermissions.value.includes(p));

const toggleGroup = group => {
  if (!isGroupSelected(group)) {
    addPermissions(selectableInGroup(group));
    return;
  }
  selectedPermissions.value = selectedPermissions.value.filter(
    p => !group.permissions.includes(p)
  );
};

const selectedCount = group =>
  group.permissions.filter(p => selectedPermissions.value.includes(p)).length;

const access = computed(() => conversationAccess(selectedPermissions.value));
const warnings = computed(() =>
  conversationWarnings(selectedPermissions.value)
);

onMounted(() => {
  // Na criacao, `selectedRole` so' vem preenchido ao duplicar um perfil.
  if (props.mode === 'edit' || props.selectedRole?.permissions) {
    populateForm();
  } else {
    resetForm();
  }
  // Focus the name input when mounted
  nameInput.value?.focus();
});

const getTranslationKey = base => {
  return props.mode === 'edit'
    ? `CUSTOM_ROLE.EDIT.${base}`
    : `CUSTOM_ROLE.ADD.${base}`;
};

const modalTitle = computed(() => t(getTranslationKey('TITLE')));
const modalDescription = computed(() => t(getTranslationKey('DESC')));
const submitButtonText = computed(() => t(getTranslationKey('SUBMIT')));

const handleCustomRole = async () => {
  v$.value.$touch();
  if (v$.value.$invalid) return;

  addCustomRole.showLoading = true;
  try {
    const roleData = {
      name: name.value,
      description: description.value,
      permissions: selectedPermissions.value,
    };

    if (props.mode === 'edit') {
      await store.dispatch('customRole/updateCustomRole', {
        id: props.selectedRole.id,
        ...roleData,
      });
      useAlert(t('CUSTOM_ROLE.EDIT.API.SUCCESS_MESSAGE'));
    } else {
      await store.dispatch('customRole/createCustomRole', roleData);
      useAlert(t('CUSTOM_ROLE.ADD.API.SUCCESS_MESSAGE'));
    }

    resetForm();
    emit('close');
  } catch (error) {
    const errorMessage =
      error?.message || t(`CUSTOM_ROLE.FORM.API.ERROR_MESSAGE`);
    useAlert(errorMessage);
  } finally {
    addCustomRole.showLoading = false;
  }
};

const isSubmitDisabled = computed(
  () => v$.value.$invalid || addCustomRole.showLoading
);
</script>

<template>
  <!-- Sem overflow aqui: quem rola e' a janela, e o rodape fica preso nela. -->
  <div class="flex flex-col h-auto">
    <woot-modal-header
      :header-title="modalTitle"
      :header-content="modalDescription"
    />
    <form class="flex flex-col w-full" @submit.prevent="handleCustomRole">
      <div class="w-full">
        <label :class="{ error: v$.name.$error }">
          {{ $t('CUSTOM_ROLE.FORM.NAME.LABEL') }}
          <input
            ref="nameInput"
            v-model.trim="name"
            type="text"
            :placeholder="$t('CUSTOM_ROLE.FORM.NAME.PLACEHOLDER')"
            @blur="v$.name.$touch"
          />
        </label>
      </div>

      <div class="w-full">
        <label :class="{ error: v$.description.$error }">
          {{ $t('CUSTOM_ROLE.FORM.DESCRIPTION.LABEL') }}

          <textarea
            v-model="description"
            :rows="3"
            :placeholder="$t('CUSTOM_ROLE.FORM.DESCRIPTION.PLACEHOLDER')"
            @blur="v$.description.$touch"
          />
        </label>
      </div>

      <div class="w-full">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <label :class="{ 'text-n-ruby-9': v$.selectedPermissions.$error }">
            {{ $t('CUSTOM_ROLE.FORM.PERMISSIONS.LABEL') }}
          </label>
          <Button
            v-if="mode === 'add'"
            faded
            slate
            xs
            type="button"
            data-test="agent-preset"
            :label="$t('CUSTOM_ROLE.FORM.PRESET_AGENT')"
            @click="addPermissions(AGENT_PRESET_PERMISSIONS)"
          />
        </div>
        <p v-if="mode === 'add'" class="mt-1 mb-0 text-xs text-n-slate-11">
          {{ $t('CUSTOM_ROLE.FORM.PRESET_NOTE') }}
        </p>

        <div class="flex flex-col gap-3 my-3">
          <fieldset
            v-for="group in PERMISSION_GROUPS"
            :key="group.key"
            class="p-3 rounded-xl border border-n-weak"
          >
            <div class="flex items-center justify-between gap-2 mb-2">
              <span class="text-sm font-medium text-n-slate-12">
                {{ $t(`CUSTOM_ROLE.GROUPS.${group.key.toUpperCase()}`) }}
                <span class="font-normal text-n-slate-10">
                  {{ selectedCount(group) }}/{{ group.permissions.length }}
                </span>
              </span>
              <Button
                link
                xs
                type="button"
                :data-test="`toggle-${group.key}`"
                :label="
                  isGroupSelected(group)
                    ? $t('CUSTOM_ROLE.FORM.CLEAR_GROUP')
                    : $t('CUSTOM_ROLE.FORM.SELECT_GROUP')
                "
                @click="toggleGroup(group)"
              />
            </div>

            <div
              v-for="section in groupSections(group)"
              :key="section.key"
              :data-test="`section-${section.key}`"
              :class="{
                'pb-3 mb-3 border-b border-n-weak':
                  section.key === 'conversations',
              }"
            >
              <p
                v-if="section.key === 'conversations'"
                class="mb-2 text-xs font-medium text-n-slate-11"
              >
                {{ $t('CUSTOM_ROLE.FORM.CONVERSATIONS_TITLE') }}
              </p>
              <div
                v-if="section.key === 'conversations'"
                class="p-2 mb-3 rounded-lg bg-n-alpha-2 text-xs"
                data-test="conversation-summary"
              >
                <p class="m-0 text-n-slate-12">
                  {{
                    $t(`CUSTOM_ROLE.SUMMARY.SEES_${access.scope.toUpperCase()}`)
                  }}
                  <template v-if="access.scope !== 'none'">
                    {{
                      access.canReply
                        ? $t('CUSTOM_ROLE.SUMMARY.REPLY_YES')
                        : $t('CUSTOM_ROLE.SUMMARY.REPLY_NO')
                    }}
                  </template>
                </p>
                <p
                  v-for="warning in warnings"
                  :key="warning"
                  class="mt-1 mb-0 text-n-amber-11"
                >
                  {{ $t(`CUSTOM_ROLE.WARNINGS.${warning.toUpperCase()}`) }}
                </p>
              </div>

              <div
                class="grid gap-3"
                :class="{ 'sm:grid-cols-2': section.key !== 'conversations' }"
              >
                <label
                  v-for="permission in section.permissions"
                  :key="permission"
                  :for="permission"
                  class="flex items-start gap-2 cursor-pointer"
                >
                  <input
                    :id="permission"
                    v-model="selectedPermissions"
                    type="checkbox"
                    :value="permission"
                    name="permissions"
                    class="mt-1 flex-shrink-0"
                    @change="onToggle(permission, $event)"
                  />
                  <span class="flex flex-col">
                    <span class="text-sm text-n-slate-12">
                      {{
                        $t(
                          `CUSTOM_ROLE.PERMISSIONS.${permission.toUpperCase()}`
                        )
                      }}
                      <span
                        v-if="SENSITIVE_PERMISSIONS.includes(permission)"
                        class="ltr:ml-1 rtl:mr-1 px-1.5 rounded text-xs bg-n-amber-3 text-n-amber-11"
                      >
                        {{ $t('CUSTOM_ROLE.FORM.SENSITIVE') }}
                      </span>
                    </span>
                    <span class="text-xs font-normal text-n-slate-11">
                      {{
                        $t(
                          `CUSTOM_ROLE.PERMISSION_HELP.${permission.toUpperCase()}`
                        )
                      }}
                    </span>
                  </span>
                </label>
              </div>
            </div>
          </fieldset>
        </div>
      </div>

      <div
        class="sticky bottom-0 z-10 flex flex-row justify-end gap-2 px-8 py-4 -mx-8 -mb-8 border-t border-n-weak bg-n-alpha-3 backdrop-blur-[100px]"
      >
        <Button
          faded
          slate
          type="reset"
          :label="$t('CUSTOM_ROLE.FORM.CANCEL_BUTTON_TEXT')"
          @click.prevent="emit('close')"
        />
        <Button
          type="submit"
          :label="submitButtonText"
          :disabled="isSubmitDisabled"
          :is-loading="addCustomRole.showLoading"
        />
      </div>
    </form>
  </div>
</template>
