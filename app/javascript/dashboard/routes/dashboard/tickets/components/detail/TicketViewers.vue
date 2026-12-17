<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useTicketViewers } from '../../composables/useTicketViewers';

const props = defineProps({
  ticketId: { type: [Number, String], required: true },
  currentUserId: { type: [Number, String], default: null },
});

const { t } = useI18n();
const { viewers } = useTicketViewers(() => props.ticketId);

// So os OUTROS: o olho serve para saber se ha mais alguem no ticket.
const others = computed(() =>
  viewers.value.filter(viewer => viewer.id !== props.currentUserId)
);
const label = computed(() =>
  t(
    'TICKET.DETAIL.VIEWERS',
    { count: others.value.length },
    others.value.length
  )
);
</script>

<template>
  <div v-if="others.length" class="relative flex group">
    <button
      type="button"
      class="flex items-center gap-1 px-2 py-1 text-xs rounded-md bg-n-alpha-2 text-n-slate-11 hover:text-n-slate-12"
      :aria-label="label"
    >
      <Icon icon="i-lucide-eye" class="size-4" />
      <span class="tabular-nums">{{ others.length }}</span>
    </button>

    <div
      class="absolute z-20 flex-col hidden gap-2 p-3 mt-1 border rounded-lg shadow-lg top-full ltr:right-0 rtl:left-0 w-max max-w-64 bg-n-solid-2 border-n-weak group-hover:flex group-focus-within:flex"
    >
      <p class="m-0 text-xs text-n-slate-10">{{ label }}</p>
      <ul class="flex flex-col gap-2 m-0">
        <li v-for="viewer in others" :key="viewer.id" class="flex gap-2">
          <Avatar :name="viewer.name" :src="viewer.thumbnail" :size="20" />
          <span class="text-sm truncate text-n-slate-12">{{
            viewer.name
          }}</span>
        </li>
      </ul>
    </div>
  </div>
  <template v-else />
</template>
