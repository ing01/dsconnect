<script setup>
import {
  ref,
  unref,
  provide,
  computed,
  watch,
  onMounted,
  onBeforeUnmount,
} from 'vue';
import { useStore } from 'vuex';
import { useRoute, useRouter } from 'vue-router';
import {
  useMapGetter,
  useFunctionGetter,
} from 'dashboard/composables/store.js';

import ChatListHeader from './ChatListHeader.vue';
import ConversationList from './ConversationList.vue';
import ConversationFilter from 'next/filter/ConversationFilter.vue';
import SaveCustomView from 'next/filter/SaveCustomView.vue';
import ChatTypeTabs from './widgets/ChatTypeTabs.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import DeleteCustomViews from 'dashboard/routes/dashboard/customviews/DeleteCustomViews.vue';
import ConversationBulkActions from './widgets/conversation/conversationBulkActions/Index.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';
import ConversationResolveAttributesModal from 'dashboard/components-next/ConversationWorkflow/ConversationResolveAttributesModal.vue';

import { useUISettings } from 'dashboard/composables/useUISettings';
import { useAlert } from 'dashboard/composables';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useBulkActions } from 'dashboard/composables/chatlist/useBulkActions';
import ConversationDistributionAPI from 'dashboard/api/conversationDistribution';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import { useFilter } from 'shared/composables/useFilter';
import { useTrack } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import {
  statusErrorMessage,
  watchTeamChange,
} from 'dashboard/helper/conversationList';
import {
  useCamelCase,
  useSnakeCase,
} from 'dashboard/composables/useTransformKeys';
import { useEmitter } from 'dashboard/composables/emitter';
import { useConversationRequiredAttributes } from 'dashboard/composables/useConversationRequiredAttributes';

import { emitter } from 'shared/helpers/mitt';

import wootConstants from 'dashboard/constants/globals';
import advancedFilterOptions from './widgets/conversation/advancedFilterItems';
import filterQueryGenerator from '../helper/filterQueryGenerator.js';
import languages from 'dashboard/components/widgets/conversation/advancedFilterItems/languages';
import countries from 'shared/constants/countries';
import { generateValuesForEditCustomViews } from 'dashboard/helper/customViewsHelper';
import {
  conversationListPageURL,
  conversationUrl,
  frontendURL,
} from '../helper/URLHelper';
import QueuesAPI from 'dashboard/api/queues';
import ConversationApi from 'dashboard/api/inbox/conversation';
import {
  isOnMentionsView,
  isOnParticipatingView,
  isOnUnattendedView,
} from '../store/modules/conversations/helpers/actionHelpers';
import {
  getUserPermissions,
  filterItemsByPermission,
} from 'dashboard/helper/permissionsHelper.js';
import { matchesFilters } from '../store/modules/conversations/helpers/filterHelpers';
import { CONVERSATION_EVENTS } from '../helper/AnalyticsHelper/events';
import { ASSIGNEE_TYPE_TAB_PERMISSIONS } from 'dashboard/constants/permissions.js';

const props = defineProps({
  conversationInbox: { type: [String, Number], default: 0 },
  teamId: { type: [String, Number], default: 0 },
  label: { type: String, default: '' },
  conversationType: { type: String, default: '' },
  foldersId: { type: [String, Number], default: 0 },
  // "Lente" fixa por tipo de canal (ex: 'Channel::Email'), pra telas como
  // Emails que mostram so as conversas das caixas daquele tipo. Reaproveita
  // o mesmo mecanismo de Pastas (activeFolder/hasActiveFolders) com uma
  // pasta sintetica em vez de uma CustomView salva - ver channelTypeFolder.
  channelType: { type: String, default: '' },
  showConversationList: { default: true, type: Boolean },
  isOnExpandedLayout: { default: false, type: Boolean },
});

const emit = defineEmits(['conversationLoad']);
const { uiSettings } = useUISettings();
const { t } = useI18n();
const router = useRouter();
const route = useRoute();
const store = useStore();
const { isAdmin } = useAdmin();

const resolveAttributesModalRef = ref(null);
const distributionResultDialogRef = ref(null);
const isDistributingConversations = ref(false);
const distributionResult = ref(null);

const activeAssigneeTab = ref(wootConstants.ASSIGNEE_TYPE.ME);
const onlyUnassigned = ref(false);
const isClaimingNextInQueue = ref(false);
const activeStatus = ref(wootConstants.STATUS_TYPE.OPEN);
// Busca rapida por nome ou empresa na listagem - filtra so' o que ja' esta'
// carregado na tela, sem bater no backend (pedido da Ingrid, 2026-11-10).
const searchQuery = ref('');
// Filtro rapido por periodo (dia especifico, com os dois campos iguais, ou
// um intervalo) - mesma logica client-side da busca acima, por data de
// abertura da conversa/e-mail (pedido da Ingrid, 2026-11-11).
const dateFrom = ref('');
const dateTo = ref('');
// Filtro rapido por agente responsavel, mesma logica client-side da busca e
// da data acima (pedido da Ingrid, 2026-11-12).
const agentFilter = ref('');
// Filtro rapido por fila (varias de uma vez), mesma logica client-side.
const queueFilter = ref([]);
const activeSortBy = ref(wootConstants.SORT_BY_TYPE.LAST_ACTIVITY_AT_DESC);
const showAdvancedFilters = ref(false);
// chatsOnView is to store the chats that are currently visible on the screen,
// which mirrors the conversationList.
const chatsOnView = ref([]);
const foldersQuery = ref({});
const showAddFoldersModal = ref(false);
const showDeleteFoldersModal = ref(false);
const appliedFilter = ref([]);
const advancedFilterTypes = ref(
  advancedFilterOptions.map(filter => ({
    ...filter,
    attributeName: t(`FILTER.ATTRIBUTES.${filter.attributeI18nKey}`),
  }))
);

