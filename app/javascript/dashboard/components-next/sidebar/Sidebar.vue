<script setup>
import { h, ref, computed, onMounted, watch } from 'vue';
import { provideSidebarContext, useSidebarResize } from './provider';
import { useAccount } from 'dashboard/composables/useAccount';
import { useConfig } from 'dashboard/composables/useConfig';
import { useMapGetter } from 'dashboard/composables/store';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useSidebarKeyboardShortcuts } from './useSidebarKeyboardShortcuts';
import { vOnClickOutside } from '@vueuse/components';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { useWindowSize, useEventListener } from '@vueuse/core';

import SidebarGroup from './SidebarGroup.vue';
import SidebarProfileMenu from './SidebarProfileMenu.vue';
import SidebarChangelogCard from './SidebarChangelogCard.vue';
import SidebarChangelogButton from './SidebarChangelogButton.vue';
// eslint-disable-next-line no-unused-vars
import ChannelLeaf from './ChannelLeaf.vue';
// eslint-disable-next-line no-unused-vars
import ChannelIcon from 'next/icon/ChannelIcon.vue';
import SidebarAccountSwitcher from './SidebarAccountSwitcher.vue';
import SidebarTicketSearch from './SidebarTicketSearch.vue';
import { useWorkspacePages } from '../workspace-tabs/useWorkspacePages';
import { flattenMenu } from '../workspace-tabs/workspacePages';
import { reportTabItems } from 'dashboard/routes/dashboard/settings/reports/reportCards';
import { useSidebarFavorites, orderMenuItems } from './useSidebarFavorites';
import Logo from 'next/icon/Logo.vue';
import Icon from 'next/icon/Icon.vue';
import SidebarComposeMenu from './SidebarComposeMenu.vue';
import {
  SIDEBAR_SORT_SECTIONS,
  getSidebarSortOptions,
  resolveSidebarSort,
  sortSidebarItems,
} from 'dashboard/helper/sidebarSort';

const props = defineProps({
  isMobileSidebarOpen: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits([
  'closeKeyShortcutModal',
  'openKeyShortcutModal',
  'showCreateAccountModal',
  'closeMobileSidebar',
]);

const { setCatalog: setPageCatalog } = useWorkspacePages();
const { accountScopedRoute, isOnChatwootCloud } = useAccount();
const { isEnterprise } = useConfig();
const store = useStore();

// Calls run on the enterprise-only API (cloud runs enterprise); hide the entry
// on community so it doesn't lead to a dashboard/CTA the backend can't serve.
// eslint-disable-next-line no-unused-vars
const isCallsAvailable = computed(
  () => isOnChatwootCloud.value || isEnterprise
);
const { t } = useI18n();

const isACustomBrandedInstance = useMapGetter(
  'globalConfig/isACustomBrandedInstance'
);
const isRTL = useMapGetter('accounts/isRTL');

const { width: windowWidth } = useWindowSize();
const isMobile = computed(() => windowWidth.value < 768);

const accountId = useMapGetter('getCurrentAccountId');
const currentUserId = useMapGetter('getCurrentUserID');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);

const hasConversationUnreadCounts = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.CONVERSATION_UNREAD_COUNTS
  );
});

const hasFilteredUnreadCounts = computed(() => {
  return (
    hasConversationUnreadCounts.value &&
    isFeatureEnabledonAccount.value(
      accountId.value,
      FEATURE_FLAGS.UNREAD_COUNT_FOR_FILTERS
    )
  );
});

const hasDataImport = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.DATA_IMPORT
  );
});

const fetchConversationUnreadCounts = ([currentAccountId, isEnabled]) => {
  if (!currentAccountId) return;

  if (!isEnabled) {
    store.dispatch('conversationUnreadCounts/clear');
    return;
  }

  store.dispatch('conversationUnreadCounts/get');
};

// O numero do item "Conversas"/"Todas as conversas" e' o total de ABERTAS
// NA FILA da conta inteira - pedido deliberadamente diferente do total de
// nao lidas (ver `conversationQueueCount`), entao busca por fora do feature
// flag de nao-lidas acima.
const fetchConversationQueueCount = currentAccountId => {
  if (!currentAccountId) return;
  store.dispatch('conversationQueueCount/get');
};

const fetchSidebarSortPreferences = ([currentAccountId, userId]) => {
  if (!currentAccountId || !userId) return;
  store.dispatch('sidebarSortPreferences/initialize');
};

const toggleShortcutModalFn = show => {
  if (show) {
    emit('openKeyShortcutModal');
  } else {
    emit('closeKeyShortcutModal');
  }
};

useSidebarKeyboardShortcuts(toggleShortcutModalFn);

const expandedItem = ref(null);

const setExpandedItem = name => {
  expandedItem.value = expandedItem.value === name ? null : name;
};

const {
  sidebarWidth,
  isCollapsed,
  setSidebarWidth,
  saveWidth,
  snapToCollapsed,
  snapToExpanded,
  COLLAPSED_THRESHOLD,
} = useSidebarResize();

// On mobile, sidebar is always expanded (flyout mode)
const isEffectivelyCollapsed = computed(
  () => !isMobile.value && isCollapsed.value
);

// Resize handle logic
const isResizing = ref(false);
const startX = ref(0);
const startWidth = ref(0);

provideSidebarContext({
  expandedItem,
  setExpandedItem,
  isCollapsed: isEffectivelyCollapsed,
  sidebarWidth,
  isResizing,
});

// Get clientX from mouse or touch event
const getClientX = event =>
  event.touches ? event.touches[0].clientX : event.clientX;

const onResizeStart = event => {
  isResizing.value = true;
  startX.value = getClientX(event);
  startWidth.value = sidebarWidth.value;
  Object.assign(document.body.style, {
    cursor: 'col-resize',
    userSelect: 'none',
  });
  // Prevent default to avoid scrolling on touch
  event.preventDefault();
};

const onResizeMove = event => {
  if (!isResizing.value) return;

  const delta = isRTL.value
    ? startX.value - getClientX(event)
    : getClientX(event) - startX.value;
  setSidebarWidth(startWidth.value + delta);
};

