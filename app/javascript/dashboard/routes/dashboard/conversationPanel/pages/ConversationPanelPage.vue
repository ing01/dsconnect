<script setup>
/**
 * O Painel de Conversas: três cards (em atendimento / aguardando / esperando há
 * muito tempo) pelo tempo que o cliente espera resposta, mais indicadores, a
 * lista da faixa escolhida e a distribuição por agente e por caixa.
 *
 * Os tempos de cada faixa vêm das Configurações (nada fixo aqui). Atualiza
 * sozinho: em tempo real quando há movimento e por tempo, como garantia.
 */
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useConversationPanel } from '../useConversationPanel';
import { BAND_KEYS } from '../bands';
import { formatWait } from '../waitTime';
import PanelStatCard from '../components/PanelStatCard.vue';
import PanelConversationList from '../components/PanelConversationList.vue';
import PanelBreakdown from '../components/PanelBreakdown.vue';
import PanelHandledToday from '../components/PanelHandledToday.vue';

const SOUND_KEY = 'cw_conversation_panel_sound';
const QUEUE_KEY = 'cw_conversation_panel_queue';

const { t } = useI18n();
const { accountId } = useAccount();
const store = useStore();
const queues = useMapGetter('queues/getQueues');

// A fila escolhida fica lembrado neste navegador; vazio = todas as filas.
const readQueue = () => {
  try {
    return window.localStorage.getItem(QUEUE_KEY) || '';
  } catch {
    return '';
  }
};
const queueId = ref(readQueue());
const onQueueChange = () => {
  try {
    window.localStorage.setItem(QUEUE_KEY, queueId.value || '');
  } catch {
    // Sem lembrar a escolha, o painel segue funcionando.
  }
};

const { data, isLoading, hasError, nowMs, refresh } =
  useConversationPanel(queueId);

const root = ref(null);
const selectedBand = ref(null);
const isTv = ref(false);
const soundOn = ref(null);

const counts = computed(() => data.value?.counts || {});
const settings = computed(() => data.value?.settings || {});
const updatedAt = computed(() =>
  data.value
    ? new Date(data.value.generated_at).toLocaleTimeString('pt-BR')
    : ''
);

const bandHint = band => {
  const minutes = settings.value.orange_until_minutes;
  return t(`CONVERSATION_PANEL.BANDS.${band.toUpperCase()}.HINT`, { minutes });
};

// A maior espera de cada faixa: a conversa mais antiga da lista dela.
const infoText = band =>
  t(`CONVERSATION_PANEL.BANDS.${band.toUpperCase()}.INFO`, {
    minutes: settings.value.orange_until_minutes,
  });

const longestIn = band => {
  const first = data.value?.conversations?.[band]?.[0];
  if (!first?.waiting_since) return null;
  return Math.max(
    Math.floor((nowMs.value - Date.parse(first.waiting_since)) / 1000),
    0
  );
};

const toggleBand = band => {
  selectedBand.value = selectedBand.value === band ? null : band;
};

const longestWait = computed(() => counts.value.longest_wait_conversation);
const longestSecondsNow = computed(() =>
  longestWait.value?.waiting_since
    ? Math.max(
        Math.floor(
          (nowMs.value - Date.parse(longestWait.value.waiting_since)) / 1000
        ),
        0
      )
    : null
);

const stats = computed(() => [
  {
    key: 'WITH_AI',
    value: counts.value.with_ai ?? 0,
    hint: t('CONVERSATION_PANEL.STATS.WITH_AI_HINT'),
    icon: 'i-lucide-bot',
  },
  { key: 'OPEN', value: counts.value.total ?? 0 },
  { key: 'UNASSIGNED', value: counts.value.unassigned ?? 0 },
  { key: 'PAUSED', value: counts.value.paused ?? 0 },
  {
    key: 'AVERAGE_WAIT',
    hint: t('CONVERSATION_PANEL.STATS.AVERAGE_HINT'),
    value: counts.value.average_first_response_seconds
      ? formatWait(counts.value.average_first_response_seconds)
      : t('CONVERSATION_PANEL.STATS.NONE'),
  },
  {
    key: 'LONGEST_WAIT',
    hint: t('CONVERSATION_PANEL.STATS.LONGEST_HINT'),
    value:
      longestSecondsNow.value === null
        ? t('CONVERSATION_PANEL.STATS.NONE')
        : formatWait(longestSecondsNow.value),
    customer: longestWait.value,
  },
]);