const currentUser = useMapGetter('getCurrentUser');
const agentsList = useMapGetter('agents/getAgents');
const queuesList = useMapGetter('queues/getQueues');
const activeQueues = computed(() =>
  (queuesList.value || []).filter(queue => queue.active !== false)
);
const chatLists = useMapGetter('getFilteredConversations');
const mineChatsList = useMapGetter('getMineChats');
const allChatList = useMapGetter('getAllStatusChats');
const queuedChatsList = useMapGetter('getQueuedChats');
const unassignedChatsList = useMapGetter('getUnAssignedChats');
const participatingChatsList = useMapGetter('getParticipatingChats');
const chatListLoading = useMapGetter('getChatListLoadingStatus');
const activeInbox = useMapGetter('getSelectedInbox');
const conversationStats = useMapGetter('conversationStats/getStats');
const appliedFilters = useMapGetter('getAppliedConversationFiltersV2');
const folders = useMapGetter('customViews/getConversationCustomViews');
const agentList = useMapGetter('agents/getAgents');
const teamsList = useMapGetter('teams/getTeams');
const inboxesList = useMapGetter('inboxes/getInboxes');
const campaigns = useMapGetter('campaigns/getAllCampaigns');
const labels = useMapGetter('labels/getLabels');
const currentAccountId = useMapGetter('getCurrentAccountId');
// We can't useFunctionGetter here since it needs to be called on setup?
const getTeamFn = useMapGetter('teams/getTeam');
const getConversationById = useMapGetter('getConversationById');

const {
  selectedConversations,
  selectedInboxes,
  selectConversation,
  deSelectConversation,
  selectAllConversations,
  resetBulkActions,
  isConversationSelected,
  onAssignAgent,
  onAssignLabels,
  onRemoveLabels,
} = useBulkActions();

const {
  initializeStatusAndAssigneeFilterToModal,
  initializeInboxTeamAndLabelFilterToModal,
} = useFilter({
  filteri18nKey: 'FILTER',
  attributeModel: 'conversation_attribute',
});

const { checkMissingAttributes } = useConversationRequiredAttributes();

// computed

const hasAppliedFilters = computed(() => {
  return appliedFilters.value.length !== 0;
});

// `inboxesList` e' um getter Vuex que devolve um array NOVO a cada leitura -
// ele recalcula (e dispara os computeds abaixo) toda vez que QUALQUER campo
// de QUALQUER inbox muda, incluindo coisas sem nada a ver com a lista de
// e-mails (status de presenca via websocket, por exemplo, que chega o tempo
// todo). Guardamos so' os ids, numa string estavel, pra comparar por
// conteudo em vez de referencia.
const channelTypeInboxIds = computed(() => {
  if (!props.channelType) return [];
  return inboxesList.value
    .filter(ibx => ibx.channel_type === props.channelType)
    .map(ibx => ibx.id);
});
const channelTypeInboxIdsKey = computed(() =>
  channelTypeInboxIds.value.join(',')
);

// Mesmo formato que filterQueryGenerator produz pra uma CustomView de
// verdade (ver helper/filterQueryGenerator.js), so que montado na hora em
// vez de vir salvo no banco - permite reaproveitar fetchSavedFilteredConversations
// sem precisar criar uma Pasta real pra cada tipo de canal.
//
// Guardado numa ref (nao e' so' um computed comum) porque o watcher que le
// isto (`watch(activeFolder, ...)` abaixo) refaz a busca toda vez que o
// OBJETO muda de referencia - um computed que monta `{ ... }` de novo a
// cada reavaliacao dispararia a busca de novo a cada reavaliacao tambem,
// mesmo com o MESMO conteudo. Isso causava um loop de erro sem fim na aba
// de E-mails: a lista de inboxes recalculava por qualquer motivo, o filtro
// "mudava" (so' de referencia), a busca repetia, e se ela falhasse (ex.:
// nenhuma inbox de e-mail ainda carregada, filtro com `values: []`) o aviso
// de erro repetia junto, pra sempre.
const channelTypeFolder = ref(undefined);
watch(
  [() => props.channelType, channelTypeInboxIdsKey],
  ([type, idsKey]) => {
    if (!type) {
      channelTypeFolder.value = undefined;
      return;
    }
    channelTypeFolder.value = {
      id: `channel-type-${type}`,
      name: t(`CHAT_LIST.CHANNEL_TYPE_VIEWS.${type}`),
      query: {
        payload: [
          {
            attribute_key: 'inbox_id',
            filter_operator: 'equal_to',
            values: idsKey ? idsKey.split(',').map(Number) : [],
            query_operator: undefined,
          },
        ],
      },
    };
  },
  { immediate: true }
);

const activeFolder = computed(() => {
  if (channelTypeFolder.value) {
    return channelTypeFolder.value;
  }
  if (props.foldersId) {
    const activeView = folders.value.filter(
      view => view.id === Number(props.foldersId)
    );
    const [firstValue] = activeView;
    return firstValue;
  }
  return undefined;
});

const getContact = useMapGetter('contacts/getContact');
const folderContactId = useMapGetter('customViews/getActiveFolderContactId');

const activeFolderName = computed(() => {
  return activeFolder.value?.name;
});

const hasActiveFolders = computed(() => {
  return Boolean(
    activeFolder.value && (props.foldersId !== 0 || Boolean(props.channelType))
  );
});

const hasAppliedFiltersOrActiveFolders = computed(() => {
  return hasAppliedFilters.value || hasActiveFolders.value;
});

const currentUserDetails = computed(() => {
  const { id, name } = currentUser.value;
  return { id, name };
});

const userPermissions = computed(() => {
  return getUserPermissions(currentUser.value, currentAccountId.value);
});

// Contadores das abas com o filtro de fila ligado. Os da store nao conhecem o
// filtro (e sao regravados a cada pagina carregada), entao e uma contagem
// propria no servidor, so das filas marcadas.
const queueFilteredStats = ref(null);

const tabStats = computed(() =>
  queueFilter.value.length && queueFilteredStats.value
    ? queueFilteredStats.value
    : conversationStats.value
);

