<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';

// Numero da UAZAPI desconectado: avisa todo mundo, porque nada chega nem sai.
// Some sozinho quando o numero volta (o cache das caixas e' atualizado ao vivo).
const { t } = useI18n();
const inboxes = useMapGetter('inboxes/getInboxes');

const names = computed(() =>
  (inboxes.value || [])
    .filter(
      inbox => inbox.provider === 'uazapi' && inbox.reauthorization_required
    )
    .map(inbox => inbox.name)
    .join(', ')
);
</script>

<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <div
    v-if="names"
    role="alert"
    class="flex items-center gap-2 px-4 py-2 text-sm border-b bg-n-ruby-3 border-n-ruby-4 text-n-ruby-11"
  >
    <span class="shrink-0 i-lucide-unplug size-4" />
    <span>{{ t('WHATSAPP_DISCONNECTED_BANNER', { names }) }}</span>
  </div>
</template>
