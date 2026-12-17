<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { usePolicy } from 'dashboard/composables/usePolicy';
import ReportHubCard from './components/ReportHubCard.vue';
import { REPORT_CARDS } from './reportCards';

const { t } = useI18n();
const { accountScopedRoute } = useAccount();
const { checkPermissions } = usePolicy();
const REPORT_PERMISSIONS = ['administrator', 'report_manage'];

// Um card por relatorio - cada um so' linka pra rota que ja existia. A lista mora em
// reportCards.js, que tambem alimenta as abas.
const allCards = computed(() =>
  REPORT_CARDS.map(card => ({
    ...card,
    title: t(card.titleKey),
    description: t(card.descriptionKey),
    to: accountScopedRoute(card.route),
  }))
);

// Cada card aparece so' para quem pode abrir o relatorio. O padrao e' o de
// Relatorios (admin ou report_manage); o Humor da equipe tem a permissao propria.
const cards = computed(() =>
  allCards.value.filter(card =>
    checkPermissions(card.permissions || REPORT_PERMISSIONS)
  )
);
</script>

<template>
  <div class="py-6">
    <div class="mb-6">
      <h1 class="text-xl font-medium text-n-slate-12 mb-1">
        {{ $t('REPORT.HUB.TITLE') }}
      </h1>
      <p class="text-n-slate-11 text-sm">
        {{ $t('REPORT.HUB.DESCRIPTION') }}
      </p>
    </div>
    <div class="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4">
      <ReportHubCard
        v-for="card in cards"
        :key="card.key"
        :icon="card.icon"
        :title="card.title"
        :description="card.description"
        :to="card.to"
      />
    </div>
  </div>
</template>