const onResizeEnd = () => {
  if (!isResizing.value) return;

  isResizing.value = false;
  Object.assign(document.body.style, { cursor: '', userSelect: '' });

  // Snap to collapsed state if below threshold
  if (sidebarWidth.value < COLLAPSED_THRESHOLD) {
    snapToCollapsed();
  } else {
    saveWidth();
  }
};

const onResizeHandleDoubleClick = () => {
  if (isCollapsed.value) snapToExpanded();
  else snapToCollapsed();
};

// O botao do topo faz o mesmo que arrastar a borda ate o fim (ou dar duplo clique
// nela): recolhe o menu, ou abre de novo. So' no desktop; no celular o menu
// ja abre e fecha por conta propria.
const toggleSidebar = onResizeHandleDoubleClick;

// Support both mouse and touch events
useEventListener(document, 'mousemove', onResizeMove);
useEventListener(document, 'mouseup', onResizeEnd);
useEventListener(document, 'touchmove', onResizeMove, { passive: false });
useEventListener(document, 'touchend', onResizeEnd);

const inboxes = useMapGetter('inboxes/getInboxes');
const labels = useMapGetter('labels/getLabelsOnSidebar');
const getInboxUnreadCount = useMapGetter(
  'conversationUnreadCounts/getInboxUnreadCount'
);
const getLabelUnreadCount = useMapGetter(
  'conversationUnreadCounts/getLabelUnreadCount'
);
const getTeamUnreadCount = useMapGetter(
  'conversationUnreadCounts/getTeamUnreadCount'
);
// eslint-disable-next-line no-unused-vars
const mentionsUnreadCount = useMapGetter(
  'conversationUnreadCounts/getMentionsUnreadCount'
);
// eslint-disable-next-line no-unused-vars
const participatingUnreadCount = useMapGetter(
  'conversationUnreadCounts/getParticipatingUnreadCount'
);
// eslint-disable-next-line no-unused-vars
const unattendedUnreadCount = useMapGetter(
  'conversationUnreadCounts/getUnattendedUnreadCount'
);
const getFolderUnreadCount = useMapGetter(
  'conversationUnreadCounts/getFolderUnreadCount'
);
const queueConversationsCount = useMapGetter(
  'conversationQueueCount/getQueueCount'
);
const getTeamQueueCount = useMapGetter(
  'conversationQueueCount/getTeamQueueCount'
);
const teams = useMapGetter('teams/getMyTeams');
const contactCustomViews = useMapGetter('customViews/getContactCustomViews');
const conversationCustomViews = useMapGetter(
  'customViews/getConversationCustomViews'
);
const getSidebarSectionSort = useMapGetter(
  'sidebarSortPreferences/getSectionSort'
);

// O navegador limita as chamadas simultaneas ao mesmo servidor; abrir tudo de
// uma vez fazia a tela esperar na fila. O que aparece na primeira tela sai
// primeiro; o resto espera o navegador ficar livre.
const whenIdle = callback => {
  if (typeof window.requestIdleCallback === 'function') {
    window.requestIdleCallback(callback, { timeout: 2000 });
  } else {
    setTimeout(callback, 800);
  }
};

onMounted(() => {
  store.dispatch('labels/get');
  store.dispatch('inboxes/get');
  store.dispatch('notifications/unReadCount');
  store.dispatch('tickets/fetchTriageCount');
  store.dispatch('teams/get');
  store.dispatch('queues/get');
  whenIdle(() => {
    // As salas do Chat Interno precisam estar carregadas para o contador do menu
    // existir fora da tela do Chat - antes elas so eram buscadas ao abri-la, e
    // enquanto isso o contador ficava em zero e as mensagens novas eram ignoradas.
    store.dispatch('internalChat/setDirectory');
    store.dispatch('internalChat/fetchRooms').catch(() => {});
    store.dispatch('attributes/get');
    store.dispatch('customViews/get', 'conversation');
    store.dispatch('customViews/get', 'contact');
  });
});

watch([accountId, hasConversationUnreadCounts], fetchConversationUnreadCounts, {
  immediate: true,
});

watch(accountId, fetchConversationQueueCount, { immediate: true });

watch([accountId, currentUserId], fetchSidebarSortPreferences, {
  immediate: true,
});

const hasUnreadCountsForSection = section => {
  if (section === SIDEBAR_SORT_SECTIONS.FOLDERS) {
    return hasFilteredUnreadCounts.value;
  }

  return hasConversationUnreadCounts.value;
};

const getSortOptionsForSection = section =>
  getSidebarSortOptions(section, {
    hasUnreadCounts: hasUnreadCountsForSection(section),
  });

const getSortForSection = section =>
  resolveSidebarSort(section, getSidebarSectionSort.value(section), {
    hasUnreadCounts: hasUnreadCountsForSection(section),
  });

const updateSortPreference = (section, sortBy) => {
  store.dispatch('sidebarSortPreferences/setSectionSort', {
    section,
    sortBy,
  });
};

const buildSortConfig = section => ({
  sortOptions: getSortOptionsForSection(section),
  activeSort: getSortForSection(section),
  onSortChange: sortBy => updateSortPreference(section, sortBy),
});

const sortedFolders = computed(() =>
  sortSidebarItems(conversationCustomViews.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.FOLDERS),
    labelKey: view => view.name,
    unreadCountKey: view => getFolderUnreadCount.value(view.id),
  })
);

const sortedTeams = computed(() =>
  sortSidebarItems(teams.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.TEAMS),
    labelKey: team => team.name,
    unreadCountKey: team => getTeamUnreadCount.value(team.id),
  })
);

// eslint-disable-next-line no-unused-vars
const sortedInboxes = computed(() =>
  sortSidebarItems(inboxes.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.CHANNELS),
    labelKey: inbox => inbox.name,
    unreadCountKey: inbox => getInboxUnreadCount.value(inbox.id),
  })
);

const sortedLabels = computed(() =>
  sortSidebarItems(labels.value, {
    sortBy: getSortForSection(SIDEBAR_SORT_SECTIONS.LABELS),
    labelKey: label => label.title,
    unreadCountKey: label => getLabelUnreadCount.value(label.id),
  })
);

const closeMobileSidebar = () => {
  if (!props.isMobileSidebarOpen) return;
  emit('closeMobileSidebar');
};