const assigneeTabItems = computed(() => {
  return filterItemsByPermission(
    ASSIGNEE_TYPE_TAB_PERMISSIONS,
    userPermissions.value,
    item => item.permissions
  ).map(({ key, count: countKey }) => ({
    key,
    name: t(`CHAT_LIST.ASSIGNEE_TYPE_TABS.${key}`),
    count: tabStats.value[countKey] || 0,
    // A paginacao compara com o total sem filtro, porque a lista carregada
    // do servidor tambem vem sem ele.
    unfilteredCount: conversationStats.value[countKey] || 0,
  }));
});

const showAssigneeInConversationCard = computed(() => {
  return (
    hasAppliedFiltersOrActiveFolders.value ||
    activeAssigneeTab.value === wootConstants.ASSIGNEE_TYPE.ALL
  );
});

// "Sem agente" so' vale dentro da aba Todos; busca/paginacao usam o tipo
// 'unassigned' da API para nao depender das paginas ja carregadas.
const fetchAssigneeType = computed(() =>
  onlyUnassigned.value &&
  activeAssigneeTab.value === wootConstants.ASSIGNEE_TYPE.ALL
    ? wootConstants.ASSIGNEE_TYPE.UNASSIGNED
    : activeAssigneeTab.value
);

const currentPageFilterKey = computed(() => {
  return hasAppliedFiltersOrActiveFolders.value
    ? 'appliedFilters'
    : fetchAssigneeType.value;
});

const inbox = useFunctionGetter('inboxes/getInbox', activeInbox);
const currentPage = useFunctionGetter(
  'conversationPage/getCurrentPageFilter',
  fetchAssigneeType
);
const currentFiltersPage = useFunctionGetter(
  'conversationPage/getCurrentPageFilter',
  currentPageFilterKey
);
const hasCurrentPageEndReached = useFunctionGetter(
  'conversationPage/getHasEndReached',
  currentPageFilterKey
);

const conversationCustomAttributes = useFunctionGetter(
  'attributes/getAttributesByModel',
  'conversation_attribute'
);

const activeAssigneeTabCount = computed(() => {
  const count = assigneeTabItems.value.find(
    item => item.key === activeAssigneeTab.value
  ).unfilteredCount;
  return count;
});

const conversationListPagination = computed(() => {
  const conversationsPerPage = 25;
  const hasChatsOnView =
    chatsOnView.value &&
    Array.isArray(chatsOnView.value) &&
    !chatsOnView.value.length;
  const isNoFiltersOrFoldersAndChatListNotEmpty =
    !hasAppliedFiltersOrActiveFolders.value && hasChatsOnView;
  const isUnderPerPage =
    chatsOnView.value.length < conversationsPerPage &&
    activeAssigneeTabCount.value < conversationsPerPage &&
    activeAssigneeTabCount.value > chatsOnView.value.length;

  if (isNoFiltersOrFoldersAndChatListNotEmpty && isUnderPerPage) {
    return 1;
  }

  return currentPage.value + 1;
});

const conversationFilters = computed(() => {
  return {
    inboxId: props.conversationInbox ? props.conversationInbox : undefined,
    assigneeType: fetchAssigneeType.value,
    status: activeStatus.value,
    sortBy: activeSortBy.value,
    page: conversationListPagination.value,
    labels: props.label ? [props.label] : undefined,
    teamId: props.teamId || undefined,
    conversationType: props.conversationType || undefined,
  };
});

// Os mesmos recortes da contagem da store (caixa, status, etiqueta, time...),
// mais as filas marcadas. Sem a pagina: rolar a lista nao muda os numeros.
const queueStatsParams = computed(() => ({
  inboxId: props.conversationInbox ? props.conversationInbox : undefined,
  status: activeStatus.value,
  labels: props.label ? [props.label] : undefined,
  teamId: props.teamId || undefined,
  conversationType: props.conversationType || undefined,
  queueIds: [...queueFilter.value],
}));

let queueStatsToken = 0;
const fetchQueueFilteredStats = async () => {
  queueStatsToken += 1;
  const token = queueStatsToken;
  if (!queueFilter.value.length) {
    queueFilteredStats.value = null;
    return;
  }
  try {
    const {
      data: { meta },
    } = await ConversationApi.meta(queueStatsParams.value);
    // Resposta de um filtro anterior nao sobrescreve a do atual.
    if (token !== queueStatsToken) return;
    queueFilteredStats.value = {
      mineCount: meta.mine_count,
      unAssignedCount: meta.unassigned_count,
      allCount: meta.all_count,
      queueCount: meta.queue_count,
    };
  } catch (error) {
    // Sem a contagem filtrada as abas mostram a geral, como antes.
    if (token === queueStatsToken) queueFilteredStats.value = null;
  }
};

watch(
  () => JSON.stringify(queueStatsParams.value),
  () => fetchQueueFilteredStats()
);

// Eventos em tempo real (conversa nova, atribuida...) pedem a contagem de novo.
// Espera alguns segundos e junta varios eventos numa busca so, como a store.
let queueStatsTimer = null;
const scheduleQueueFilteredStats = () => {
  if (!queueFilter.value.length || queueStatsTimer) return;
  queueStatsTimer = setTimeout(() => {
    queueStatsTimer = null;
    fetchQueueFilteredStats();
  }, 5000);
};
onBeforeUnmount(() => clearTimeout(queueStatsTimer));

const activeTeam = computed(() => {
  if (props.teamId) {
    return getTeamFn.value(props.teamId);
  }
  return {};
});

const pageTitle = computed(() => {
  if (hasAppliedFilters.value) {
    return t('CHAT_LIST.TAB_HEADING');
  }
  if (inbox.value.name) {
    return inbox.value.name;
  }
  if (activeTeam.value.name) {
    return activeTeam.value.name;
  }
  if (props.label) {
    return `#${props.label}`;
  }
  if (props.conversationType === wootConstants.CONVERSATION_TYPE.MENTION) {
    return t('CHAT_LIST.MENTION_HEADING');
  }
  if (
    props.conversationType === wootConstants.CONVERSATION_TYPE.PARTICIPATING
  ) {
    return t('CONVERSATION_PARTICIPANTS.SIDEBAR_MENU_TITLE');
  }
  if (props.conversationType === wootConstants.CONVERSATION_TYPE.UNATTENDED) {
    return t('CHAT_LIST.UNATTENDED_HEADING');
  }
  if (hasActiveFolders.value) {
    return activeFolder.value.name;
  }
  return t('CHAT_LIST.TAB_HEADING');
});

