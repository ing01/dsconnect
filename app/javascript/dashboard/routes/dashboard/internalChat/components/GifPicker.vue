<script setup>
// Banco de GIFs do Chat Interno: busca (ou os do momento, sem texto) e um
// clique envia. A busca passa pelo servidor; aqui so' se mostra a grade.
import { onBeforeUnmount, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import ChatGifsAPI from 'dashboard/api/chatGifs';
import Icon from 'dashboard/components-next/icon/Icon.vue';

const emit = defineEmits(['select']);
const { t } = useI18n();

const SEARCH_DEBOUNCE_MS = 400;

const query = ref('');
const gifs = ref([]);
const nextOffset = ref(null);
const isLoading = ref(false);
const configured = ref(true);
const hasError = ref(false);
let timer = null;
let requestId = 0;

const load = async ({ append = false } = {}) => {
  requestId += 1;
  const current = requestId;
  isLoading.value = true;
  hasError.value = false;
  try {
    const { data } = await ChatGifsAPI.search({
      query: query.value,
      offset: append ? nextOffset.value : 0,
    });
    // Uma busca mais nova ja saiu: esta resposta e' velha.
    if (current !== requestId) return;
    configured.value = data.configured;
    gifs.value = append ? [...gifs.value, ...data.payload] : data.payload;
    nextOffset.value = data.next_offset;
  } catch (error) {
    if (current !== requestId) return;
    hasError.value = true;
  } finally {
    if (current === requestId) isLoading.value = false;
  }
};

const onInput = () => {
  window.clearTimeout(timer);
  timer = window.setTimeout(() => load(), SEARCH_DEBOUNCE_MS);
};

const onScroll = event => {
  const { scrollTop, clientHeight, scrollHeight } = event.target;
  if (
    nextOffset.value !== null &&
    !isLoading.value &&
    scrollTop + clientHeight >= scrollHeight - 80
  ) {
    load({ append: true });
  }
};

onMounted(() => load());
onBeforeUnmount(() => window.clearTimeout(timer));
</script>

<template>
  <div
    class="absolute z-20 flex flex-col w-[22rem] h-96 gap-2 p-2 border rounded-md shadow-md border-n-weak bg-n-solid-1 bottom-full mb-1.5 ltr:right-0 rtl:left-0"
  >
    <input
      v-model="query"
      type="search"
      class="!mb-0 text-sm"
      :placeholder="t('INTERNAL_CHAT.GIF.SEARCH')"
      @input="onInput"
    />

    <p
      v-if="!configured"
      class="p-3 text-sm text-center text-n-slate-11"
      data-test="gif-not-configured"
    >
      {{ t('INTERNAL_CHAT.GIF.NOT_CONFIGURED') }}
    </p>
    <p v-else-if="hasError" class="p-3 text-sm text-center text-n-slate-11">
      {{ t('INTERNAL_CHAT.GIF.ERROR') }}
    </p>
    <p
      v-else-if="!isLoading && !gifs.length"
      class="p-3 text-sm text-center text-n-slate-11"
    >
      {{ t('INTERNAL_CHAT.GIF.EMPTY') }}
    </p>

    <div
      v-else
      class="min-h-0 overflow-y-auto pr-1 columns-3 gap-1.5 grow"
      @scroll="onScroll"
    >
      <button
        v-for="gif in gifs"
        :key="gif.id"
        type="button"
        class="block w-full mb-1.5 overflow-hidden rounded break-inside-avoid bg-n-solid-2 hover:ring-2 hover:ring-n-brand"
        :title="gif.title"
        data-test="gif-item"
        @click="emit('select', gif)"
      >
        <img
          :src="gif.preview_url"
          :alt="gif.title"
          loading="lazy"
          class="block w-full h-auto"
        />
      </button>
    </div>

    <div class="flex items-center justify-between text-xs text-n-slate-10">
      <span v-if="isLoading" class="flex items-center gap-1">
        <Icon icon="i-lucide-loader-circle" class="animate-spin size-3.5" />
        {{ t('INTERNAL_CHAT.GIF.LOADING') }}
      </span>
      <span v-else />
      <span>{{ t('INTERNAL_CHAT.GIF.POWERED_BY') }}</span>
    </div>
  </div>
</template>
