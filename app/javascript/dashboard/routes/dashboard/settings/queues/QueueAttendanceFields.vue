<script setup>
import { useI18n } from 'vue-i18n';

// Minutos por prioridade; campo vazio usa o padrao.
const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['update:modelValue']);

const DEFAULTS = { urgent: 15, high: 30, medium: 60, low: 120 };

const { t } = useI18n();

const update = (priority, value) => {
  const next = { ...props.modelValue };
  if (value === '') delete next[priority];
  else next[priority] = Number(value);
  emit('update:modelValue', next);
};
</script>

<template>
  <fieldset class="w-full p-0 m-0 border-0">
    <legend class="text-sm font-medium text-n-slate-12">
      {{ t('QUEUES_SETTINGS.FORM.ATTENDANCE.LABEL') }}
    </legend>
    <p class="mb-2 text-xs text-n-slate-11">
      {{ t('QUEUES_SETTINGS.FORM.ATTENDANCE.HELP') }}
    </p>
    <div class="grid grid-cols-4 gap-2">
      <label v-for="(minutes, priority) in DEFAULTS" :key="priority">
        {{ t(`QUEUES_SETTINGS.FORM.PRIORITY_BOOST.${priority.toUpperCase()}`) }}
        <input
          type="number"
          min="1"
          :value="modelValue[priority] ?? ''"
          :placeholder="String(minutes)"
          @input="update(priority, $event.target.value)"
        />
      </label>
    </div>
  </fieldset>
</template>