// Som: preferência de CADA pessoa (navegador); sem escolha, vale o padrão da conta.
const readSound = () => {
  try {
    const saved = window.localStorage.getItem(SOUND_KEY);
    return saved === null ? null : saved === 'true';
  } catch {
    return null;
  }
};

const isSoundEnabled = computed(() =>
  soundOn.value === null ? Boolean(settings.value.sound_enabled) : soundOn.value
);

const toggleSound = () => {
  soundOn.value = !isSoundEnabled.value;
  try {
    window.localStorage.setItem(SOUND_KEY, String(soundOn.value));
  } catch {
    // Não poder lembrar a escolha não derruba o painel.
  }
};

const beep = () => {
  try {
    const AudioContextClass = window.AudioContext || window.webkitAudioContext;
    const context = new AudioContextClass();
    const oscillator = context.createOscillator();
    const gain = context.createGain();
    oscillator.type = 'sine';
    oscillator.frequency.value = 880;
    gain.gain.value = 0.15;
    oscillator.connect(gain);
    gain.connect(context.destination);
    oscillator.start();
    oscillator.stop(context.currentTime + 0.35);
    oscillator.onended = () => context.close();
  } catch {
    // Navegador sem áudio liberado: o painel segue só visual.
  }
};

// O título da aba avisa o vermelho mesmo com o painel em segundo plano. O som
// toca em duas situações: alguém entra na fila (um bipe) e cresce o número de
// "esperando há muito tempo" (dois bipes, para distinguir).
const originalTitle = document.title;
watch(
  () => [counts.value.unassigned, counts.value.red],
  ([unassigned, red], previous) => {
    document.title = red > 0 ? `🔴 ${red} · ${originalTitle}` : originalTitle;
    if (!isSoundEnabled.value || !previous) return;

    const [previousUnassigned, previousRed] = previous;
    if (previousRed !== undefined && red > previousRed) {
      beep();
      setTimeout(beep, 450);
    } else if (
      previousUnassigned !== undefined &&
      unassigned > previousUnassigned
    ) {
      beep();
    }
  }
);

const onFullscreenChange = () => {
  isTv.value = Boolean(document.fullscreenElement);
};

const toggleTv = async () => {
  try {
    if (document.fullscreenElement) await document.exitFullscreen();
    else await root.value?.requestFullscreen();
  } catch {
    // Tela cheia bloqueada pelo navegador: o painel continua normal.
  }
};

onMounted(() => {
  store.dispatch('queues/get');
  soundOn.value = readSound();
  document.addEventListener('fullscreenchange', onFullscreenChange);
});

onBeforeUnmount(() => {
  document.title = originalTitle;
  document.removeEventListener('fullscreenchange', onFullscreenChange);
});
</script>