function filterByAssigneeTab(conversations) {
  if (activeAssigneeTab.value === wootConstants.ASSIGNEE_TYPE.ME) {
    return conversations.filter(
      c => c.meta?.assignee?.id === currentUser.value?.id
    );
  }
  if (activeAssigneeTab.value === wootConstants.ASSIGNEE_TYPE.QUEUE) {
    return conversations.filter(c => !!c.queue_id);
  }
  return [...conversations];
}

function sortByUnreadStatus(conversations) {
  return [...conversations].sort((a, b) => {
    const unreadCountDiff = (b.unread_count || 0) - (a.unread_count || 0);
    if (unreadCountDiff !== 0) return unreadCountDiff;

    return (b.last_activity_at || 0) - (a.last_activity_at || 0);
  });
}

const conversationList = computed(() => {
  let localConversationList = [];

  if (!hasAppliedFiltersOrActiveFolders.value) {
    const filters = conversationFilters.value;
    if (
      props.conversationType === wootConstants.CONVERSATION_TYPE.PARTICIPATING
    ) {
      localConversationList = filterByAssigneeTab(
        participatingChatsList.value(filters)
      );
    } else if (activeAssigneeTab.value === 'me') {
      localConversationList = [...mineChatsList.value(filters)];
    } else if (activeAssigneeTab.value === 'queue') {
      localConversationList = [...queuedChatsList.value(filters)];
    } else if (onlyUnassigned.value) {
      localConversationList = [...unassignedChatsList.value(filters)];
    } else {
      localConversationList = [...allChatList.value(filters)];
    }
  } else {
    localConversationList = [...chatLists.value];
  }

  if (activeFolder.value) {
    const { payload } = activeFolder.value.query;
    localConversationList = localConversationList.filter(conversation => {
      return matchesFilters(conversation, payload);
    });
  }

  // Aba "Na fila": ordem travada em prioridade e chegada (`queuedChatsList`, criterio
  // `queue_position`) - nenhum outro criterio de ordenacao se aplica aqui,
  // nem o de nao lidas abaixo, senao a trava de atribuicao fora de ordem
  // (AssignmentsController#blocked_manual_assign?) vira so' decoracao: o
  // atendente reordenava a lista e enxergava uma conversa "antes" da que
  // realmente e' a proxima.
  if (
    !hasAppliedFiltersOrActiveFolders.value &&
    activeAssigneeTab.value !== wootConstants.ASSIGNEE_TYPE.QUEUE &&
    activeSortBy.value === wootConstants.SORT_BY_TYPE.UNREAD
  ) {
    localConversationList = sortByUnreadStatus(localConversationList);
  }

  const query = searchQuery.value.trim().toLowerCase();
  if (query) {
    localConversationList = localConversationList.filter(conversation => {
      const sender = conversation.meta?.sender || {};
      const nameMatches = (sender.name || '').toLowerCase().includes(query);
      const companyMatches = (sender.companies || []).some(company =>
        (company.name || '').toLowerCase().includes(query)
      );
      return nameMatches || companyMatches;
    });
  }

  if (agentFilter.value) {
    const agentId = Number(agentFilter.value);
    localConversationList = localConversationList.filter(
      conversation => conversation.meta?.assignee?.id === agentId
    );
  }

  if (queueFilter.value.length) {
    localConversationList = localConversationList.filter(conversation =>
      queueFilter.value.includes(conversation.queue_id)
    );
  }

  if (dateFrom.value || dateTo.value) {
    // `created_at` chega em segundos (ver _conversation.json.jbuilder); o
    // "T00:00:00"/"T23:59:59" local cobre o dia inteiro nos dois limites,
    // em vez de so' a meia-noite.
    const fromSeconds = dateFrom.value
      ? new Date(`${dateFrom.value}T00:00:00`).getTime() / 1000
      : null;
    const toSeconds = dateTo.value
      ? new Date(`${dateTo.value}T23:59:59`).getTime() / 1000
      : null;
    localConversationList = localConversationList.filter(conversation => {
      const createdAt = conversation.created_at;
      if (!createdAt) return false;
      if (fromSeconds !== null && createdAt < fromSeconds) return false;
      if (toSeconds !== null && createdAt > toSeconds) return false;
      return true;
    });
  }

  return localConversationList;
});

const showEndOfListMessage = computed(() => {
  return !!(
    conversationList.value.length &&
    hasCurrentPageEndReached.value &&
    !chatListLoading.value
  );
});

const allConversationsSelected = computed(() => {
  return (
    conversationList.value.length === selectedConversations.value.length &&
    conversationList.value.every(el =>
      selectedConversations.value.includes(el.id)
    )
  );
});

const uniqueInboxes = computed(() => {
  return [...new Set(selectedInboxes.value)];
});

// ---------------------- Methods -----------------------
function setFiltersFromUISettings() {
  const { conversations_filter_by: filterBy = {} } = uiSettings.value;
  const { status, order_by: orderBy } = filterBy;
  activeStatus.value = status || wootConstants.STATUS_TYPE.OPEN;
  activeSortBy.value = Object.values(wootConstants.SORT_BY_TYPE).includes(
    orderBy
  )
    ? orderBy
    : wootConstants.SORT_BY_TYPE.LAST_ACTIVITY_AT_DESC;
}

function emitConversationLoaded() {
  emit('conversationLoad');
}

function fetchFilteredConversations(payload) {
  payload = useSnakeCase(payload);
  let page = currentFiltersPage.value + 1;
  store
    .dispatch('fetchFilteredConversations', {
      queryData: filterQueryGenerator(payload),
      page,
    })
    .catch(() => useAlert(t('CHAT_LIST.FETCH_ERROR')))
    // emit even on failure so a deep-linked conversation still loads via
    // fetchConversationIfUnavailable
    .finally(emitConversationLoaded);

  showAdvancedFilters.value = false;
}

