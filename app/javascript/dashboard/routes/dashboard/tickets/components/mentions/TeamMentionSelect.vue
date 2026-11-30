<script setup>
import { computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import TicketFollowersSelect from '../create/TicketFollowersSelect.vue';

// Quem da equipe avisar sobre o que esta sendo escrito. Qualquer pessoa da conta,
// seja ou nao responsavel ou seguidora do ticket.
defineProps({
  modelValue: { type: Array, default: () => [] },
  // No lado do cliente, deixa claro que a marcacao nao vai na mensagem.
  customerSide: { type: Boolean, default: false },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const store = useStore();

// Quem escreve nao se marca.
const people = computed(() => {
  const me = store?.getters?.getCurrentUserID;
  return (store?.getters?.['agents/getVerifiedAgents'] || [])
    .filter(agent => agent.id !== me)
    .sort((a, b) => a.name.localeCompare(b.name));
});

onMounted(() => store?.dispatch?.('agents/get'));
</script>

<template>
  <div class="flex flex-col gap-1 min-w-0" data-testid="mention-select">
    <span class="text-sm font-medium text-n-slate-12">
      {{ t('TICKET.MENTIONS.LABEL') }}
    </span>
    <TicketFollowersSelect
      :model-value="modelValue"
      :members="people"
      i18n-key="TICKET.MENTIONS.SELECT"
      @update:model-value="value => emit('update:modelValue', value)"
    />
    <span class="text-xs text-n-slate-10">
      {{
        customerSide
          ? t('TICKET.MENTIONS.HINT_CUSTOMER')
          : t('TICKET.MENTIONS.HINT')
      }}
    </span>
  </div>
</template>