<template>
  <div
    ref="root"
    class="flex flex-col w-full h-full min-h-0 gap-5 p-4 overflow-y-auto sm:p-6 bg-n-background"
    data-testid="conversation-panel"
  >
    <header class="flex flex-wrap items-center justify-between gap-3">
      <div class="flex flex-col min-w-0">
        <h1 class="m-0 text-2xl font-semibold text-n-slate-12">
          {{ t('CONVERSATION_PANEL.TITLE') }}
        </h1>
        <p class="m-0 text-sm text-n-slate-11">
          {{ t('CONVERSATION_PANEL.SUBTITLE') }}
        </p>
      </div>

      <div class="flex flex-wrap items-center gap-2">
        <label class="flex items-center gap-2 text-sm text-n-slate-11">
          {{ t('CONVERSATION_PANEL.QUEUE_FILTER.LABEL') }}
          <select
            v-model="queueId"
            class="!mb-0 h-8 !py-0 text-sm w-auto min-w-40"
            data-testid="panel-queue-filter"
            @change="onQueueChange"
          >
            <option value="">
              {{ t('CONVERSATION_PANEL.QUEUE_FILTER.ALL') }}
            </option>
            <option
              v-for="queue in queues"
              :key="queue.id"
              :value="String(queue.id)"
            >
              {{ queue.name }}
            </option>
          </select>
        </label>
        <span
          class="flex items-center gap-2 text-xs text-n-slate-11"
          data-testid="panel-status"
        >
          <span
            class="size-2 rounded-full"
            :class="hasError ? 'bg-n-ruby-9' : 'bg-n-teal-9'"
          />
          {{
            hasError
              ? t('CONVERSATION_PANEL.RECONNECTING')
              : t('CONVERSATION_PANEL.LIVE')
          }}
          <template v-if="updatedAt">
            ·
            {{ t('CONVERSATION_PANEL.UPDATED_AT', { time: updatedAt }) }}
          </template>
        </span>
        <Button
          slate
          faded
          size="sm"
          icon="i-lucide-refresh-cw"
          :label="t('CONVERSATION_PANEL.REFRESH')"
          @click="refresh"
        />
        <Button
          slate
          faded
          size="sm"
          :icon="isSoundEnabled ? 'i-lucide-volume-2' : 'i-lucide-volume-x'"
          :label="
            isSoundEnabled
              ? t('CONVERSATION_PANEL.SOUND_ON')
              : t('CONVERSATION_PANEL.SOUND_OFF')
          "
          data-testid="panel-sound"
          @click="toggleSound"
        />
        <Button
          slate
          faded
          size="sm"
          :icon="isTv ? 'i-lucide-minimize' : 'i-lucide-maximize'"
          :label="
            isTv
              ? t('CONVERSATION_PANEL.EXIT_TV_MODE')
              : t('CONVERSATION_PANEL.TV_MODE')
          "
          @click="toggleTv"
        />
      </div>
    </header>

    <p v-if="isLoading" class="m-0 text-sm text-n-slate-11">
      {{ t('CONVERSATION_PANEL.LOADING') }}
    </p>

    <template v-else-if="data">
      <div
        class="grid gap-4 md:grid-cols-3"
        :class="isTv ? 'gap-6' : ''"
        data-testid="panel-cards"
      >
        <PanelStatCard
          v-for="band in BAND_KEYS"
          :key="band"
          :band="band"
          :count="counts[band] || 0"
          :total="counts.total || 0"
          :hint="bandHint(band)"
          :info="infoText(band)"
          :longest-seconds="band === 'green' ? null : longestIn(band)"
          :is-active="selectedBand === band"
          @select="toggleBand"
        />
      </div>

      <div
        class="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-6"
        data-testid="panel-stats"
      >
        <div
          v-for="stat in stats"
          :key="stat.key"
          class="flex flex-col gap-0.5 px-4 py-3 border rounded-xl border-n-weak bg-n-solid-2"
          :data-testid="`panel-stat-${stat.key}`"
        >
          <span class="flex items-center gap-1 text-xs text-n-slate-11">
            <Icon v-if="stat.icon" :icon="stat.icon" class="size-3.5" />
            {{ t(`CONVERSATION_PANEL.STATS.${stat.key}`) }}
          </span>
          <span class="text-xl font-semibold tabular-nums text-n-slate-12">
            {{ stat.value }}
          </span>
          <a
            v-if="stat.customer"
            :href="`/app/accounts/${accountId}/conversations/${stat.customer.display_id}`"
            class="text-xs font-medium truncate text-n-brand hover:underline"
            :data-testid="`panel-stat-customer-${stat.key}`"
          >
            {{ stat.customer.contact_name || `#${stat.customer.display_id}` }}
          </a>
          <span v-if="stat.hint" class="text-xs text-n-slate-10">
            {{ stat.hint }}
          </span>
        </div>
      </div>

      <PanelConversationList
        v-if="selectedBand"
        :band="selectedBand"
        :items="data.conversations[selectedBand]"
        :total="counts[selectedBand] || 0"
        :now-ms="nowMs"
        :account-id="accountId"
        @close="selectedBand = null"
      />

      <div class="grid gap-4 lg:grid-cols-2">
        <PanelBreakdown
          :title="t('CONVERSATION_PANEL.BREAKDOWN.BY_AGENT')"
          :rows="data.by_agent"
          :empty-name="t('CONVERSATION_PANEL.BREAKDOWN.UNASSIGNED')"
        />
        <PanelHandledToday :rows="data.handled_today" />
      </div>
    </template>

    <p v-else-if="hasError" class="m-0 text-sm text-n-ruby-11">
      <Icon icon="i-lucide-triangle-alert" class="inline size-4" />
      {{ t('CONVERSATION_PANEL.ERROR') }}
    </p>
  </div>
</template>
