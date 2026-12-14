<script setup>
/**
 * Os campos da ficha do atendimento. Usado na lateral da conversa e no relatório
 * "Atendimentos da IA". Campo vazio não aparece.
 */
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  record: { type: Object, required: true },
  handoff: { type: Object, default: null },
});

const { t } = useI18n();

const fields = computed(() =>
  [
    ['pedido', props.record.pedido],
    ['detalhes', props.record.detalhes],
    ['feito', props.record.feito?.length ? props.record.feito : null],
    ['situacao', props.record.situacao],
    ['resolucao', props.record.resolucao],
    ['pendencias', props.record.pendencias],
    ['resumo', props.record.resumo],
    ['fila', props.handoff?.queue],
    ['repasse', props.handoff?.reason],
  ].filter(([, value]) => value)
);
</script>

<template>
  <div class="flex flex-col gap-2 min-w-0 text-sm">
    <div v-if="record.assunto" class="flex flex-col gap-1">
      <span class="font-medium break-words text-n-slate-12">
        {{ record.assunto }}
      </span>
      <span
        v-if="record.tema"
        class="self-start px-2 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-11"
      >
        {{ record.tema }}
      </span>
    </div>
    <dl class="flex flex-col gap-2 m-0">
      <div v-for="[key, value] in fields" :key="key" class="min-w-0">
        <dt class="text-xs font-medium text-n-slate-11">
          {{ t(`ATTENDANCE_RECORD.FIELDS.${key.toUpperCase()}`) }}
        </dt>
        <dd class="m-0 break-words text-n-slate-12">
          <ul v-if="key === 'feito'" class="m-0 list-disc ltr:pl-4 rtl:pr-4">
            <li v-for="(step, index) in value" :key="index">{{ step }}</li>
          </ul>
          <template v-else>{{ value }}</template>
        </dd>
      </div>
    </dl>
  </div>
</template>
