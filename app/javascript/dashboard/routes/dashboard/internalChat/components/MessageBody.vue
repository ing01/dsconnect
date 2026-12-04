<script setup>
import { computed } from 'vue';
import { gifUrlFromBody, parseMessage } from '../helpers/messageParser';
import { ticketPreview } from '../helpers/ticketPreview';

const props = defineProps({
  body: { type: String, default: '' },
  users: { type: Array, default: () => [] },
});

const emit = defineEmits(['openTicket']);

const parts = computed(() => parseMessage(props.body, props.users));
// Mensagem que e' so' o endereco de um GIF do Giphy vira a imagem.
const gifUrl = computed(() => gifUrlFromBody(props.body));

// O título ainda vem de uma tabela local; o link já leva ao Ticket real.
const ticketFor = id => ticketPreview(id);
</script>

<template>
  <img
    v-if="gifUrl"
    :src="gifUrl"
    alt="GIF"
    loading="lazy"
    class="object-contain max-w-full rounded-md max-h-60"
    data-test="gif-image"
  />
  <span
    v-else
    class="text-sm leading-relaxed break-words whitespace-pre-wrap text-n-slate-12"
  >
    <template v-for="(part, index) in parts" :key="index">
      <!-- Uma menção é um destaque, não um link: ninguém "abre" uma pessoa. -->
      <span
        v-if="part.type === 'mention'"
        class="px-1 py-0.5 rounded font-medium text-n-blue-11 bg-n-blue-3"
      >
        {{ part.value }}
      </span>

      <!-- v-text: dentro de um bloco pre-wrap, as quebras de linha do
           template virariam espacos em volta do endereco. -->
      <!-- eslint-disable vue/no-v-text -->
      <a
        v-else-if="part.type === 'link'"
        :href="part.href"
        target="_blank"
        rel="noopener noreferrer"
        class="break-all underline text-n-blue-11 hover:text-n-blue-12"
        v-text="part.value"
      />
      <!-- eslint-enable vue/no-v-text -->

      <!-- Já a referência a um Ticket leva mesmo ao Ticket. -->
      <button
        v-else-if="part.type === 'ticket'"
        type="button"
        class="inline-flex items-baseline gap-1 px-1 py-0.5 rounded font-medium align-baseline text-n-teal-11 bg-n-teal-3 hover:bg-n-teal-4"
        :title="ticketFor(part.id)?.title"
        @click="emit('openTicket', part.id)"
      >
        {{ part.value }}
        <span
          v-if="ticketFor(part.id)"
          class="text-xs font-normal truncate max-w-[16rem]"
        >
          {{ ticketFor(part.id).title }}
        </span>
      </button>

      <template v-else>{{ part.value }}</template>
    </template>
  </span>
</template>