const menuItems = computed(() => {
  return [
    {
      name: 'Principal',
      label: t('SIDEBAR.PRINCIPAL'),
      icon: 'i-lucide-layout-dashboard',
      to: accountScopedRoute('principal'),
      activeOn: ['principal'],
    },
    {
      name: 'Inbox',
      label: t('SIDEBAR.INBOX'),
      icon: 'i-lucide-inbox',
      to: accountScopedRoute('inbox_view'),
      activeOn: ['inbox_view', 'inbox_view_conversation'],
      getterKeys: {
        count: 'notifications/getUnreadCount',
      },
    },
    {
      name: 'Conversation',
      alertKind: 'conversations',
      label: t('SIDEBAR.CONVERSATIONS'),
      icon: 'i-lucide-message-circle',
      // O total de ABERTAS NA FILA da conta inteira fica no proprio item,
      // com o grupo fechado - deliberadamente diferente do total de nao
      // lidas (ver conversationQueueCount), e tambem diferente do "Todos" da
      // tela de Conversas (que conta so' dentro do filtro/status ativo ali).
      getterKeys: {
        count: 'conversationQueueCount/getQueueCount',
      },
      children: [
        {
          name: 'All',
          label: t('SIDEBAR.ALL_CONVERSATIONS'),
          icon: 'i-lucide-inbox',
          badgeCount: queueConversationsCount.value,
          activeOn: ['inbox_conversation'],
          to: accountScopedRoute('home'),
        },
        /* {
          name: 'Mentions',
          label: t('SIDEBAR.MENTIONED_CONVERSATIONS'),
          icon: 'i-lucide-at-sign',
          badgeCount: hasFilteredUnreadCounts.value
            ? mentionsUnreadCount.value
            : 0,
          activeOn: ['conversation_through_mentions'],
          to: accountScopedRoute('conversation_mentions'),
        }, 
        {
          name: 'Participating',
          label: t('SIDEBAR.PARTICIPATING_CONVERSATIONS'),
          icon: 'i-lucide-user-round-check',
          badgeCount: hasFilteredUnreadCounts.value
            ? participatingUnreadCount.value
            : 0,
          activeOn: ['conversation_through_participating'],
          to: accountScopedRoute('conversation_participating'),
        },
        {
          name: 'Unattended',
          activeOn: ['conversation_through_unattended'],
          label: t('SIDEBAR.UNATTENDED_CONVERSATIONS'),
          icon: 'i-lucide-clock-alert',
          badgeCount: hasFilteredUnreadCounts.value
            ? unattendedUnreadCount.value
            : 0,
          to: accountScopedRoute('conversation_unattended'),
        }, */
        {
          name: 'Folders',
          label: t('SIDEBAR.CUSTOM_VIEWS_FOLDER'),
          icon: 'i-lucide-folder',
          activeOn: ['conversations_through_folders'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.FOLDERS),
          collapsible: true,
          showTreeLine: true,
          children: sortedFolders.value.map(view => ({
            name: `${view.name}-${view.id}`,
            label: view.name,
            badgeCount: hasFilteredUnreadCounts.value
              ? getFolderUnreadCount.value(view.id)
              : 0,
            to: accountScopedRoute('folder_conversations', { id: view.id }),
          })),
        },
        {
          name: 'Teams',
          label: t('SIDEBAR.TEAMS'),
          icon: 'i-lucide-users',
          activeOn: ['conversations_through_team'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.TEAMS),
          collapsible: true,
          showTreeLine: true,
          children: sortedTeams.value.map(team => ({
            name: `${team.name}-${team.id}`,
            label: team.name,
            // Quantas estao na fila do time, como a aba "Na fila" da lista.
            badgeCount: getTeamQueueCount.value(team.id),
            to: accountScopedRoute('team_conversations', { teamId: team.id }),
          })),
        },
        /* Aba "Canais" ocultada a pedido - redundante com Times/Rotulos pro
           fluxo de atendimento daqui. Codigo mantido comentado (mesmo padrao
           do bloco Mentions/Participating/Unattended logo acima) caso volte
           a fazer sentido.
        {
          name: 'Channels',
          label: t('SIDEBAR.CHANNELS'),
          icon: 'i-lucide-mailbox',
          activeOn: ['conversation_through_inbox'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.CHANNELS),
          collapsible: true,
          showTreeLine: true,
          children: sortedInboxes.value.map(inbox => ({
            name: `${inbox.name}-${inbox.id}`,
            label: inbox.name,
            badgeCount: getInboxUnreadCount.value(inbox.id),
            icon: h(ChannelIcon, { inbox, class: 'size-[16px]' }),
            to: accountScopedRoute('inbox_dashboard', { inbox_id: inbox.id }),
            component: leafProps =>
              h(ChannelLeaf, {
                label: leafProps.label,
                active: leafProps.active,
                inbox,
                badgeCount: leafProps.badgeCount,
              }),
          })),
        }, */
        {
          name: 'Labels',
          label: t('SIDEBAR.LABELS'),
          icon: 'i-lucide-tag',
          activeOn: ['conversations_through_label'],
          ...buildSortConfig(SIDEBAR_SORT_SECTIONS.LABELS),
          collapsible: true,
          showTreeLine: true,
          children: sortedLabels.value.map(label => ({
            name: `${label.title}-${label.id}`,
            label: label.title,
            badgeCount: getLabelUnreadCount.value(label.id),
            icon: h('span', {
              class: `size-[8px] rounded-sm`,
              style: { backgroundColor: label.color },
            }),
            to: accountScopedRoute('label_conversations', {
              label: label.title,
            }),
          })),
        },
      ],
    },
    {
      name: 'Internal Chat',
      alertKind: 'internal_chat',
      label: t('SIDEBAR.INTERNAL_CHAT'),
      icon: 'i-lucide-messages-square',
      to: accountScopedRoute('internal_chat'),
      activeOn: ['internal_chat'],
      // O contador vem do estado mockado do prototipo; quando o backend
      // existir, basta trocar o getter.
      getterKeys: {
        count: 'internalChat/getUnreadCount',
      },
    },
    {
      name: 'Emails',
      label: t('SIDEBAR.EMAILS'),
      icon: 'i-lucide-mail',
      to: accountScopedRoute('email_conversations'),
      activeOn: ['email_conversations', 'conversation_through_emails'],
    },
    {
      name: 'Tickets',
      label: t('SIDEBAR.TICKETS'),
      icon: 'i-lucide-kanban-square',
      to: accountScopedRoute('tickets_index'),
      activeOn: ['tickets_index'],
    },
    {
      // A fila do que os clientes abriram e ainda ninguem aceitou.
      name: 'Triagem',
      label: t('SIDEBAR.TICKET_TRIAGE'),
      icon: 'i-lucide-inbox',
      to: accountScopedRoute('tickets_triage'),
      activeOn: ['tickets_triage'],
      // O numero aqui existe para a pessoa saber que tem chamado esperando SEM
      // abrir a tela - a fila nao se anuncia sozinha, e quem nao entra nela nao
      // descobre que ela cresceu.
      getterKeys: {
        count: 'tickets/getTriageCount',
      },
    },
    {
      // Backlog + Sprints do Modulo de Desenvolvimento. A entrada existe para
      // toda conta, igual a Triagem - quem nao tem Mesa com o modulo ligado so'
      // ve a tela vazia, sem nenhum item novo aparecer so' por isso.
      name: 'Backlog',
      label: t('SIDEBAR.DEVELOPMENT_BACKLOG'),
      icon: 'i-lucide-list-checks',
      to: accountScopedRoute('tickets_backlog'),
      activeOn: ['tickets_backlog'],
    },
    {
      name: 'Projects',
      label: t('SIDEBAR.PROJECTS'),
      icon: 'i-lucide-kanban',
      to: accountScopedRoute('projects_index'),
      activeOn: ['projects_index'],
    },
    {
      name: 'ConversationPanel',
      label: t('SIDEBAR.CONVERSATION_PANEL'),
      icon: 'i-lucide-gauge',
      to: accountScopedRoute('conversation_panel_index'),
      activeOn: ['conversation_panel_index'],
    },
    {
      name: 'ImplementationReports',
      label: t('SIDEBAR.IMPLEMENTATION_REPORTS'),
      icon: 'i-lucide-bar-chart-3',
      to: accountScopedRoute('implementation_reports_index'),
      activeOn: ['implementation_reports_index'],
    },
    {
      // Um item para os dois canais de sugestao: o quadro INTERNO da equipe e o
      // SAC dos CLIENTES, que se alcanca por um botao dentro da pagina. Dois
      // itens de menu com nomes parecidos faziam a equipe abrir o errado.
      //
      // Por isso o item continua ativo nas rotas do SAC: sair do item ativo ao
      // entrar la faria o menu perder a referencia de onde se esta.
      name: 'Suggestions',
      label: t('SIDEBAR.SUGGESTIONS'),
      icon: 'i-lucide-lightbulb',
      to: accountScopedRoute('suggestions_index'),
      activeOn: [
        'suggestions_index',
        'manifestations_index',
        'manifestation_detail',
      ],
    },
    {
      // Os quatro itens do Comercial, que eram soltos no menu, agora moram
      // dentro de um drop so - o mesmo padrao de "Empresas"
      // (Companies, abaixo): um item pai com `children`, sem `to` proprio.
      //
      // A permissao continua por ROTA, nao pelo grupo: `SidebarGroup` so
      // mostra o pai quando pelo menos um filho passa por `isAllowed(to)`
      // (administrador ou `commercial_manage` - ver provider.js/usePolicy).
      // Quem nao tem a permissao nao ve nem o "Comercial" na lista.
      name: 'Commercial',
      label: t('SIDEBAR.CRM'),
      icon: 'i-lucide-briefcase-business',
      children: [
        {
          name: 'CrmClients',
          label: t('SIDEBAR.CRM_CLIENTS'),
          to: accountScopedRoute('crm_clients_index'),
          activeOn: ['crm_clients_index'],
        },
        {
          name: 'CrmSales',
          label: t('SIDEBAR.CRM_SALES'),
          to: accountScopedRoute('crm_sales_index'),
          activeOn: ['crm_sales_index'],
        },
        {
          name: 'CrmDashboard',
          label: t('SIDEBAR.CRM_DASHBOARD'),
          to: accountScopedRoute('crm_dashboard_index'),
          activeOn: ['crm_dashboard_index'],
        },
        {
          name: 'CrmContracts',
          label: t('SIDEBAR.CRM_CONTRACTS'),
          to: accountScopedRoute('crm_contracts_index'),
          // A lista de contratos fechados abre por um botao daqui (e nao
          // mais por um item solto em "Empresas").
          activeOn: ['crm_contracts_index', 'contracts_dashboard_index'],
        },
      ],
    },
    {
      name: 'Agenda',
      label: t('SIDEBAR.AGENDA'),
      icon: 'i-lucide-calendar-days',
      to: accountScopedRoute('agenda_index'),
      activeOn: ['agenda_index'],
    },
    {
      name: 'Companies',
      label: t('SIDEBAR.COMPANIES'),
      icon: 'i-lucide-building-2',
      children: [
        {
          name: 'All Companies',
          label: t('SIDEBAR.ALL_COMPANIES'),
          to: accountScopedRoute(
            'companies_dashboard_index',
            {},
            { page: 1, search: undefined }
          ),
          activeOn: ['companies_dashboard_index', 'companies_dashboard_show'],
        },
        {
          name: 'Companies Management',
          label: t('SIDEBAR.COMPANIES_MANAGEMENT'),
          to: accountScopedRoute('companies_management_index'),
          activeOn: ['companies_management_index'],
        },
        {
          name: 'Contacts',
          label: t('SIDEBAR.CONTACTS'),
          icon: 'i-lucide-contact',
          children: [
            {
              name: 'All Contacts',
              label: t('SIDEBAR.ALL_CONTACTS'),
              to: accountScopedRoute(
                'contacts_dashboard_index',
                {},
                { page: 1, search: undefined }
              ),
              activeOn: ['contacts_dashboard_index', 'contacts_edit'],
            },
            {
              name: 'Active',
              label: t('SIDEBAR.ACTIVE'),
              to: accountScopedRoute('contacts_dashboard_active'),
              activeOn: ['contacts_dashboard_active'],
            },
            {
              name: 'Segments',
              icon: 'i-lucide-group',
              label: t('SIDEBAR.CUSTOM_VIEWS_SEGMENTS'),
              collapsible: true,
              showTreeLine: true,
              children: contactCustomViews.value.map(view => ({
                name: `${view.name}-${view.id}`,
                label: view.name,
                to: accountScopedRoute(
                  'contacts_dashboard_segments_index',
                  { segmentId: view.id },
                  { page: 1 }
                ),
                activeOn: [
                  'contacts_dashboard_segments_index',
                  'contacts_edit_segment',
                ],
              })),
            },
            {
              name: 'Tagged With',
              icon: 'i-lucide-tag',
              label: t('SIDEBAR.TAGGED_WITH'),
              collapsible: true,
              showTreeLine: true,
              children: labels.value.map(label => ({
                name: `${label.title}-${label.id}`,
                label: label.title,
                icon: h('span', {
                  class: `size-[8px] rounded-sm`,
                  style: { backgroundColor: label.color },
                }),
                to: accountScopedRoute(
                  'contacts_dashboard_labels_index',
                  { label: label.title },
                  { page: 1, search: undefined }
                ),
                activeOn: [
                  'contacts_dashboard_labels_index',
                  'contacts_edit_label',
                ],
              })),
            },
          ],
        },
      ],
    },
    {
      // Um card por relatorio dentro da pagina (ReportsHub.vue), em vez de uma
      // lista comprida aqui no menu - inclui a Avaliacao Mensal, que antes
      // era um item separado.
      name: 'Reports',
      label: t('SIDEBAR.REPORTS'),
      icon: 'i-lucide-chart-spline',
      to: accountScopedRoute('reports_hub'),
      activeOn: [
        'reports_hub',
        'account_overview_reports',
        'helpdesk_overview_reports',
        'conversation_reports',
        'agent_reports_index',
        'agent_reports_show',
        'label_reports_index',
        'inbox_reports_index',
        'inbox_reports_show',
        'team_reports_index',
        'team_reports_show',
        'ticket_reports',
        'csat_reports',
        'sla_reports',
        'bot_reports',
        'mood_checkins_index',
        'monthly_satisfaction_surveys_index',
      ],
    },
    {
      name: 'Portals',
      label: t('SIDEBAR.HELP_CENTER.TITLE'),
      icon: 'i-lucide-library-big',
      children: [
        {
          name: 'Articles',
          label: t('SIDEBAR.HELP_CENTER.ARTICLES'),
          activeOn: [
            'portals_articles_index',
            'portals_articles_new',
            'portals_articles_edit',
          ],
          to: accountScopedRoute('portals_index', {
            navigationPath: 'portals_articles_index',
          }),
        },
        {
          name: 'Categories',
          label: t('SIDEBAR.HELP_CENTER.CATEGORIES'),
          activeOn: [
            'portals_categories_index',
            'portals_categories_articles_index',
            'portals_categories_articles_edit',
          ],
          to: accountScopedRoute('portals_index', {
            navigationPath: 'portals_categories_index',
          }),
        },
        {
          name: 'Locales',
          label: t('SIDEBAR.HELP_CENTER.LOCALES'),
          activeOn: ['portals_locales_index'],
          to: accountScopedRoute('portals_index', {
            navigationPath: 'portals_locales_index',
          }),
        },
        {
          name: 'Settings',
          label: t('SIDEBAR.HELP_CENTER.SETTINGS'),
          activeOn: ['portals_settings_index'],
          to: accountScopedRoute('portals_index', {
            navigationPath: 'portals_settings_index',
          }),
        },
      ],
    },
    {
      // Pedido da Ingrid, 2026-11-10: item proprio no menu (nao mais dentro
      // de Configuracoes), visivel pra qualquer um - sem permissao nenhuma
      // associada, igual aos demais itens de topo sem `activeOn`/rota interna.
      name: 'Auto Updater',
      label: t('SIDEBAR.AUTO_UPDATER'),
      icon: 'i-lucide-download',
      href: 'https://arquivos.duesoft.com.br/Dashboard',
    },
    {
      name: 'Settings',
      label: t('SIDEBAR.SETTINGS'),
      icon: 'i-lucide-bolt',
      children: [
        // {
        //   name: 'Settings Captain',
        //   label: t('SIDEBAR.CAPTAIN_AI'),
        //   icon: 'i-woot-captain',
        //   to: accountScopedRoute('captain_settings_index'),
        // },
        {
          name: 'Settings Agents',
          label: t('SIDEBAR.AGENTS'),
          icon: 'i-lucide-square-user',
          to: accountScopedRoute('agent_list'),
        },
        {
          name: 'Settings Agent Niches',
          label: t('SIDEBAR.AGENT_NICHES'),
          icon: 'i-lucide-tags',
          activeOn: ['agent_niches'],
          to: accountScopedRoute('agent_niches'),
        },
        {
          name: 'Settings Teams',
          label: t('SIDEBAR.TEAMS'),
          icon: 'i-lucide-users',
          activeOn: [
            'settings_teams_list',
            'settings_teams_new',
            'settings_teams_finish',
            'settings_teams_add_agents',
            'settings_teams_show',
            'settings_teams_edit',
            'settings_teams_edit_members',
            'settings_teams_edit_finish',
          ],
          to: accountScopedRoute('settings_teams_list'),
        },
        {
          name: 'Settings Queues',
          label: t('SIDEBAR.QUEUES'),
          icon: 'i-lucide-list-tree',
          activeOn: ['settings_queues_list'],
          to: accountScopedRoute('settings_queues_list'),
        },
        {
          name: 'Settings Suggestions',
          label: t('SIDEBAR.SUGGESTIONS_SETTINGS'),
          icon: 'i-lucide-lightbulb',
          activeOn: ['suggestion_columns_list'],
          to: accountScopedRoute('suggestion_columns_list'),
        },
        {
          name: 'Settings Tickets',
          label: t('SIDEBAR.TICKET_SETTINGS'),
          icon: 'i-lucide-kanban-square',
          activeOn: ['ticket_settings_wrapper'],
          collapsible: true,
          showTreeLine: true,
          asMenuItem: true,
          children: [
            {
              name: 'Settings Ticket Stages',
              label: t('SIDEBAR.TICKET_STAGES'),
              activeOn: ['ticket_stages_list'],
              to: accountScopedRoute('ticket_stages_list'),
            },
            {
              name: 'Settings Ticket Catalog',
              label: t('SIDEBAR.TICKET_CATALOG'),
              activeOn: ['ticket_catalog_list'],
              to: accountScopedRoute('ticket_catalog_list'),
            },
            {
              name: 'Settings Ticket Priorities',
              label: t('SIDEBAR.TICKET_PRIORITIES'),
              activeOn: ['ticket_priorities_list'],
              to: accountScopedRoute('ticket_priorities_list'),
            },
            {
              name: 'Settings Ticket Categories',
              label: t('SIDEBAR.TICKET_CATEGORIES'),
              activeOn: ['ticket_categories_list'],
              to: accountScopedRoute('ticket_categories_list'),
            },
            {
              name: 'Settings Ticket Complexity',
              label: t('SIDEBAR.TICKET_COMPLEXITY'),
              activeOn: ['ticket_complexity_list'],
              to: accountScopedRoute('ticket_complexity_list'),
            },
            {
              name: 'Settings Ticket Customer Notices',
              label: t('SIDEBAR.TICKET_CUSTOMER_NOTICES'),
              activeOn: ['ticket_customer_notices'],
              to: accountScopedRoute('ticket_customer_notices'),
            },
            {
              name: 'Settings Ticket Automation',
              label: t('SIDEBAR.TICKET_AUTOMATION'),
              activeOn: ['ticket_automation_settings'],
              to: accountScopedRoute('ticket_automation_settings'),
            },
            {
              name: 'Settings Ticket Distribution',
              label: t('SIDEBAR.TICKET_DISTRIBUTION'),
              activeOn: ['ticket_distribution_settings'],
              to: accountScopedRoute('ticket_distribution_settings'),
            },
            {
              name: 'Settings Ticket Attendance Schedule',
              label: t('SIDEBAR.TICKET_ATTENDANCE_SCHEDULE'),
              activeOn: ['ticket_attendance_schedule_settings'],
              to: accountScopedRoute('ticket_attendance_schedule_settings'),
            },
            {
              name: 'Settings Ticket Import',
              label: t('SIDEBAR.TICKET_IMPORT'),
              activeOn: ['ticket_import_settings'],
              to: accountScopedRoute('ticket_import_settings'),
            },
            {
              name: 'Settings Ticket API Key',
              label: t('SIDEBAR.TICKET_API_KEY'),
              activeOn: ['ticket_api_key_settings'],
              to: accountScopedRoute('ticket_api_key_settings'),
            },
          ],
        },
        {
          name: 'Settings Projects',
          label: t('SIDEBAR.PROJECT_SETTINGS'),
          icon: 'i-lucide-layers',
          activeOn: ['project_settings_wrapper'],
          collapsible: true,
          showTreeLine: true,
          asMenuItem: true,
          children: [
            {
              name: 'Settings Project Modules',
              label: t('SIDEBAR.PROJECT_MODULES'),
              activeOn: ['project_modules_list'],
              to: accountScopedRoute('project_modules_list'),
            },
            {
              name: 'Settings Project Tasks',
              label: t('SIDEBAR.PROJECT_TASKS'),
              activeOn: ['project_tasks_list'],
              to: accountScopedRoute('project_tasks_list'),
            },
            {
              name: 'Settings Checklists',
              label: t('SIDEBAR.CHECKLISTS'),
              activeOn: ['project_checklists_list'],
              to: accountScopedRoute('project_checklists_list'),
            },
          ],
        },
        {
          name: 'Settings Forms',
          label: t('SIDEBAR.FORM_SETTINGS'),
          icon: 'i-lucide-file-text',
          activeOn: ['forms_list', 'forms_new', 'forms_edit'],
          collapsible: true,
          showTreeLine: true,
          asMenuItem: true,
          children: [
            {
              name: 'Settings Forms List',
              label: t('SIDEBAR.FORMS_LIST'),
              activeOn: ['forms_list', 'forms_new', 'forms_edit'],
              to: accountScopedRoute('forms_list'),
            },
          ],
        },
        {
          name: 'Settings Inboxes',
          label: t('SIDEBAR.INBOXES'),
          icon: 'i-lucide-inbox',
          activeOn: [
            'settings_inbox_list',
            'settings_inbox_show',
            'settings_inbox_new',
            'settings_inbox_finish',
            'settings_inboxes_page_channel',
            'settings_inboxes_add_agents',
          ],
          to: accountScopedRoute('settings_inbox_list'),
        },
        {
          name: 'Settings Client Tutorials',
          label: t('SIDEBAR.CLIENT_TUTORIALS'),
          icon: 'i-lucide-circle-play',
          activeOn: ['client_tutorials_settings'],
          to: accountScopedRoute('client_tutorials_settings'),
        },
        {
          name: 'Settings Client Announcements',
          label: t('SIDEBAR.CLIENT_ANNOUNCEMENTS'),
          icon: 'i-lucide-megaphone',
          activeOn: ['client_announcements_settings'],
          to: accountScopedRoute('client_announcements_settings'),
        },
        {
          name: 'Settings Conversation Panel',
          label: t('SIDEBAR.CONVERSATION_PANEL_SETTINGS'),
          icon: 'i-lucide-gauge',
          activeOn: ['conversation_panel_settings'],
          to: accountScopedRoute('conversation_panel_settings'),
        },
        {
          name: 'Settings Templates',
          label: t('SIDEBAR.WHATSAPP_TEMPLATES'),
          icon: 'i-lucide-layout-template',
          to: accountScopedRoute('settings_templates'),
        },
        {
          name: 'Settings Labels',
          label: t('SIDEBAR.LABELS'),
          icon: 'i-lucide-tags',
          to: accountScopedRoute('labels_list'),
        },
        {
          name: 'Settings Products',
          label: t('SIDEBAR.PRODUCTS'),
          icon: 'i-lucide-package',
          to: accountScopedRoute('products_list'),
        },
        {
          name: 'Settings Product Groups',
          label: t('SIDEBAR.PRODUCT_GROUPS'),
          icon: 'i-lucide-boxes',
          to: accountScopedRoute('product_groups_list'),
        },
        {
          name: 'Settings Automation',
          label: t('SIDEBAR.AUTOMATION'),
          icon: 'i-lucide-repeat',
          to: accountScopedRoute('automation_list'),
        },
        {
          // Robos (inclui o Agente de atendimento). A rota ja exige o recurso
          // `agent_bots` e permissao de administrador.
          name: 'Settings Agent Bots',
          label: t('SIDEBAR.AGENT_BOTS'),
          icon: 'i-lucide-bot',
          activeOn: ['agent_bots'],
          to: accountScopedRoute('agent_bots'),
        },
        {
          name: 'Settings Canned Responses',
          label: t('SIDEBAR.CANNED_RESPONSES'),
          icon: 'i-lucide-message-square-quote',
          to: accountScopedRoute('canned_list'),
        },
        {
          name: 'Settings Integrations',
          label: t('SIDEBAR.INTEGRATIONS'),
          icon: 'i-lucide-blocks',
          to: accountScopedRoute('settings_applications'),
        },
        ...(hasDataImport.value
          ? [
              {
                name: 'Settings Data',
                label: t('SIDEBAR.DATA'),
                icon: 'i-lucide-database',
                to: accountScopedRoute('settings_data_imports'),
              },
            ]
          : []),
        {
          name: 'Settings Audit Logs',
          label: t('SIDEBAR.AUDIT_LOGS'),
          icon: 'i-lucide-briefcase',
          to: accountScopedRoute('auditlogs_list'),
        },
        {
          name: 'Settings Custom Roles',
          label: t('SIDEBAR.CUSTOM_ROLES'),
          icon: 'i-lucide-shield-plus',
          to: accountScopedRoute('custom_roles_list'),
        },
        {
          name: 'Settings Sla',
          label: t('SIDEBAR.SLA'),
          icon: 'i-lucide-clock-alert',
          to: accountScopedRoute('sla_list'),
        },
        {
          name: 'Conversation Workflow',
          label: t('SIDEBAR.CONVERSATION_WORKFLOW'),
          icon: 'i-lucide-workflow',
          to: accountScopedRoute('conversation_workflow_index'),
        },
        {
          name: 'Settings Security',
          label: t('SIDEBAR.SECURITY'),
          icon: 'i-lucide-shield',
          to: accountScopedRoute('security_settings_index'),
        },
        {
          name: 'Settings Billing',
          label: t('SIDEBAR.BILLING'),
          icon: 'i-lucide-credit-card',
          to: accountScopedRoute('billing_settings_index'),
        },
        {
          name: 'Captain',
          icon: 'i-woot-captain',
          label: t('SIDEBAR.CAPTAIN'),
          activeOn: ['captain_assistants_create_index'],
          // Opens on click, or on its own routes - not just because
          // Configuracoes was opened.
          collapsible: true,
          startCollapsed: true,
          showTreeLine: true,
          asMenuItem: true,
          children: [
            {
              name: 'Overview',
              label: t('SIDEBAR.CAPTAIN_OVERVIEW'),
              activeOn: ['captain_assistants_overview_index'],
              to: accountScopedRoute('captain_assistants_index', {
                navigationPath: 'captain_assistants_overview_index',
              }),
            },
            {
              name: 'FAQs',
              label: t('SIDEBAR.CAPTAIN_RESPONSES'),
              activeOn: [
                'captain_assistants_responses_index',
                'captain_assistants_faq_suggestions',
              ],
              to: accountScopedRoute('captain_assistants_index', {
                navigationPath: 'captain_assistants_responses_index',
              }),
            },
            {
              name: 'Documents',
              label: t('SIDEBAR.CAPTAIN_DOCUMENTS'),
              activeOn: ['captain_assistants_documents_index'],
              to: accountScopedRoute('captain_assistants_index', {
                navigationPath: 'captain_assistants_documents_index',
              }),
            },
            {
              name: 'Scenarios',
              label: t('SIDEBAR.CAPTAIN_SCENARIOS'),
              activeOn: ['captain_assistants_scenarios_index'],
              to: accountScopedRoute('captain_assistants_index', {
                navigationPath: 'captain_assistants_scenarios_index',
              }),
            },
            {
              name: 'Playground',
              label: t('SIDEBAR.CAPTAIN_PLAYGROUND'),
              activeOn: ['captain_assistants_playground_index'],
              to: accountScopedRoute('captain_assistants_index', {
                navigationPath: 'captain_assistants_playground_index',
              }),
            },
            {
              name: 'Inboxes',
              label: t('SIDEBAR.CAPTAIN_INBOXES'),
              activeOn: ['captain_assistants_inboxes_index'],
              to: accountScopedRoute('captain_assistants_index', {
                navigationPath: 'captain_assistants_inboxes_index',
              }),
            },
            {
              name: 'Tools',
              label: t('SIDEBAR.CAPTAIN_TOOLS'),
              activeOn: ['captain_tools_index'],
              to: accountScopedRoute('captain_assistants_index', {
                navigationPath: 'captain_tools_index',
              }),
            },
            {
              name: 'Settings',
              label: t('SIDEBAR.CAPTAIN_SETTINGS'),
              activeOn: [
                'captain_assistants_settings_index',
                'captain_assistants_settings_system_index',
                'captain_assistants_settings_audience_index',
                'captain_assistants_settings_schedule_index',
                'captain_assistants_guidelines_index',
                'captain_assistants_guardrails_index',
              ],
              to: accountScopedRoute('captain_assistants_index', {
                navigationPath: 'captain_assistants_settings_index',
              }),
            },
          ],
        },
        {
          name: 'Campaigns',
          label: t('SIDEBAR.CAMPAIGNS'),
          icon: 'i-lucide-megaphone',
          collapsible: true,
          startCollapsed: true,
          showTreeLine: true,
          asMenuItem: true,
          children: [
            /* {
              name: 'Live chat',
              label: t('SIDEBAR.LIVE_CHAT'),
              to: accountScopedRoute('campaigns_livechat_index'),
            }, */
            {
              name: 'SMS',
              label: t('SIDEBAR.SMS'),
              to: accountScopedRoute('campaigns_sms_index'),
            },
            {
              name: 'WhatsApp',
              label: t('SIDEBAR.WHATSAPP'),
              to: accountScopedRoute('campaigns_whatsapp_index'),
            },
          ],
        },
      ],
    },
  ];
});

