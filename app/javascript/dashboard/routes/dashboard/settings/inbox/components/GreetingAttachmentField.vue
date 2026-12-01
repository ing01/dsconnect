<script setup>
// Anexo da Mensagem de Saudacao (video/imagem/audio/PDF). Sobe e remove na
// hora, sem depender do "Atualizar" da tela: o arquivo e' grande e nao deve
// ir junto de todo salvamento das configuracoes da caixa.
import { computed, ref } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import NextButton from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  inboxId: { type: Number, required: true },
  attachment: { type: Object, default: null },
});

const MAX_SIZE = 16 * 1024 * 1024;
const ACCEPT = 'video/*,image/*,audio/*,application/pdf';

const store = useStore();
const { t } = useI18n();
const fileInput = ref(null);
const isBusy = ref(false);

const kind = computed(() => {
  const type = props.attachment?.content_type || '';
  if (type.startsWith('video/')) return 'video';
  if (type.startsWith('image/')) return 'image';
  if (type.startsWith('audio/')) return 'audio';
  return 'file';
});

const sizeLabel = computed(() => {
  const bytes = props.attachment?.byte_size || 0;
  return `(${(bytes / (1024 * 1024)).toFixed(1)} MB)`;
});

const pickFile = () => fileInput.value?.click();

const onFileChange = async event => {
  const [file] = event.target.files || [];
  event.target.value = '';
  if (!file) return;
  if (file.size > MAX_SIZE) {
    useAlert(
      t('INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.TOO_LARGE')
    );
    return;
  }
  isBusy.value = true;
  try {
    await store.dispatch('inboxes/uploadGreetingAttachment', {
      inboxId: props.inboxId,
      file,
    });
    useAlert(
      t(
        'INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.UPLOAD_SUCCESS'
      )
    );
  } catch (error) {
    useAlert(
      error.message ||
        t(
          'INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.UPLOAD_ERROR'
        )
    );
  } finally {
    isBusy.value = false;
  }
};

const remove = async () => {
  isBusy.value = true;
  try {
    await store.dispatch('inboxes/deleteGreetingAttachment', props.inboxId);
    useAlert(
      t(
        'INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.REMOVE_SUCCESS'
      )
    );
  } catch (error) {
    useAlert(
      error.message ||
        t(
          'INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.REMOVE_ERROR'
        )
    );
  } finally {
    isBusy.value = false;
  }
};
</script>

<template>
  <div class="flex flex-col gap-2 mt-4">
    <label class="text-sm font-medium text-n-slate-12">
      {{
        t('INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.LABEL')
      }}
    </label>
    <p class="text-xs text-n-slate-11 m-0">
      {{ t('INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.HELP') }}
    </p>

    <div
      v-if="attachment"
      class="flex flex-col gap-2 p-3 rounded-lg border border-n-weak"
    >
      <video
        v-if="kind === 'video'"
        :src="attachment.url"
        controls
        preload="metadata"
        class="max-h-56 rounded-md bg-n-alpha-black2"
      />
      <img
        v-else-if="kind === 'image'"
        :src="attachment.url"
        class="max-h-56 object-contain rounded-md self-start"
      />
      <audio v-else-if="kind === 'audio'" :src="attachment.url" controls />
      <div class="flex items-center justify-between gap-2">
        <a
          :href="attachment.url"
          target="_blank"
          rel="noopener noreferrer"
          class="text-sm text-n-slate-12 truncate"
        >
          {{ attachment.filename }}
          <span class="text-n-slate-11">{{ sizeLabel }}</span>
        </a>
        <div class="flex gap-2 shrink-0">
          <NextButton
            sm
            faded
            slate
            type="button"
            :label="
              t(
                'INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.REPLACE'
              )
            "
            :disabled="isBusy"
            @click="pickFile"
          />
          <NextButton
            sm
            faded
            ruby
            type="button"
            icon="i-lucide-trash-2"
            :label="
              t(
                'INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.REMOVE'
              )
            "
            :is-loading="isBusy"
            @click="remove"
          />
        </div>
      </div>
    </div>

    <NextButton
      v-else
      sm
      faded
      slate
      type="button"
      class="self-start"
      icon="i-lucide-paperclip"
      :label="
        isBusy
          ? t(
              'INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.UPLOADING'
            )
          : t('INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.ADD')
      "
      :is-loading="isBusy"
      @click="pickFile"
    />

    <input
      ref="fileInput"
      type="file"
      class="hidden"
      :accept="ACCEPT"
      @change="onFileChange"
    />
  </div>
</template>