function fetchSavedFilteredConversations(payload) {
  // Aba de E-mails (pasta sintetica por tipo de canal): sem nenhuma caixa de
  // e-mail nao ha o que buscar, e o filtro com `values: []` so' resulta em erro.
  // A lista fica vazia, sem aviso.
  if (props.channelType && !channelTypeInboxIds.value.length) {
    emitConversationLoaded();
    return;
  }

  payload = useSnakeCase(payload);
  let page = currentFiltersPage.value + 1;
  store
    .dispatch('fetchFilteredConversations', {
      queryData: payload,
      page,
    })
    .catch(() => {
      // O e-mail ainda nao esta em funcionamento: falhar aqui deixa a lista
      // vazia em vez de repetir o aviso a cada nova tentativa da tela.
      if (props.channelType) return;
      useAlert(t('CHAT_LIST.FETCH_ERROR'));
    })
    .finally(emitConversationLoaded);
}

function onApplyFilter(payload) {
  payload = useSnakeCase(payload);
  resetBulkActions();
  foldersQuery.value = filterQueryGenerator(payload);
  store.dispatch('conversationPage/reset');
  store.dispatch('emptyAllConversations');
  fetchFilteredConversations(payload);
}

function closeAdvanceFiltersModal() {
  showAdvancedFilters.value = false;
  appliedFilter.value = [];
}

function onUpdateSavedFilter(payload, folderName) {
  const transformedPayload = useSnakeCase(payload);
  const payloadData = {
    ...unref(activeFolder),
    name: unref(folderName),
    query: filterQueryGenerator(transformedPayload),
  };
  store.dispatch('customViews/update', payloadData);
  closeAdvanceFiltersModal();
}

function onClickOpenAddFoldersModal() {
  showAddFoldersModal.value = true;
}

function onCloseAddFoldersModal() {
  showAddFoldersModal.value = false;
}

function onClickOpenDeleteFoldersModal() {
  // A "pasta" por tipo de canal (Emails) e' sintetica, nao existe como
  // CustomView no banco - nao ha o que excluir.
  if (props.channelType) return;

  showDeleteFoldersModal.value = true;
}

function onCloseDeleteFoldersModal() {
  showDeleteFoldersModal.value = false;
}

function setParamsForEditFolderModal() {
  // Here we are setting the params for edit folder modal to show the existing values.

  // For agent, team, inboxes,and campaigns we get only the id's from the query.
  // So we are mapping the id's to the actual values.

  // For labels we get the name of the label from the query.
  // If we delete the label from the label list then we will not be able to show the label name.

  // For custom attributes we get only attribute key.
  // So we are mapping it to find the input type of the attribute to show in the edit folder modal.
  return {
    agents: agentList.value,
    teams: teamsList.value,
    inboxes: inboxesList.value,
    labels: labels.value,
    campaigns: campaigns.value,
    contacts: [getContact.value(folderContactId.value)],
    languages: languages,
    countries: countries,
    priority: [
      { id: 'low', name: t('CONVERSATION.PRIORITY.OPTIONS.LOW') },
      { id: 'medium', name: t('CONVERSATION.PRIORITY.OPTIONS.MEDIUM') },
      { id: 'high', name: t('CONVERSATION.PRIORITY.OPTIONS.HIGH') },
      { id: 'urgent', name: t('CONVERSATION.PRIORITY.OPTIONS.URGENT') },
    ],
    filterTypes: advancedFilterTypes.value,
    allCustomAttributes: conversationCustomAttributes.value,
  };
}

function initializeExistingFilterToModal() {
  const statusFilter = initializeStatusAndAssigneeFilterToModal(
    activeStatus.value,
    currentUserDetails.value,
    activeAssigneeTab.value
  );
  // TODO: Remove the usage of useCamelCase after migrating useFilter to camelcase
  if (statusFilter) {
    appliedFilter.value = [...appliedFilter.value, useCamelCase(statusFilter)];
  }

  // TODO: Remove the usage of useCamelCase after migrating useFilter to camelcase
  const otherFilters = initializeInboxTeamAndLabelFilterToModal(
    props.conversationInbox,
    inbox.value,
    props.teamId,
    activeTeam.value,
    props.label
  ).map(useCamelCase);

  appliedFilter.value = [...appliedFilter.value, ...otherFilters];
}

function initializeFolderToFilterModal(newActiveFolder) {
  // Here we are setting the params for edit folder modal.
  //  To show the existing values. when we click on edit folder button.

  // Here we get the query from the active folder.
  // And we are mapping the query to the actual values.
  // To show in the edit folder modal by the help of generateValuesForEditCustomViews helper.
  const query = unref(newActiveFolder)?.query?.payload;
  if (!Array.isArray(query)) return;

  const newFilters = query.map(filter => {
    const transformed = useCamelCase(filter);
    const values = Array.isArray(transformed.values)
      ? generateValuesForEditCustomViews(
          useSnakeCase(filter),
          setParamsForEditFolderModal()
        )
      : [];

    return {
      attributeKey: transformed.attributeKey,
      attributeModel: transformed.attributeModel,
      customAttributeType: transformed.customAttributeType,
      filterOperator: transformed.filterOperator,
      queryOperator: transformed.queryOperator ?? 'and',
      values,
    };
  });

  appliedFilter.value = [...appliedFilter.value, ...newFilters];
}

function initalizeAppliedFiltersToModal() {
  appliedFilter.value = [...appliedFilters.value];
}

function onToggleAdvanceFiltersModal() {
  if (showAdvancedFilters.value === true) {
    closeAdvanceFiltersModal();
    return;
  }

  if (!hasAppliedFilters.value && !hasActiveFolders.value) {
    initializeExistingFilterToModal();
  }
  if (hasActiveFolders.value) {
    initializeFolderToFilterModal(activeFolder.value);
  }
  if (hasAppliedFilters.value) {
    initalizeAppliedFiltersToModal();
  }

  showAdvancedFilters.value = true;
}

