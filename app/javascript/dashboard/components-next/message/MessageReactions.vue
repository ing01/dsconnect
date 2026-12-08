<script setup>
import { useI18n } from 'vue-i18n';

defineProps({
  reactions: { type: Array, required: true },
});

const { t } = useI18n();
</script>

<template>
  <div
    v-tooltip.top="t('CONVERSATION.CONTACT_REACTION')"
    data-testid="message-reactions"
    class="relative z-[1] flex items-center gap-1 px-2 py-0.5 mx-2 -mt-2 text-sm border rounded-full w-fit border-n-weak bg-n-solid-2"
  >
    <span v-for="reaction in reactions" :key="reaction.from">
      {{ reaction.emoji }}
    </span>
  </div>
</template>
