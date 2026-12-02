<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import {
  answerModuleVersion,
  modulePrompt,
} from 'dashboard/store/utils/moduleVersionPrompt';

// Pedida ao enviar um ticket filho de Desenvolvimento para o Finalizado: o modulo e a versao
// em que o trabalho terminou. Texto livre ("modulo: versao"); o pai recebe o mesmo valor.
const { t } = useI18n();
const dialogRef = ref(null);
const value = ref('');

const MAX_LENGTH = 500;

const ticketLabel = computed(() => {
  const ticket = modulePrompt.ticket;
  if (!ticket) return '';
  return [ticket.display_id ? `#${ticket.display_id}` : '', ticket.title]
    .filter(Boolean)
    .join(' - ');
});

watch(
  () => modulePrompt.isOpen,
  isOpen => {
    if (!isOpen) return;
    value.value = modulePrompt.ticket?.module_version || '';
    dialogRef.value?.open();
  }
);

const canConfirm = computed(() => !!value.value.trim());

const confirm = () => {
  if (!canConfirm.value) return;
  answerModuleVersion(value.value.trim());
  dialogRef.value?.close();
};

// Fechar sem confirmar (Cancelar, Esc, clicar fora) e' desistir: o ticket nao muda de Estagio.
const dismiss = () => answerModuleVersion(null);
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="md"
    :title="t('TICKET.MODULE_VERSION.TITLE')"
    :description="ticketLabel"
    :confirm-button-label="t('TICKET.MODULE_VERSION.CONFIRM')"
    :disable-confirm-button="!canConfirm"
    @confirm="confirm"
    @close="dismiss"
  >
    <label class="flex flex-col gap-1 min-w-0">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('TICKET.MODULE_VERSION.LABEL') }}
        <span class="text-n-ruby-11">*</span>
      </span>
      <span class="text-xs text-n-slate-10">
        {{ t('TICKET.MODULE_VERSION.HINT') }}
      </span>
      <textarea
        v-model="value"
        rows="3"
        :maxlength="MAX_LENGTH"
        class="w-full mb-0 text-sm"
        :placeholder="t('TICKET.MODULE_VERSION.PLACEHOLDER')"
        data-testid="module-version-input"
      />
    </label>
  </Dialog>
</template>
