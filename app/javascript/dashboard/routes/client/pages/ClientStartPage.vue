<script setup>
/**
 * A tela de ENTRADA da Área do Cliente (`/app/client`): só duas opções, bem
 * grandes - "Falar com a equipe" (o chat) e "Meus tickets" (a lista dos tickets
 * dele). Nada de saudação, novidades ou tutorial: quem entra quer fazer uma de
 * duas coisas, e a tela só precisa dizer qual botão é qual. O cliente NÃO abre
 * ticket sozinho: quem registra o chamado é a equipe, a partir do chat.
 * O menu lateral fica escondido aqui e só aparece depois da escolha (ver
 * `ClientLayout.vue`).
 *
 * É a porta de TODA entrada - login e abertura do site/app partem de
 * /app/client - e nada é lembrado de uma vez para a outra: escolher "Meus
 * tickets" hoje não pula esta tela amanhã. A tela "Principal" (novidades do
 * Portal) continua como uma tela comum do menu, em /app/client/principal. Quem
 * chega por um link direto, como o aviso de resposta num chamado, vai direto
 * para o destino.
 */
import { onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { takeClientReturnTo } from 'dashboard/helper/clientSession';
import Icon from 'dashboard/components-next/icon/Icon.vue';

const { t } = useI18n();
const router = useRouter();

// Quem veio de um formulario da Central de Ajuda sem estar logado volta a ele depois do login.
onMounted(() => {
  const returnTo = takeClientReturnTo();
  if (returnTo) router.replace(returnTo);
});

const classeBotao =
  'flex items-center justify-start w-full max-w-md gap-4 px-6 py-5 text-white rounded-2xl shadow-lg bg-n-brand hover:opacity-90 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-n-brand';
</script>

<template>
  <div
    class="flex flex-col items-center justify-center w-full h-full min-h-0 gap-4 p-6 overflow-y-auto"
  >
    <router-link :to="{ name: 'client_chat' }" :class="classeBotao">
      <Icon icon="i-lucide-message-circle" class="flex-shrink-0 size-8" />
      <span class="flex flex-col gap-1 text-left">
        <span class="text-xl font-semibold tracking-wide uppercase">
          {{ t('CLIENT_AREA.START.TALK_TO_TEAM') }}
        </span>
        <span class="text-sm font-normal opacity-90">
          {{ t('CLIENT_AREA.START.TALK_TO_TEAM_HINT') }}
        </span>
      </span>
    </router-link>

    <router-link :to="{ name: 'client_tickets' }" :class="classeBotao">
      <Icon icon="i-lucide-ticket" class="flex-shrink-0 size-8" />
      <span class="flex flex-col gap-1 text-left">
        <span class="text-xl font-semibold tracking-wide uppercase">
          {{ t('CLIENT_AREA.START.MY_TICKETS') }}
        </span>
        <span class="text-sm font-normal opacity-90">
          {{ t('CLIENT_AREA.START.MY_TICKETS_HINT') }}
        </span>
      </span>
    </router-link>
  </div>
</template>