function fetchConversations() {
  store.dispatch('updateChatListFilters', conversationFilters.value);
  store.dispatch('fetchAllConversations').then(emitConversationLoaded);
}

function resetAndFetchData() {
  appliedFilter.value = [];
  resetBulkActions();
  store.dispatch('conversationPage/reset');
  store.dispatch('emptyAllConversations');
  store.dispatch('clearConversationFilters');
  if (hasActiveFolders.value) {
    const payload = activeFolder.value.query;
    fetchSavedFilteredConversations(payload);
  }
  if (props.foldersId) {
    return;
  }
  fetchConversations();
}

function loadMoreConversations() {
  if (hasCurrentPageEndReached.value || chatListLoading.value) {
    return;
  }

  if (!hasAppliedFiltersOrActiveFolders.value) {
    fetchConversations();
  } else if (hasActiveFolders.value) {
    const payload = activeFolder.value.query;
    fetchSavedFilteredConversations(payload);
  } else if (hasAppliedFilters.value) {
    fetchFilteredConversations(appliedFilters.value);
  }
}

function updateAssigneeTab(selectedTab) {
  if (activeAssigneeTab.value !== selectedTab) {
    resetBulkActions();
    emitter.emit('clearSearchInput');
    activeAssigneeTab.value = selectedTab;
    onlyUnassigned.value = false;
    if (!currentPage.value) {
      fetchConversations();
    }
  }
}

function toggleOnlyUnassigned() {
  resetBulkActions();
  onlyUnassigned.value = !onlyUnassigned.value;
  if (!currentPage.value) {
    fetchConversations();
  }
}

function onBasicFilterChange(value, type) {
  if (type === 'status') {
    activeStatus.value = value;
  } else {
    activeSortBy.value = value;
  }
  resetAndFetchData();
}

function openLastSavedItemInFolder() {
  const lastItemOfFolder = folders.value[folders.value.length - 1];
  const lastItemId = lastItemOfFolder.id;
  router.push({
    name: 'folder_conversations',
    params: { id: lastItemId },
  });
}

function openLastItemAfterDeleteInFolder() {
  if (folders.value.length > 0) {
    openLastSavedItemInFolder();
  } else {
    router.push({ name: 'home' });
    fetchConversations();
  }
}

// "Pegar próximo da fila": sempre a mais antiga/prioritária ainda sem dono,
// nunca uma escolhida a mao - o backend (Queues#claim_next) e quem decide
// qual, com trava atomica contra dois cliques ao mesmo tempo.
async function claimNextInQueue() {
  isClaimingNextInQueue.value = true;
  try {
    const {
      data: { conversation },
    } = await QueuesAPI.claimNext();

    if (!conversation) {
      useAlert(t('CHAT_LIST.QUEUE.CLAIM_NEXT.EMPTY'));
      return;
    }

    fetchConversations();
    router.push(
      frontendURL(
        conversationUrl({
          accountId: route.params.accountId,
          id: conversation.display_id,
        })
      )
    );
  } catch (error) {
    useAlert(t('CHAT_LIST.QUEUE.CLAIM_NEXT.ERROR'));
  } finally {
    isClaimingNextInQueue.value = false;
  }
}

// Botao "Distribuir conversas", so' para administradores - forca o fluxo de
// distribuicao automatica (Fila) pra conversas que ficaram sem atendente, e
// mostra o motivo amigavel de quem nao pode receber (offline, exceçao, etc)
// - pedido da Ingrid, 2026-11-12.
async function distributeConversations() {
  isDistributingConversations.value = true;
  try {
    const { data } = await ConversationDistributionAPI.distribute();
    distributionResult.value = data;

    if (data.total === 0) {
      useAlert(t('CHAT_LIST.DISTRIBUTE.NOTHING_TO_DO'));
      return;
    }

    if (data.unassigned.length === 0) {
      useAlert(
        t('CHAT_LIST.DISTRIBUTE.SUCCESS', { count: data.assigned_count })
      );
      if (!currentPage.value) fetchConversations();
      return;
    }

    if (!currentPage.value) fetchConversations();
    distributionResultDialogRef.value?.open();
  } catch (error) {
    useAlert(parseAPIErrorResponse(error) || t('CHAT_LIST.DISTRIBUTE.ERROR'));
  } finally {
    isDistributingConversations.value = false;
  }
}

function redirectToConversationList() {
  const {
    params: { accountId, inbox_id: inboxId, label, teamId },
    name,
  } = route;

  let conversationType = '';
  if (isOnMentionsView({ route: { name } })) {
    conversationType = wootConstants.CONVERSATION_TYPE.MENTION;
  } else if (isOnParticipatingView({ route: { name } })) {
    conversationType = wootConstants.CONVERSATION_TYPE.PARTICIPATING;
  } else if (isOnUnattendedView({ route: { name } })) {
    conversationType = wootConstants.CONVERSATION_TYPE.UNATTENDED;
  }
  router.push(
    conversationListPageURL({
      accountId,
      conversationType: conversationType,
      customViewId: props.foldersId,
      inboxId,
      label,
      teamId,
    })
  );
}

async function assignPriority(priority, conversationId = null) {
  store.dispatch('setCurrentChatPriority', {
    priority,
    conversationId,
  });
  store.dispatch('assignPriority', { conversationId, priority }).then(() => {
    useTrack(CONVERSATION_EVENTS.CHANGE_PRIORITY, {
      newValue: priority,
      from: 'Context menu',
    });
    useAlert(
      t('CONVERSATION.PRIORITY.CHANGE_PRIORITY.SUCCESSFUL', {
        priority,
        conversationId,
      })
    );
  });
}

async function markAsUnread(conversationId) {
  try {
    await store.dispatch('markMessagesUnread', {
      id: conversationId,
    });
    redirectToConversationList();
  } catch (error) {
    // Ignore error
  }
}
async function markAsRead(conversationId) {
  try {
    await store.dispatch('markMessagesRead', {
      id: conversationId,
    });
  } catch (error) {
    // Ignore error
  }
}

