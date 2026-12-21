<script>
import { mapGetters } from 'vuex';
import LoadingState from './components/widgets/LoadingState.vue';
import UpdateBanner from './components/app/UpdateBanner.vue';
import StatusBanner from './components/app/StatusBanner.vue';
import PaymentPendingBanner from './components/app/PaymentPendingBanner.vue';
import PendingEmailVerificationBanner from './components/app/PendingEmailVerificationBanner.vue';
import LowBackupCodesBanner from './components/app/LowBackupCodesBanner.vue';
import MoodCheckInBanner from './components/app/MoodCheckInBanner.vue';
import WhatsappDisconnectedBanner from './components/app/WhatsappDisconnectedBanner.vue';
import vueActionCable from './helper/actionCable';
import { isClientArea } from 'dashboard/helper/clientSession';
import { useRouter } from 'vue-router';
import { useStore } from 'dashboard/composables/store';
import WootSnackbarBox from './components/SnackbarContainer.vue';
import InAppNotifications from './components/InAppNotifications.vue';
import MobileAppPrompt from './components/app/MobileAppPrompt.vue';
import {
  applyColorScheme,
  setColorTheme,
  setUserColorScheme,
  setUserPalette,
  storeColorScheme,
  storePalette,
} from './helper/themeHelper';
import { isOnOnboardingView } from 'v3/helpers/RouteHelper';
import { useAccount } from 'dashboard/composables/useAccount';
import { useFontSize } from 'dashboard/composables/useFontSize';
import {
  registerSubscription,
  verifyServiceWorkerExistence,
} from './helper/pushHelper';
import ReconnectService from 'dashboard/helper/ReconnectService';
import { useUISettings } from 'dashboard/composables/useUISettings';

