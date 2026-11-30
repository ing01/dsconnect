import ConversationApi from '../../api/inbox/conversation';
import types from '../mutation-types';

// O badge de "Conversas"/"Todas as conversas" na barra lateral: o total de
// conversas ABERTAS NA FILA (aguardando um agente assumir) na conta inteira
// - sem filtro de inbox/label/time (`meta` sem inbox_id ja' varre todas as
// inboxes que o usuario enxerga, do jeito que ConversationFinder#set_up
// resolve o escopo). `queue_count` e' o mesmo campo que a aba "Na fila" da
// tela de Conversas usa, so' que aqui sem recorte de inbox/label/time.
//
// A mesma busca traz a fila de cada time (`queue_count_by_team`), o numero ao
// lado de cada time no menu.
//
// Modulo separado de `conversationUnreadCounts` de proposito: aquele e'
// usado tambem pelos badges por inbox/label/time (nao-lidas), que nao mudam
// aqui - misturar os dois estados no mesmo modulo faria uma busca
// sobrescrever o resultado da outra.
export const state = {
  queueCount: 0,
  queueCountByTeam: {},
};

export const getters = {
  getQueueCount($state) {
    return $state.queueCount;
  },
  getTeamQueueCount: $state => teamId => $state.queueCountByTeam[teamId] || 0,
};

export const actions = {
  get: async ({ commit }) => {
    try {
      const {
        data: { meta },
      } = await ConversationApi.meta({ status: 'open', byTeam: true });
      commit(types.SET_CONVERSATION_QUEUE_COUNT, {
        total: meta?.queue_count,
        byTeam: meta?.queue_count_by_team,
      });
    } catch (error) {
      // Ignora - o badge so' fica sem numero, nao impede o resto da barra.
    }
  },
};

export const mutations = {
  [types.SET_CONVERSATION_QUEUE_COUNT]($state, { total, byTeam }) {
    $state.queueCount = Number(total) || 0;
    $state.queueCountByTeam = byTeam || {};
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