async function onAssignTeam(team, conversationId = null) {
  try {
    await store.dispatch('assignTeam', {
      conversationId,
      teamId: team.id,
    });
    useAlert(
      t('CONVERSATION.CARD_CONTEXT_MENU.API.TEAM_ASSIGNMENT.SUCCESFUL', {
        team: team.name,
        conversationId,
      })
    );
  } catch (error) {
    useAlert(t('CONVERSATION.CARD_CONTEXT_MENU.API.TEAM_ASSIGNMENT.FAILED'));
  }
}

function toggleConversationStatus(
  conversationId,
  status,
  snoozedUntil,
  customAttributes = null
) {
  const payload = {
    conversationId,
    status,
    snoozedUntil,
  };

  if (customAttributes) {
    payload.customAttributes = customAttributes;
  }

  store
    .dispatch('toggleStatus', payload)
    .then(() => {
      useAlert(t('CONVERSATION.CHANGE_STATUS'));
    })
    .catch(error => {
      useAlert(statusErrorMessage(error, t));
    });
}

function handleResolveConversation(conversationId, status, snoozedUntil) {
  if (status !== wootConstants.STATUS_TYPE.RESOLVED) {
    toggleConversationStatus(conversationId, status, snoozedUntil);
    return;
  }

  // Check for required attributes before resolving
  const conversation = getConversationById.value(conversationId);
  const currentCustomAttributes = conversation?.custom_attributes || {};
  const { hasMissing, missing } = checkMissingAttributes(
    currentCustomAttributes
  );

  if (hasMissing) {
    // Pass conversation context through the modal's API
    const conversationContext = {
      id: conversationId,
      snoozedUntil,
    };
    resolveAttributesModalRef.value?.open(
      missing,
      currentCustomAttributes,
      conversationContext
    );
  } else {
    toggleConversationStatus(conversationId, status, snoozedUntil);
  }
}

function handleResolveWithAttributes({ attributes, context }) {
  if (context) {
    const existingConversation = getConversationById.value(context.id);
    const currentCustomAttributes =
      existingConversation?.custom_attributes || {};
    const mergedAttributes = { ...currentCustomAttributes, ...attributes };

    toggleConversationStatus(
      context.id,
      wootConstants.STATUS_TYPE.RESOLVED,
      context.snoozedUntil,
      mergedAttributes
    );
  }
}

function allSelectedConversationsStatus(status) {
  if (!selectedConversations.value.length) return false;
  return selectedConversations.value.every(item => {
    return getConversationById.value(item)?.status === status;
  });
}

function toggleSelectAll(check) {
  selectAllConversations(check, conversationList);
}

useEmitter('fetch_conversation_stats', () => {
  if (hasAppliedFiltersOrActiveFolders.value) return;
  scheduleQueueFilteredStats();
  store.dispatch('conversationStats/get', conversationFilters.value);
});

onMounted(() => {
  store.dispatch('setChatListFilters', conversationFilters.value);
  setFiltersFromUISettings();
  store.dispatch('setChatStatusFilter', activeStatus.value);
  store.dispatch('setChatSortFilter', activeSortBy.value);
  resetAndFetchData();
  if (!queuesList.value?.length) store.dispatch('queues/get');
  if (hasActiveFolders.value) {
    store.dispatch('campaigns/get');
  }
});

provide('selectConversation', selectConversation);
provide('deSelectConversation', deSelectConversation);
provide('assignAgent', onAssignAgent);
provide('assignTeam', onAssignTeam);
provide('assignLabels', onAssignLabels);
provide('removeLabels', onRemoveLabels);
provide('updateConversationStatus', handleResolveConversation);
provide('markAsUnread', markAsUnread);
provide('markAsRead', markAsRead);
provide('assignPriority', assignPriority);
provide('isConversationSelected', isConversationSelected);

watchTeamChange(
  () => props.teamId,
  activeTeam,
  () => resetAndFetchData()
);

watch(
  computed(() => props.conversationInbox),
  () => resetAndFetchData()
);
watch(
  computed(() => props.label),
  () => resetAndFetchData()
);
watch(
  computed(() => props.conversationType),
  () => resetAndFetchData()
);
watch(
  computed(() => props.channelType),
  () => resetAndFetchData()
);

watch(activeFolder, (newVal, oldVal) => {
  if (newVal !== oldVal) {
    store.dispatch('customViews/setActiveConversationFolder', newVal || null);
  }
  resetAndFetchData();
});

watch(chatLists, () => {
  chatsOnView.value = conversationList.value;
});

watch(conversationFilters, (newVal, oldVal) => {
  if (newVal !== oldVal) {
    store.dispatch('updateChatListFilters', newVal);
  }
});
</script>

