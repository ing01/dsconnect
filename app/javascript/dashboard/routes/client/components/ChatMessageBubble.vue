<script setup>
import { onAttachmentLinkClick } from 'dashboard/helper/attachmentDownload';
/**
 * Uma mensagem do chat, como bolha - reaproveitada pelo chat "de agora"
 * (`ClientChatPage`) e pelo histórico de sessões encerradas
 * (`ClientChatHistoryDetailPage`), para não duplicar o layout duas vezes.
 *
 * A pesquisa de satisfação (`content_type === 'input_csat'`) é a única parte
 * interativa - e só quando `interactive` é true e ainda não foi respondida.
 * No histórico (sempre uma sessão já encerrada) ela entra como `interactive:
 * false`: mostra que a pergunta existiu, sem reabrir a possibilidade de
 * responder uma conversa do passado.
 */
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ClientAreaAPI from 'dashboard/api/clientArea';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';

const props = defineProps({
  message: { type: Object, required: true },
  interactive: { type: Boolean, default: true },
});

// `retry`: reenviar uma mensagem que falhou (so' as do proprio cliente).
defineEmits(['retry']);

const { t } = useI18n();

const rating = ref(0);
const feedback = ref('');
const isSubmitting = ref(false);
const justAnswered = ref(false);

const dataHora = segundos =>
  segundos ? new Date(segundos * 1000).toLocaleString('pt-BR') : '';

const enviarCsat = async () => {
  if (!rating.value || isSubmitting.value) return;

  isSubmitting.value = true;
  try {
    await ClientAreaAPI.submitChatCsat(props.message.id, {
      rating: rating.value,
      feedbackMessage: feedback.value.trim(),
    });
    justAnswered.value = true;
  } catch {
    useAlert(t('CLIENT_AREA.CHAT.CSAT.ERROR'));
  } finally {
    isSubmitting.value = false;
  }
};
</script>

