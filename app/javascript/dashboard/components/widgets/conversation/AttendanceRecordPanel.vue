<script setup>
/**
 * "Ficha do atendimento" na lateral da conversa: motivo, o que foi feito, resolução e
 * repasse. A IA preenche sozinha no repasse e na resolução; o botão gera na hora.
 */
import { onBeforeUnmount, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AttendanceRecordsAPI from 'dashboard/api/attendanceRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import AttendanceRecordView from './AttendanceRecordView.vue';

const props = defineProps({
  conversationId: { type: [Number, String], required: true },
});

const { t } = useI18n();

// A geração roda em segundo plano: consulta até a ficha mudar.
const POLL_MS = 3000;
const POLL_LIMIT = 20;

const data = ref(null);
const isLoading = ref(false);
const isGenerating = ref(false);
let timer = null;

const stop = () => {
  clearTimeout(timer);
  isGenerating.value = false;
};

const fetchRecord = async () => {
  const id = props.conversationId;
  const response = await AttendanceRecordsAPI.get(id);
  // A pessoa pode ter trocado de conversa enquanto carregava.
  if (id === props.conversationId) data.value = response.data;
};

const load = async () => {
  stop();
  data.value = null;
  isLoading.value = true;
  try {
    await fetchRecord();
  } catch (error) {
    data.value = null;
  } finally {
    isLoading.value = false;
  }
};

const poll = (previous, attempt = 1) => {
  timer = setTimeout(async () => {
    try {
      await fetchRecord();
    } catch (error) {
      // tenta de novo na próxima volta
    }
    if (data.value?.record && data.value.record.generated_at !== previous) {
      stop();
    } else if (attempt >= POLL_LIMIT) {
      stop();
      useAlert(t('ATTENDANCE_RECORD.ERROR'));
    } else {
      poll(previous, attempt + 1);
    }
  }, POLL_MS);
};

const generate = async () => {
  isGenerating.value = true;
  try {
    await AttendanceRecordsAPI.generate(props.conversationId);
    poll(data.value?.record?.generated_at);
  } catch (error) {
    stop();
    useAlert(t('ATTENDANCE_RECORD.ERROR'));
  }
};

watch(() => props.conversationId, load, { immediate: true });
onBeforeUnmount(stop);
</script>

<template>
  <div class="flex flex-col gap-3 min-w-0">
    <div v-if="isLoading" class="flex justify-center py-4">
      <Spinner />
    </div>
    <template v-else>
      <AttendanceRecordView
        v-if="data?.record"
        :record="data.record"
        :handoff="data.handoff"
      />
      <p v-else class="m-0 text-sm text-n-slate-11">
        {{ t('ATTENDANCE_RECORD.EMPTY') }}
      </p>
      <p v-if="data?.outdated" class="m-0 text-xs text-n-amber-11">
        {{ t('ATTENDANCE_RECORD.OUTDATED') }}
      </p>
      <Button
        faded
        slate
        sm
        type="button"
        icon="i-lucide-sparkles"
        class="self-start"
        :is-loading="isGenerating"
        :disabled="isGenerating"
        :label="
          data?.record
            ? t('ATTENDANCE_RECORD.UPDATE')
            : t('ATTENDANCE_RECORD.GENERATE')
        "
        data-testid="attendance-record-generate"
        @click="generate"
      />
    </template>
  </div>
</template>