// A barra de abas do sistema não mantém uma lista própria de telas: o que está
// neste menu é o que pode virar aba (nome, ícone e rotas já estão aqui).
// Favoritos no topo. So muda a ordem do que ja foi montado (permissao e feature
// flag continuam valendo), e o catalogo das abas abaixo usa a lista original.
const { favorites } = useSidebarFavorites();
const orderedMenuItems = computed(() =>
  orderMenuItems(menuItems.value, favorites.value)
);

// Os relatorios nao sao itens do menu, mas cada um tem a propria aba. Vem antes para o
// detalhe (ex.: um agente) ficar na aba do relatorio, e nao na de "Relatorios".
watch(
  menuItems,
  items =>
    setPageCatalog(
      flattenMenu([...reportTabItems(t, accountScopedRoute), ...items])
    ),
  { immediate: true }
);
</script>

<template>
  <aside
    v-on-click-outside="[
      closeMobileSidebar,
      {
        ignore: [
          '#mobile-sidebar-launcher',
          '[data-popover-content]',
          '[data-popover-backdrop]',
        ],
      },
    ]"
    class="bg-n-background flex flex-col text-sm pb-px fixed top-0 ltr:left-0 rtl:right-0 h-full z-40 w-[200px] md:w-auto md:relative md:flex-shrink-0 md:ltr:translate-x-0 md:rtl:translate-x-0 ltr:border-r rtl:border-l border-n-weak"
    :class="[
      {
        'shadow-lg md:shadow-none': isMobileSidebarOpen,
        'ltr:-translate-x-full rtl:translate-x-full': !isMobileSidebarOpen,
        'transition-transform duration-200 ease-out md:transition-[width]':
          !isResizing,
      },
    ]"
    :style="isMobile ? undefined : { width: `${sidebarWidth}px` }"
  >
    <section
      class="grid"
      :class="isEffectivelyCollapsed ? 'mt-3 mb-6 gap-4' : 'mt-1 mb-4 gap-2'"
    >
      <div
        class="flex gap-2 items-center min-w-0"
        :class="{
          'justify-center px-1': isEffectivelyCollapsed,
          'px-2': !isEffectivelyCollapsed,
        }"
      >
        <template v-if="isEffectivelyCollapsed">
          <div class="flex flex-col items-center gap-2">
            <button
              type="button"
              class="hidden md:grid flex-shrink-0 place-content-center size-7 rounded-md text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12"
              :title="t('SIDEBAR.EXPAND_MENU')"
              :aria-label="t('SIDEBAR.EXPAND_MENU')"
              data-test="sidebar-toggle"
              @click="toggleSidebar"
            >
              <Icon icon="i-lucide-panel-left-open" class="size-4" />
            </button>
            <SidebarAccountSwitcher
              is-collapsed
              @show-create-account-modal="emit('showCreateAccountModal')"
            />
          </div>
        </template>
        <template v-else>
          <div class="grid flex-shrink-0 place-content-center size-8">
            <Logo class="size-6" />
          </div>
          <div class="flex-shrink-0 w-px h-5 bg-n-strong" />
          <SidebarAccountSwitcher
            class="flex-grow -mx-1 min-w-0"
            @show-create-account-modal="emit('showCreateAccountModal')"
          />
          <button
            type="button"
            class="hidden md:grid flex-shrink-0 place-content-center size-7 rounded-md text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12"
            :title="t('SIDEBAR.COLLAPSE_MENU')"
            :aria-label="t('SIDEBAR.COLLAPSE_MENU')"
            data-test="sidebar-toggle"
            @click="toggleSidebar"
          >
            <Icon icon="i-lucide-panel-left-close" class="size-4" />
          </button>
        </template>
      </div>
      <div
        class="flex gap-2"
        :class="isEffectivelyCollapsed ? 'flex-col items-center' : 'px-2'"
      >
        <!-- Busca de chamado pelo número: digita e abre. Ver
             SidebarTicketSearch.vue. -->
        <SidebarTicketSearch :is-collapsed="isEffectivelyCollapsed" />
        <!-- "Nova conversa" ou "Novo ticket". Ver SidebarComposeMenu.vue. -->
        <SidebarComposeMenu :is-collapsed="isEffectivelyCollapsed" />
      </div>
    </section>
    <nav
      class="grid overflow-y-scroll flex-grow gap-2 pb-5 no-scrollbar min-w-0"
      :class="isEffectivelyCollapsed ? 'px-1' : 'px-2'"
    >
      <ul
        class="flex flex-col gap-1 m-0 list-none min-w-0"
        :class="{ 'items-center': isEffectivelyCollapsed }"
      >
        <SidebarGroup
          v-for="item in orderedMenuItems"
          :key="item.name"
          v-bind="item"
          favoritable
        />
      </ul>
    </nav>
    <section
      class="flex relative flex-col flex-shrink-0 gap-1 justify-between items-center"
    >
      <div
        class="pointer-events-none absolute inset-x-0 -top-[1.938rem] h-8 bg-gradient-to-t from-n-background to-transparent"
      />
      <SidebarChangelogCard
        v-if="
          isOnChatwootCloud &&
          !isACustomBrandedInstance &&
          !isEffectivelyCollapsed
        "
      />
      <SidebarChangelogButton
        v-if="
          isOnChatwootCloud &&
          !isACustomBrandedInstance &&
          isEffectivelyCollapsed
        "
      />
      <div
        class="px-1 py-1.5 flex-shrink-0 flex w-full z-50 gap-2 items-center border-t border-n-weak shadow-[0px_-2px_4px_0px_rgba(27,28,29,0.02)]"
        :class="isEffectivelyCollapsed ? 'justify-center' : 'justify-between'"
      >
        <SidebarProfileMenu
          :is-collapsed="isEffectivelyCollapsed"
          @open-key-shortcut-modal="emit('openKeyShortcutModal')"
        />
      </div>
    </section>
    <!-- Resize Handle (desktop only) -->
    <div
      class="hidden md:block absolute top-0 h-full w-1 cursor-col-resize z-40 ltr:right-0 rtl:left-0 group"
      @mousedown="onResizeStart"
      @touchstart="onResizeStart"
      @dblclick="onResizeHandleDoubleClick"
    >
      <div
        class="absolute top-0 h-full w-px ltr:right-0 rtl:left-0 bg-transparent group-hover:bg-n-brand transition-colors"
        :class="{ 'bg-n-brand': isResizing }"
      />
    </div>
  </aside>
</template>