export default {
  name: 'App',

  components: {
    LoadingState,
    UpdateBanner,
    StatusBanner,
    PaymentPendingBanner,
    WootSnackbarBox,
    InAppNotifications,
    MobileAppPrompt,
    PendingEmailVerificationBanner,
    LowBackupCodesBanner,
    MoodCheckInBanner,
    WhatsappDisconnectedBanner,
  },
  setup() {
    const router = useRouter();
    const store = useStore();
    const { accountId } = useAccount();
    // Use the font size composable (it automatically sets up the watcher)
    const { currentFontSize } = useFontSize();
    const { uiSettings } = useUISettings();

    return {
      router,
      store,
      currentAccountId: accountId,
      currentFontSize,
      uiSettings,
    };
  },
  data() {
    return {
      latestChatwootVersion: null,
      reconnectService: null,
    };
  },
  computed: {
    ...mapGetters({
      getAccount: 'accounts/getAccount',
      isRTL: 'accounts/isRTL',
      currentUser: 'getCurrentUser',
      authUIFlags: 'getAuthUIFlags',
    }),
    hideOnOnboardingView() {
      return !isOnOnboardingView(this.$route);
    },
    // So' o Portal do Cliente convida a baixar o app; o painel dos atendentes
    // nao muda.
    isClientArea() {
      return isClientArea();
    },
  },

  watch: {
    currentAccountId: {
      immediate: true,
      handler() {
        if (this.currentAccountId) {
          this.initializeAccount();
        }
      },
    },
    // As preferencias chegam DEPOIS do primeiro render, junto do usuario. O tema
    // nasce do que este navegador guardou e e corrigido aqui - e o que faz a
    // escolha feita no computador valer tambem no celular, onde o `localStorage`
    // nunca esteve.
    'uiSettings.color_scheme': {
      immediate: true,
      handler(scheme) {
        if (!scheme) return;

        setUserColorScheme(scheme);
        // Guardado tambem neste navegador para a proxima tela de LOGIN daqui: ela
        // acontece antes de existir usuario de quem herdar a preferencia.
        storeColorScheme(scheme);
        applyColorScheme();
      },
    },
    // A paleta (Lunar Pink...) viaja com o usuario igual ao claro/escuro.
    'uiSettings.color_palette': {
      immediate: true,
      handler(palette) {
        if (!palette) return;

        setUserPalette(palette);
        storePalette(palette);
        applyColorScheme();
      },
    },
  },
  mounted() {
    this.initializeColorTheme();
    this.listenToThemeChanges();
    // If user locale is set, use it; otherwise use account locale
    this.setLocale(
      this.uiSettings?.locale || window.chatwootConfig.selectedLocale
    );
  },
  unmounted() {
    if (this.reconnectService) {
      this.reconnectService.disconnect();
    }
  },
  methods: {
    initializeColorTheme() {
      setColorTheme(window.matchMedia('(prefers-color-scheme: dark)').matches);
    },
    listenToThemeChanges() {
      const mql = window.matchMedia('(prefers-color-scheme: dark)');
      mql.onchange = e => setColorTheme(e.matches);
    },
    setLocale(locale) {
      // A Área do Cliente resolve o próprio idioma no boot (vide
      // `entrypoints/dashboard.js`): ela não tem usuário nem conta interna de
      // onde herdar, e `window.chatwootConfig.selectedLocale` chega com o
      // `I18n.locale` do servidor - que, sem sessão de usuário, é o padrão da
      // instalação. Sem esta guarda o `mounted` aqui desfaz aquele ajuste e a
      // área inteira volta para o inglês.
      if (isClientArea()) return;

      if (locale) {
        this.$root.$i18n.locale = locale;
      }
    },
    async initializeAccount() {
      await this.$store.dispatch('accounts/get');
      this.$store.dispatch('setActiveAccount', {
        accountId: this.currentAccountId,
      });
      const account = this.getAccount(this.currentAccountId);
      const { locale, latest_chatwoot_version: latestChatwootVersion } =
        account;
      const { pubsub_token: pubsubToken } = this.currentUser || {};
      // If user locale is set, use it; otherwise use account locale
      this.setLocale(this.uiSettings?.locale || locale);
      this.latestChatwootVersion = latestChatwootVersion;
      vueActionCable.init(this.store, pubsubToken);
      this.reconnectService = new ReconnectService(this.store, this.router);
      window.reconnectService = this.reconnectService;

      verifyServiceWorkerExistence(registration =>
        registration.pushManager.getSubscription().then(subscription => {
          if (subscription) {
            registerSubscription();
          }
        })
      );
    },
  },
};
</script>

<template>
  <div
    v-if="!authUIFlags.isFetching"
    id="app"
    class="flex flex-col w-full h-screen min-h-0 bg-n-background"
    :dir="isRTL ? 'rtl' : 'ltr'"
  >
    <UpdateBanner :latest-chatwoot-version="latestChatwootVersion" />
    <StatusBanner />
    <template v-if="currentAccountId">
      <PendingEmailVerificationBanner v-if="hideOnOnboardingView" />
      <PaymentPendingBanner v-if="hideOnOnboardingView" />
      <LowBackupCodesBanner v-if="hideOnOnboardingView" />
      <MoodCheckInBanner v-if="hideOnOnboardingView" />
      <WhatsappDisconnectedBanner v-if="hideOnOnboardingView" />
    </template>
    <router-view v-slot="{ Component }">
      <transition name="fade" mode="out-in">
        <component :is="Component" />
      </transition>
    </router-view>
    <WootSnackbarBox />
    <InAppNotifications />
    <MobileAppPrompt v-if="isClientArea" />
    <!-- O aviso "Desconectado"/"Reconectado" (NetworkNotification) foi removido
         daqui de proposito: ele aparecia a cada oscilacao da conexao e confundia
         a equipe. O componente continua no repositorio, so' nao e' montado. -->
  </div>
  <LoadingState v-else />
</template>

<style lang="scss">
@import './assets/scss/app';

.v-popper--theme-tooltip .v-popper__inner {
  background: black !important;
  font-size: 0.75rem;
  padding: 4px 8px !important;
  border-radius: 6px;
  font-weight: 400;
}

.v-popper--theme-tooltip .v-popper__arrow-container {
  display: none;
}
</style>