<template>
  <div
    class="flex flex-col flex-shrink-0 conversations-list-wrap bg-n-surface-1 relative"
    :class="[
      { hidden: !showConversationList },
      isOnExpandedLayout ? 'basis-full' : 'w-[380px] 2xl:w-[440px]',
    ]"
  >
    <slot />
    <ChatListHeader
      v-model:search-query="searchQuery"
      v-model:date-from="dateFrom"
      v-model:date-to="dateTo"
      v-model:agent-id="agentFilter"
      v-model:queue-ids="queueFilter"
      :queues="activeQueues"
      :agents="agentsList"
      :page-title="pageTitle"
      :has-applied-filters="hasAppliedFilters"
      :has-active-folders="hasActiveFolders"
      :active-status="activeStatus"
      :is-on-expanded-layout="isOnExpandedLayout"
      :conversation-stats="conversationStats"
      :is-list-loading="chatListLoading && !conversationList.length"
      @add-folders="onClickOpenAddFoldersModal"
      @delete-folders="onClickOpenDeleteFoldersModal"
      @filters-modal="onToggleAdvanceFiltersModal"
      @reset-filters="resetAndFetchData"
      @basic-filter-change="onBasicFilterChange"
    />

    <TeleportWithDirection
      v-if="showAddFoldersModal"
      to="#saveFilterTeleportTarget"
    >
      <SaveCustomView
        v-model="appliedFilter"
        :custom-views-query="foldersQuery"
        :open-last-saved-item="openLastSavedItemInFolder"
        @close="onCloseAddFoldersModal"
      />
    </TeleportWithDirection>

    <DeleteCustomViews
      v-if="showDeleteFoldersModal"
      v-model:show="showDeleteFoldersModal"
      :active-custom-view="activeFolder"
      :custom-views-id="foldersId"
      :open-last-item-after-delete="openLastItemAfterDeleteInFolder"
      @close="onCloseDeleteFoldersModal"
    />

    <ChatTypeTabs
      v-if="!hasAppliedFiltersOrActiveFolders"
      :items="assigneeTabItems"
      :active-tab="activeAssigneeTab"
      is-compact
      @chat-tab-change="updateAssigneeTab"
    />

    <div
      v-if="
        !hasAppliedFiltersOrActiveFolders &&
        (activeAssigneeTab === wootConstants.ASSIGNEE_TYPE.ALL ||
          activeAssigneeTab === wootConstants.ASSIGNEE_TYPE.ME)
      "
      class="flex flex-wrap gap-2 px-4 py-2"
    >
      <NextButton
        v-if="activeAssigneeTab === wootConstants.ASSIGNEE_TYPE.ALL"
        size="sm"
        faded
        :blue="onlyUnassigned"
        :slate="!onlyUnassigned"
        icon="i-lucide-user-x"
        :label="$t('CHAT_LIST.ONLY_UNASSIGNED')"
        @click="toggleOnlyUnassigned"
      />
      <NextButton
        v-if="activeAssigneeTab === wootConstants.ASSIGNEE_TYPE.ALL && isAdmin"
        size="sm"
        faded
        slate
        icon="i-lucide-shuffle"
        :label="$t('CHAT_LIST.DISTRIBUTE.BUTTON')"
        :is-loading="isDistributingConversations"
        @click="distributeConversations"
      />
    </div>

    <Dialog
      ref="distributionResultDialogRef"
      :title="$t('CHAT_LIST.DISTRIBUTE.RESULT_TITLE')"
      :show-cancel-button="false"
      :show-confirm-button="false"
    >
      <div
        v-if="distributionResult"
        class="flex flex-col gap-3 max-h-[60vh] overflow-y-auto"
      >
        <p class="mb-0 text-sm text-n-slate-11">
          {{
            $t('CHAT_LIST.DISTRIBUTE.SUCCESS', {
              count: distributionResult.assigned_count,
            })
          }}
        </p>
        <div
          v-if="distributionResult.unassigned.length"
          class="flex flex-col gap-2"
        >
          <span class="text-xs font-medium text-n-slate-11">
            {{ $t('CHAT_LIST.DISTRIBUTE.UNASSIGNED_LABEL') }}
          </span>
          <div
            v-for="outcome in distributionResult.unassigned"
            :key="outcome.display_id"
            class="flex flex-col gap-1 p-2 rounded-lg bg-n-slate-2"
          >
            <span class="text-sm font-medium text-n-slate-12">
              #{{ outcome.display_id }}
            </span>
            <ul class="pl-4 m-0 list-disc">
              <li
                v-for="(agentOutcome, index) in outcome.agent_outcomes"
                :key="index"
                class="text-xs text-n-slate-11"
              >
                {{
                  $t(
                    `CHAT_LIST.DISTRIBUTE.REASON.${agentOutcome.reason_key.toUpperCase()}`,
                    {
                      name: agentOutcome.agent_name,
                      count: agentOutcome.reason_params?.count,
                    }
                  )
                }}
              </li>
            </ul>
          </div>
        </div>
      </div>
      <template #footer>
        <NextButton
          :label="$t('CHAT_LIST.DISTRIBUTE.CLOSE')"
          class="w-full"
          @click="distributionResultDialogRef?.close()"
        />
      </template>
    </Dialog>

    <div
      v-if="activeAssigneeTab === wootConstants.ASSIGNEE_TYPE.QUEUE"
      class="flex justify-end px-4 py-2"
    >
      <NextButton
        size="sm"
        faded
        blue
        icon="i-lucide-arrow-right-to-line"
        :label="$t('CHAT_LIST.QUEUE.CLAIM_NEXT.BUTTON')"
        :is-loading="isClaimingNextInQueue"
        @click="claimNextInQueue"
      />
    </div>

    <p
      v-if="!chatListLoading && !conversationList.length"
      class="flex overflow-auto justify-center items-center p-4"
    >
      {{ $t('CHAT_LIST.LIST.404') }}
    </p>
    <ConversationBulkActions
      :conversations="selectedConversations"
      :all-conversations-selected="allConversationsSelected"
      :selected-inboxes="uniqueInboxes"
      :show-open-action="allSelectedConversationsStatus('open')"
      :show-resolved-action="allSelectedConversationsStatus('resolved')"
      :show-snoozed-action="allSelectedConversationsStatus('snoozed')"
      :class="isOnExpandedLayout && 'sm:!w-[24rem] !w-full'"
      @select-all-conversations="toggleSelectAll"
    />
    <ConversationList
      :conversation-list="conversationList"
      :is-loading="chatListLoading"
      :show-end-of-list-message="showEndOfListMessage"
      :label="label"
      :team-id="teamId"
      :folders-id="foldersId"
      :conversation-type="conversationType"
      :show-assignee="showAssigneeInConversationCard"
      :is-on-expanded-layout="isOnExpandedLayout"
      @load-more="loadMoreConversations"
    />
    <TeleportWithDirection
      v-if="showAdvancedFilters"
      to="#conversationFilterTeleportTarget"
    >
      <ConversationFilter
        v-model="appliedFilter"
        :folder-name="activeFolderName"
        :is-folder-view="hasActiveFolders"
        @apply-filter="onApplyFilter"
        @update-folder="onUpdateSavedFilter"
        @close="closeAdvanceFiltersModal"
      />
    </TeleportWithDirection>
    <ConversationResolveAttributesModal
      ref="resolveAttributesModalRef"
      @submit="handleResolveWithAttributes"
    />
  </div>
</template>
