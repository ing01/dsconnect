<script setup>
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useImageZoom } from 'dashboard/composables/useImageZoom';
import { downloadAttachment } from 'dashboard/helper/attachmentDownload';

const props = defineProps({
  attachment: { type: Object, default: null },
});

const emit = defineEmits(['close']);

const { t } = useI18n();

const imageRef = ref(null);
const isDownloading = ref(false);

// Os mesmos gestos da imagem do ticket: roda do mouse e duplo clique ampliam,
// arrastar move a imagem ampliada e os botoes giram.
const {
  imageWrapperStyle,
  imageStyle,
  onRotate,
  onZoom,
  onDoubleClickZoomImage,
  onWheelImageZoom,
  onMouseMove,
  onMouseLeave,
  onPanStart,
  resetZoomAndRotation,
} = useImageZoom(imageRef);

// Sempre o arquivo inteiro, nunca a miniatura: ampliar e justamente o motivo
// de abrir aqui.
const source = computed(() => props.attachment?.url);

const readableSize = computed(() => {
  const bytes = props.attachment?.byteSize;
  if (!bytes) return '';

  const mb = bytes / (1024 * 1024);
  return mb >= 1
    ? `${mb.toFixed(1)} MB`
    : `${Math.max(1, Math.round(bytes / 1024))} KB`;
});

const caption = computed(() =>
  [props.attachment?.name, readableSize.value].filter(Boolean).join(' · ')
);

const TOOL_BUTTON_CLASS =
  'flex items-center justify-center rounded-full size-9 text-white hover:bg-white/20 transition-colors disabled:opacity-50';

const imageTools = computed(() => [
  {
    icon: 'i-lucide-zoom-out',
    label: t('INTERNAL_CHAT.IMAGE.ZOOM_OUT'),
    action: () => onZoom(-0.2),
  },
  {
    icon: 'i-lucide-zoom-in',
    label: t('INTERNAL_CHAT.IMAGE.ZOOM_IN'),
    action: () => onZoom(0.2),
  },
  {
    icon: 'i-lucide-rotate-ccw',
    label: t('INTERNAL_CHAT.IMAGE.ROTATE_LEFT'),
    action: () => onRotate('counter-clockwise'),
  },
  {
    icon: 'i-lucide-rotate-cw',
    label: t('INTERNAL_CHAT.IMAGE.ROTATE_RIGHT'),
    action: () => onRotate('clockwise'),
  },
]);

const onDownload = async () => {
  if (!source.value) return;
  const extension = (props.attachment?.name || '').split('.').pop();
  try {
    isDownloading.value = true;
    await downloadAttachment({ url: source.value, type: 'image', extension });
  } finally {
    isDownloading.value = false;
  }
};

// Clicar no fundo (e so nele) fecha. Quem comeca o clique na foto e solta fora - o arrasto da foto
// ampliada - nao fecha: o fundo so conta se o botao desceu nele tambem.
let pressedOnBackdrop = false;
const onStageMouseDown = event => {
  pressedOnBackdrop = event.target === event.currentTarget;
};
const onStageClick = event => {
  if (event.target === event.currentTarget && pressedOnBackdrop) emit('close');
  pressedOnBackdrop = false;
};

// Cada imagem abre sem o zoom e a rotacao da anterior.
watch(
  () => props.attachment,
  () => resetZoomAndRotation()
);

const onKeydown = event => {
  if (event.key === 'Escape' && props.attachment) emit('close');
};

onMounted(() => window.addEventListener('keydown', onKeydown));
onBeforeUnmount(() => window.removeEventListener('keydown', onKeydown));
</script>

<template>
  <!-- Tela inteira, fundo escuro. Clicar em qualquer lugar vazio (fora da foto e dos botoes)
       fecha; o X fica sempre a vista no canto de cima. -->
  <div
    v-if="attachment"
    class="fixed inset-0 z-[9999] flex items-center justify-center bg-black/85 backdrop-blur-sm select-none"
    role="dialog"
    aria-modal="true"
    @mousedown="onStageMouseDown"
    @click="onStageClick"
  >
    <header
      class="absolute inset-x-0 top-0 z-20 flex items-start justify-end px-4 pt-3 pb-10 pointer-events-none bg-gradient-to-b from-black/70 to-transparent"
    >
      <div
        class="flex items-center gap-1 p-1 rounded-full pointer-events-auto bg-black/40 backdrop-blur"
      >
        <button
          v-for="tool in imageTools"
          :key="tool.icon"
          type="button"
          :class="TOOL_BUTTON_CLASS"
          :title="tool.label"
          :aria-label="tool.label"
          @click.stop="tool.action"
        >
          <span class="size-5" :class="tool.icon" />
        </button>
        <span class="w-px h-5 mx-1 bg-white/20" />
        <button
          type="button"
          :class="TOOL_BUTTON_CLASS"
          :title="t('INTERNAL_CHAT.IMAGE.DOWNLOAD')"
          :aria-label="t('INTERNAL_CHAT.IMAGE.DOWNLOAD')"
          :disabled="isDownloading"
          @click.stop="onDownload"
        >
          <span
            class="size-5"
            :class="
              isDownloading
                ? 'i-lucide-loader-circle animate-spin'
                : 'i-lucide-download'
            "
          />
        </button>
        <button
          type="button"
          class="flex items-center justify-center transition-colors rounded-full size-9 bg-white/15 text-white hover:bg-white/30"
          :title="t('INTERNAL_CHAT.IMAGE.CLOSE')"
          :aria-label="t('INTERNAL_CHAT.IMAGE.CLOSE')"
          @click.stop="emit('close')"
        >
          <span class="i-lucide-x size-5" />
        </button>
      </div>
    </header>

    <!-- A area da foto deixa o clique passar: so a foto o segura. -->
    <div
      class="flex items-center justify-center w-full h-full px-12 pt-20 pb-16 overflow-hidden pointer-events-none"
    >
      <div
        :style="imageWrapperStyle"
        class="flex items-center justify-center origin-center"
      >
        <img
          ref="imageRef"
          :src="source"
          :alt="attachment.name"
          :style="imageStyle"
          class="object-contain rounded-lg shadow-2xl pointer-events-auto max-w-[90vw] max-h-[calc(100dvh-9rem)] duration-100 ease-in-out transform select-none"
          draggable="false"
          @click.stop
          @dragstart.prevent
          @dblclick.stop="onDoubleClickZoomImage"
          @wheel.prevent.stop="onWheelImageZoom"
          @pointerdown.stop="onPanStart"
          @mousemove="onMouseMove"
          @mouseleave="onMouseLeave"
        />
      </div>
    </div>

    <footer
      v-if="caption"
      class="absolute inset-x-0 bottom-0 z-20 flex items-center justify-center px-4 pb-4 pointer-events-none"
    >
      <p
        class="max-w-full px-3 py-1.5 text-sm text-white rounded-full pointer-events-auto truncate bg-black/50 backdrop-blur"
      >
        {{ caption }}
      </p>
    </footer>
  </div>
</template>
