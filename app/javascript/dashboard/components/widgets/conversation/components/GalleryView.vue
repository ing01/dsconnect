<script setup>
import { ref, computed, onMounted, useTemplateRef } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';

import { useStoreGetters } from 'dashboard/composables/store';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import { useImageZoom } from 'dashboard/composables/useImageZoom';
import { messageTimestamp } from 'shared/helpers/timeHelper';
import { downloadAttachment } from 'dashboard/helper/attachmentDownload';

import Avatar from 'next/avatar/Avatar.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

const props = defineProps({
  attachment: {
    type: Object,
    required: true,
  },
  allAttachments: {
    type: Array,
    required: true,
  },
  autoPlay: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits(['close']);
const show = defineModel('show', { type: Boolean, default: false });

const { t } = useI18n();
const getters = useStoreGetters();

const ALLOWED_FILE_TYPES = {
  IMAGE: 'image',
  VIDEO: 'video',
  IG_REEL: 'ig_reel',
  AUDIO: 'audio',
};

const isDownloading = ref(false);
const activeAttachment = ref({});
const activeFileType = ref('');
const activeImageIndex = ref(
  props.allAttachments.findIndex(
    attachment => attachment.message_id === props.attachment.message_id
  ) || 0
);

const imageRef = useTemplateRef('imageRef');

const {
  imageWrapperStyle,
  imageStyle,
  onRotate,
  activeImageRotation,
  onZoom,
  onDoubleClickZoomImage,
  onWheelImageZoom,
  onMouseMove,
  onMouseLeave,
  onPanStart,
  resetZoomAndRotation,
} = useImageZoom(imageRef);

const currentUser = computed(() => getters.getCurrentUser.value);
const hasMoreThanOneAttachment = computed(
  () => props.allAttachments.length > 1
);

const readableTime = computed(() => {
  const { created_at: createdAt } = activeAttachment.value;
  if (!createdAt) return '';
  return messageTimestamp(createdAt, 'dd/MM/yyyy HH:mm') || '';
});

const isImage = computed(
  () => activeFileType.value === ALLOWED_FILE_TYPES.IMAGE
);
const isVideo = computed(() =>
  [ALLOWED_FILE_TYPES.VIDEO, ALLOWED_FILE_TYPES.IG_REEL].includes(
    activeFileType.value
  )
);
const isAudio = computed(
  () => activeFileType.value === ALLOWED_FILE_TYPES.AUDIO
);

const senderDetails = computed(() => {
  const {
    name,
    available_name: availableName,
    avatar_url,
    thumbnail,
    id,
  } = activeAttachment.value?.sender || props.attachment?.sender || {};

  return {
    name: currentUser.value?.id === id ? 'You' : name || availableName || '',
    avatar: thumbnail || avatar_url || '',
  };
});

const fileNameFromDataUrl = computed(() => {
  const { data_url: dataUrl } = activeAttachment.value;
  if (!dataUrl) return '';

  const fileName = dataUrl.split('/').pop();
  return fileName ? decodeURIComponent(fileName) : '';
});

const onClose = () => emit('close');

const TOOL_BUTTON_CLASS =
  'flex items-center justify-center rounded-full size-9 text-white hover:bg-white/20 transition-colors disabled:opacity-50';

// Clicar no fundo (e so nele) fecha. Quem comeca o clique na foto e solta fora - o arrasto da foto
// ampliada - nao pode fechar: por isso o fundo so conta se o botao desceu nele tambem.
let pressedOnBackdrop = false;
const onStageMouseDown = event => {
  pressedOnBackdrop = event.target === event.currentTarget;
};
const onStageClick = event => {
  const clickedBackdrop = event.target === event.currentTarget;
  if (clickedBackdrop && pressedOnBackdrop) onClose();
  pressedOnBackdrop = false;
};

const setImageAndVideoSrc = attachment => {
  const { file_type: type } = attachment;
  if (!Object.values(ALLOWED_FILE_TYPES).includes(type)) return;

  activeAttachment.value = attachment;
  activeFileType.value = type;
};

const onClickChangeAttachment = (attachment, index) => {
  if (!attachment) return;

  activeImageIndex.value = index;
  setImageAndVideoSrc(attachment);
  resetZoomAndRotation();
};

const onClickDownload = async () => {
  const { file_type: type, data_url: url, extension } = activeAttachment.value;
  if (!Object.values(ALLOWED_FILE_TYPES).includes(type)) return;

  try {
    isDownloading.value = true;
    await downloadAttachment({ url, type, extension });
  } catch (error) {
    useAlert(t('GALLERY_VIEW.ERROR_DOWNLOADING'));
  } finally {
    isDownloading.value = false;
  }
};

const goTo = index =>
  onClickChangeAttachment(props.allAttachments[index], index);

const imageTools = computed(() => [
  {
    icon: 'i-lucide-zoom-in',
    label: t('GALLERY_VIEW.ZOOM_IN'),
    action: () => onZoom(0.1),
  },
  {
    icon: 'i-lucide-zoom-out',
    label: t('GALLERY_VIEW.ZOOM_OUT'),
    action: () => onZoom(-0.1),
  },
  {
    icon: 'i-lucide-rotate-ccw',
    label: t('GALLERY_VIEW.ROTATE_LEFT'),
    action: () => onRotate('counter-clockwise'),
  },
  {
    icon: 'i-lucide-rotate-cw',
    label: t('GALLERY_VIEW.ROTATE_RIGHT'),
    action: () => onRotate('clockwise'),
  },
]);

const keyboardEvents = {
  Escape: { action: onClose },
  ArrowLeft: {
    action: () => {
      onClickChangeAttachment(
        props.allAttachments[activeImageIndex.value - 1],
        activeImageIndex.value - 1
      );
    },
  },
  ArrowRight: {
    action: () => {
      onClickChangeAttachment(
        props.allAttachments[activeImageIndex.value + 1],
        activeImageIndex.value + 1
      );
    },
  },
};

useKeyboardEvents(keyboardEvents);

onMounted(() => {
  setImageAndVideoSrc(props.attachment);
});
</script>

<template>
  <TeleportWithDirection to="body">
    <!-- Visualizador de fotos e videos: tela inteira, fundo escuro. Clicar em qualquer lugar vazio
         (fora da foto e dos botoes) fecha; a barra de cima fica sempre a vista, sobre a foto. -->
    <div
      v-if="show"
      class="fixed inset-0 z-[10000] flex items-center justify-center bg-black/85 backdrop-blur-sm select-none"
      role="dialog"
      aria-modal="true"
      @mousedown="onStageMouseDown"
      @click="onStageClick"
    >
      <header
        class="absolute inset-x-0 top-0 z-20 flex items-start justify-between gap-3 px-4 pt-3 pb-10 pointer-events-none bg-gradient-to-b from-black/70 to-transparent"
      >
        <div
          v-if="senderDetails.name"
          class="flex items-center min-w-0 gap-2 px-2 py-1.5 rounded-full pointer-events-auto bg-black/40 backdrop-blur"
        >
          <Avatar
            v-if="senderDetails.avatar"
            :name="senderDetails.name"
            :src="senderDetails.avatar"
            :size="32"
            rounded-full
            class="flex-shrink-0"
          />
          <div class="flex flex-col min-w-0 pe-2 leading-tight">
            <span class="text-sm font-medium text-white truncate">
              {{ senderDetails.name }}
            </span>
            <span class="text-xs text-white/70 truncate">
              {{ readableTime }}
            </span>
          </div>
        </div>
        <div v-else />

        <div
          class="flex items-center gap-1 p-1 rounded-full pointer-events-auto bg-black/40 backdrop-blur shrink-0"
        >
          <template v-if="isImage">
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
          </template>
          <button
            type="button"
            :class="TOOL_BUTTON_CLASS"
            :title="t('GALLERY_VIEW.DOWNLOAD')"
            :aria-label="t('GALLERY_VIEW.DOWNLOAD')"
            :disabled="isDownloading"
            @click.stop="onClickDownload"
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
            class="flex items-center justify-center rounded-full size-9 bg-white/15 text-white hover:bg-white/30 transition-colors"
            :title="t('GALLERY_VIEW.CLOSE')"
            :aria-label="t('GALLERY_VIEW.CLOSE')"
            @click.stop="onClose"
          >
            <span class="i-lucide-x size-5" />
          </button>
        </div>
      </header>

      <button
        v-if="hasMoreThanOneAttachment"
        type="button"
        class="absolute z-20 flex items-center justify-center -translate-y-1/2 rounded-full ltr:left-4 rtl:right-4 top-1/2 size-11 bg-black/40 text-white backdrop-blur hover:bg-black/60 disabled:opacity-30 disabled:pointer-events-none transition-colors"
        :title="t('GALLERY_VIEW.PREVIOUS')"
        :aria-label="t('GALLERY_VIEW.PREVIOUS')"
        :disabled="activeImageIndex === 0"
        @click.stop="goTo(activeImageIndex - 1)"
      >
        <span
          class="size-6 ltr:i-lucide-chevron-left rtl:i-lucide-chevron-right"
        />
      </button>

      <!-- A area da foto deixa o clique passar: so a foto, o video e o audio o seguram. -->
      <div
        class="flex items-center justify-center w-full h-full px-20 pt-20 pb-16 overflow-hidden pointer-events-none"
      >
        <div
          v-if="isImage"
          :style="imageWrapperStyle"
          class="flex items-center justify-center origin-center"
          :class="{
            // Girada 90/270 graus, a caixa troca de largura e altura para a foto continuar inteira.
            'w-[calc(100dvh-9rem)] h-[calc(100dvw-10rem)]':
              activeImageRotation % 180 !== 0,
            'size-full': activeImageRotation % 180 === 0,
          }"
        >
          <img
            ref="imageRef"
            :key="activeAttachment.message_id"
            :src="activeAttachment.data_url"
            :style="imageStyle"
            class="object-contain max-w-full max-h-full duration-100 ease-in-out transform rounded-lg shadow-2xl pointer-events-auto select-none"
            draggable="false"
            @click.stop
            @dblclick.stop="onDoubleClickZoomImage"
            @wheel.prevent.stop="onWheelImageZoom"
            @dragstart.prevent
            @pointerdown="onPanStart"
            @mousemove="onMouseMove"
            @mouseleave="onMouseLeave"
          />
        </div>

        <video
          v-if="isVideo"
          :key="activeAttachment.message_id"
          :src="activeAttachment.data_url"
          controls
          playsInline
          :autoplay="autoPlay"
          class="object-contain max-w-full max-h-full rounded-lg shadow-2xl pointer-events-auto"
          @click.stop
        />

        <audio
          v-if="isAudio"
          :key="activeAttachment.message_id"
          controls
          :autoplay="autoPlay"
          class="w-full max-w-md pointer-events-auto"
          @click.stop
        >
          <source :src="`${activeAttachment.data_url}?t=${Date.now()}`" />
        </audio>
      </div>

      <button
        v-if="hasMoreThanOneAttachment"
        type="button"
        class="absolute z-20 flex items-center justify-center -translate-y-1/2 rounded-full ltr:right-4 rtl:left-4 top-1/2 size-11 bg-black/40 text-white backdrop-blur hover:bg-black/60 disabled:opacity-30 disabled:pointer-events-none transition-colors"
        :title="t('GALLERY_VIEW.NEXT')"
        :aria-label="t('GALLERY_VIEW.NEXT')"
        :disabled="activeImageIndex === allAttachments.length - 1"
        @click.stop="goTo(activeImageIndex + 1)"
      >
        <span
          class="size-6 ltr:i-lucide-chevron-right rtl:i-lucide-chevron-left"
        />
      </button>

      <footer
        class="absolute inset-x-0 bottom-0 z-20 flex items-center justify-center px-4 pb-4 pointer-events-none"
      >
        <div
          class="flex items-center max-w-full gap-2 px-3 py-1.5 text-sm text-white rounded-full pointer-events-auto bg-black/50 backdrop-blur"
        >
          <span v-if="fileNameFromDataUrl" class="truncate max-w-[40vw]">
            {{ fileNameFromDataUrl }}
          </span>
          <span
            v-if="fileNameFromDataUrl && hasMoreThanOneAttachment"
            class="text-white/40"
          >
            ·
          </span>
          <span v-if="hasMoreThanOneAttachment" class="font-medium shrink-0">
            {{ `${activeImageIndex + 1} / ${allAttachments.length}` }}
          </span>
        </div>
      </footer>
    </div>
  </TeleportWithDirection>
</template>
