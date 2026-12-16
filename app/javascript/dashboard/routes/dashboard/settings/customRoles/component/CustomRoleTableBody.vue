<script setup>
import { useI18n } from 'vue-i18n';
import { getI18nKey } from 'dashboard/routes/dashboard/settings/helper/settingsHelper';
import { groupedPermissions } from '../permissionCatalog';

import Button from 'dashboard/components-next/button/Button.vue';
import { BaseTableRow, BaseTableCell } from 'dashboard/components-next/table';

defineProps({
  roles: {
    type: Array,
    required: true,
  },
  loading: {
    type: Object,
    default: () => ({}),
  },
  // { [id do perfil]: quantas pessoas usam }
  peopleCount: {
    type: Object,
    default: () => ({}),
  },
});

const emit = defineEmits(['edit', 'duplicate', 'delete']);

const { t } = useI18n();

const permissionLabel = permission =>
  t(getI18nKey('CUSTOM_ROLE.PERMISSIONS', permission));
</script>

<template>
  <BaseTableRow
    v-for="customRole in roles"
    :key="customRole.id"
    :item="customRole"
  >
    <template #default>
      <BaseTableCell>
        <span class="text-body-main text-n-slate-12 truncate block">
          {{ customRole.name }}
        </span>
      </BaseTableCell>

      <BaseTableCell>
        <span class="text-body-main text-n-slate-11 truncate block">
          {{ customRole.description }}
        </span>
      </BaseTableCell>

      <BaseTableCell>
        <div class="flex flex-col gap-1.5">
          <div
            v-for="group in groupedPermissions(customRole.permissions)"
            :key="group.key"
            class="flex flex-wrap items-center gap-1"
          >
            <span class="text-xs text-n-slate-10">
              {{ $t(`CUSTOM_ROLE.GROUPS.${group.key.toUpperCase()}`) }}:
            </span>
            <span
              v-for="permission in group.permissions"
              :key="permission"
              class="px-1.5 py-0.5 rounded-md text-xs bg-n-alpha-2 text-n-slate-12"
            >
              {{ permissionLabel(permission) }}
            </span>
          </div>
        </div>
      </BaseTableCell>

      <BaseTableCell class="w-24">
        <span class="text-body-main text-n-slate-11 whitespace-nowrap">
          {{
            $t(
              'CUSTOM_ROLE.LIST.PEOPLE',
              { n: peopleCount[customRole.id] || 0 },
              peopleCount[customRole.id] || 0
            )
          }}
        </span>
      </BaseTableCell>

      <BaseTableCell align="end" class="w-32">
        <div class="flex gap-3 justify-end flex-shrink-0">
          <Button
            v-tooltip.top="$t('CUSTOM_ROLE.EDIT.BUTTON_TEXT')"
            icon="i-woot-edit-pen"
            slate
            sm
            @click="emit('edit', customRole)"
          />
          <Button
            v-tooltip.top="$t('CUSTOM_ROLE.DUPLICATE.BUTTON_TEXT')"
            icon="i-lucide-copy"
            slate
            sm
            @click="emit('duplicate', customRole)"
          />
          <Button
            v-tooltip.top="$t('CUSTOM_ROLE.DELETE.BUTTON_TEXT')"
            icon="i-woot-bin"
            slate
            sm
            class="hover:enabled:text-n-ruby-11 hover:enabled:bg-n-ruby-2"
            :is-loading="loading[customRole.id]"
            @click="emit('delete', customRole)"
          />
        </div>
      </BaseTableCell>
    </template>
  </BaseTableRow>
</template>
