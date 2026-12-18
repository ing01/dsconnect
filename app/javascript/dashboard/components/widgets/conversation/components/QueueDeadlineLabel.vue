<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useNow } from '@vueuse/core';

const props = defineProps({
  // Segundos (epoch); 0 quando a conversa nao esta esperando atendimento.
  dueAt: { type: Number, default: 0 },
});

const WARNING_MINUTES = 10;

const { t } = useI18n();
const now = useNow({ interval: 30000 });

const minutesLeft = computed(() =>
  Math.ceil((props.dueAt * 1000 - now.value.getTime()) / 60000)
);

const duration = computed(() => {
  const total = Math.abs(minutesLeft.value);
  const days = Math.floor(total / 1440);
  const hours = Math.floor((total % 1440) / 60);
  if (days) return t('CONVERSATION.QUEUE_DEADLINE.DAYS', { days, hours });
  if (hours) {
    return t('CONVERSATION.QUEUE_DEADLINE.HOURS', {
      hours,
      minutes: total % 60,
    });
  }
  return t('CONVERSATION.QUEUE_DEADLINE.MINUTES', { minutes: total });
});

const overdue = computed(() => minutesLeft.value <= 0);
const label = computed(() =>
  overdue.value
    ? t('CONVERSATION.QUEUE_DEADLINE.OVERDUE', { time: duration.value })
    : t('CONVERSATION.QUEUE_DEADLINE.DUE_IN', { time: duration.value })
);

const color = computed(() => {
  if (overdue.value) return 'bg-n-ruby-3 text-n-ruby-11';
  if (minutesLeft.value <= WARNING_MINUTES) {
    return 'bg-n-amber-3 text-n-amber-11';
  }
  return 'bg-n-alpha-2 text-n-slate-11';
});
</script>

<template>
  <span
    v-if="dueAt"
    class="inline-flex items-center px-1.5 text-xs rounded whitespace-nowrap"
    :class="color"
  >
    {{ label }}
  </span>
</template>
