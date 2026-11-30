<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// Quem foi marcado num comentario ou numa mensagem ja enviada.
const props = defineProps({
  userIds: { type: Array, default: () => [] },
});

const { t } = useI18n();
const store = useStore();

// Quem saiu da conta deixa de aparecer.
const names = computed(() => {
  const agents = store?.getters?.['agents/getVerifiedAgents'] || [];
  return (props.userIds || [])
    .map(id => agents.find(agent => agent.id === id)?.name)
    .filter(Boolean)
    .join(', ');
});
</script>

<template>
  <p
    v-if="names"
    class="flex items-start gap-1.5 m-0 text-xs break-words text-n-slate-11"
    data-testid="mentioned-people"
  >
    <Icon icon="i-lucide-at-sign" class="flex-shrink-0 mt-0.5 size-3" />
    {{ t('TICKET.MENTIONS.MENTIONED', { names }) }}
  </p>
</template>