<template>
  <div
    class="flex flex-col max-w-[80%] gap-1 px-3 py-2 rounded-lg"
    :class="[
      message.from_you
        ? 'self-end bg-n-brand text-white'
        : 'self-start bg-n-alpha-2 text-n-slate-12',
      message.pending ? 'opacity-60' : '',
      message.failed ? 'ring-2 ring-n-ruby-9 !bg-n-ruby-9 !text-white' : '',
    ]"
  >
    <span
      v-if="!message.from_you && message.content_type !== 'input_csat'"
      class="text-xs font-medium text-n-slate-11"
    >
      {{ message.author_name || t('CLIENT_AREA.CHAT.TEAM') }}
    </span>

    <!-- A mensagem que esta sendo respondida, citada acima da resposta. -->
    <div
      v-if="message.reply_to"
      class="flex flex-col min-w-0 gap-0.5 px-2 py-1 border-l-2 rounded-md"
      :class="
        message.from_you
          ? 'border-white bg-white/15'
          : 'border-n-brand bg-n-alpha-2'
      "
      data-testid="bubble-reply-to"
    >
      <span class="text-xs font-semibold">
        {{
          message.reply_to.from_you
            ? t('CLIENT_AREA.CHAT.YOU')
            : message.reply_to.author_name || t('CLIENT_AREA.CHAT.TEAM')
        }}
      </span>
      <span class="text-xs break-words line-clamp-2 opacity-80">
        {{ message.reply_to.content || t('CLIENT_AREA.CHAT.ATTACHMENT') }}
      </span>
    </div>

    <!-- Pesquisa de satisfacao: bolha propria, com estrelas em vez de texto
         corrido. -->
    <template v-if="message.content_type === 'input_csat'">
      <p class="m-0 text-sm whitespace-pre-line break-words">
        {{ message.content }}
      </p>

      <div
        v-if="interactive && !message.csat_answered && !justAnswered"
        class="flex flex-col gap-2 mt-1"
      >
        <div class="flex gap-1">
          <button
            v-for="valor in [1, 2, 3, 4, 5]"
            :key="valor"
            type="button"
            class="p-0.5"
            :aria-label="String(valor)"
            @click="rating = valor"
          >
            <Icon
              icon="i-lucide-star"
              class="size-5"
              :class="valor <= rating ? 'text-n-amber-9' : 'text-n-slate-8'"
            />
          </button>
        </div>
        <TextArea
          v-model="feedback"
          :placeholder="t('CLIENT_AREA.CHAT.CSAT.FEEDBACK_PLACEHOLDER')"
          min-height="2.5rem"
          max-height="6rem"
          class="w-full"
        />
        <Button
          size="sm"
          slate
          faded
          class="self-start"
          :disabled="!rating"
          :is-loading="isSubmitting"
          :label="t('CLIENT_AREA.CHAT.CSAT.SEND')"
          @click="enviarCsat"
        />
      </div>
      <p v-else-if="interactive" class="m-0 text-xs italic opacity-80">
        {{ t('CLIENT_AREA.CHAT.CSAT.THANKS') }}
      </p>
    </template>

    <p
      v-else-if="message.content"
      class="m-0 text-sm whitespace-pre-line break-words"
      :class="{ 'italic opacity-70': message.deleted }"
    >
      {{ message.content }}
    </p>

    <div v-if="message.attachments?.length" class="flex flex-col gap-1.5">
      <template v-for="anexo in message.attachments" :key="anexo.id">
        <template v-if="anexo.file_type === 'audio'">
          <audio
            :src="anexo.data_url"
            controls
            preload="metadata"
            class="max-w-full h-9"
          />
          <p
            v-if="anexo.transcribed_text"
            class="m-0 text-xs italic break-words opacity-90"
          >
            {{ anexo.transcribed_text }}
          </p>
        </template>
        <img
          v-else-if="anexo.file_type === 'image'"
          :src="anexo.data_url"
          class="max-w-full rounded-md max-h-48"
        />
        <a
          v-else
          :href="anexo.data_url"
          target="_blank"
          rel="noopener noreferrer"
          class="inline-flex items-center gap-1.5 px-2 py-1 text-xs border rounded-md border-n-weak"
          :class="message.from_you ? 'text-white' : 'text-n-slate-11'"
          @click="onAttachmentLinkClick"
        >
          <Icon icon="i-lucide-paperclip" class="size-3" />
          {{ t('CLIENT_AREA.CHAT.ATTACHMENT') }}
        </a>
      </template>
    </div>

    <!-- Audio e anexos levam mais tempo que o texto: enquanto o servidor nao confirma, a bolha
         mostra que ainda esta enviando, em vez de parecer vazia ou perdida. -->
    <span
      v-if="message.pending && message.pending_kind"
      class="flex items-center gap-2 text-xs font-medium"
      data-testid="bubble-sending"
    >
      <Icon icon="i-lucide-loader-circle" class="size-4 animate-spin" />
      {{
        message.pending_kind === 'audio'
          ? t('CLIENT_AREA.CHAT.SENDING_AUDIO')
          : t('CLIENT_AREA.CHAT.SENDING_FILES')
      }}
    </span>

    <span
      v-if="message.failed"
      class="flex items-center gap-2 text-xs font-semibold text-white"
    >
      <Icon icon="i-lucide-triangle-alert" class="size-3.5" />
      {{ t('CLIENT_AREA.CHAT.FAILED_LABEL') }}
      <button
        v-if="message.retryPayload"
        type="button"
        class="underline retry-message"
        @click="$emit('retry')"
      >
        {{ t('CLIENT_AREA.CHAT.RETRY') }}
      </button>
    </span>
    <span
      v-else-if="!message.pending"
      class="text-[11px] opacity-70"
      :class="message.from_you ? 'text-white' : 'text-n-slate-10'"
    >
      {{ dataHora(message.created_at) }}
      <template v-if="message.edited">
        {{ `· ${t('CLIENT_AREA.CHAT.EDITED')}` }}
      </template>
    </span>
  </div>
</template>
