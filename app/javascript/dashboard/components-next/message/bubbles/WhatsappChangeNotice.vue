<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMessageContext } from '../provider.js';

// Editada: mostra como estava antes. Apagada (WhatsApp ou Portal): o cliente nao ve mais,
// mas a equipe continua vendo.
const { t } = useI18n();
const { contentAttributes } = useMessageContext();

const history = computed(() => contentAttributes.value?.editHistory || []);
const isDeleted = computed(() => !!contentAttributes.value?.deletedOnWhatsapp);
</script>

<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <div
    v-if="history.length || isDeleted"
    class="flex flex-col gap-1 pt-2 mt-2 text-xs border-t border-n-weak text-n-slate-11"
  >
    <template v-if="history.length">
      <span class="flex items-center gap-1 font-medium">
        <span class="i-lucide-pencil size-3 shrink-0" />
        {{ t('WHATSAPP_MESSAGE.EDITED') }}
      </span>
      <p
        v-for="(version, index) in history"
        :key="index"
        class="m-0 whitespace-pre-line break-words"
      >
        <span class="font-medium">{{ t('WHATSAPP_MESSAGE.BEFORE') }}</span>
        {{ version.content }}
      </p>
    </template>
    <span v-if="isDeleted" class="flex items-center gap-1 text-n-ruby-11">
      <span class="i-lucide-trash-2 size-3 shrink-0" />
      {{
        contentAttributes?.deletedForClient
          ? t('WHATSAPP_MESSAGE.DELETED_FOR_CLIENT')
          : t('WHATSAPP_MESSAGE.DELETED')
      }}
    </span>
  </div>
</template>
