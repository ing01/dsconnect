import types from '../mutation-types';
import TeamsAPI from '../../api/teams';
import TicketColumnsAPI from '../../api/ticketColumns';
import TicketCategoriesAPI from '../../api/ticketCategories';
import TicketSlaPoliciesAPI from '../../api/ticketSlaPolicies';
import TicketsAPI from '../../api/tickets';
import SprintsAPI from '../../api/sprints';
import { moduleVersionForMove } from '../utils/moduleVersionPrompt';

// O Kanban mostra os tickets abertos e tambem os RESOLVIDOS e FECHADOS, no
// Estagio em que estiverem (mesma regra de Ticket.on_board no backend). So' o
// cancelado sai do quadro - nao e apagado, a "Busca detalhada" ainda o encontra.
const isOnBoard = ticket => ticket.status !== 'cancelled';

// Onde o ticket esta agora: o Estagio e o indice dentro dele (null se nao esta em nenhum quadro).
export const locateTicket = (boardState, ticketId) => {
  const boards = Object.values(boardState.records || {});
  for (let b = 0; b < boards.length; b += 1) {
    const columns = boards[b].ticket_columns || [];
    for (let c = 0; c < columns.length; c += 1) {
      const index = (columns[c].tickets || []).findIndex(
        ticket => ticket.id === ticketId
      );
      if (index !== -1) return { columnId: columns[c].id, index };
    }
  }
  return null;
};

// O ticket e o Estagio (com o tipo dele) como estao no quadro, para saber se o movimento pede
// o modulo e a versao.
const findInBoards = (boardState, ticketId, columnId) => {
  let ticket = null;
  let column = null;
  Object.values(boardState.records || {}).forEach(board => {
    (board.ticket_columns || []).forEach(item => {
      if (item.id === columnId) column = item;
      const found = (item.tickets || []).find(entry => entry.id === ticketId);
      if (found) ticket = found;
    });
  });
  return { ticket, column };
};

// Sem o quadro carregado (a lista do Backlog), busca o ticket so' para saber se pergunta o modulo
// e a versao. Falhando, move assim mesmo: a pergunta e' opcional.
const fetchForPrompt = async id => {
  try {
    const { data } = await TicketsAPI.show(id);
    return data;
  } catch (error) {
    return null;
  }
};

// Holds the Kanban ("board") view of a single Mesa de Servico (Team): the
// Team plus its Estagios (ticket_columns), each with the tickets currently
// sitting in it. Keyed by team_id so multiple Mesas can be cached at once.
// Team CRUD itself (name/description/members) stays in `store/modules/teams`
// - this module only owns the ticket-Kanban slice of a Team.
export const state = {
  records: {},
  // Lean Estagio lists keyed by team, for callers that need the stages without
  // the board's inlined tickets (the Ticket detail page's stage select).
  columnsByTeam: {},
  // Categories are scoped to a Mesa the same way Estagios are, and the creation
  // form needs both lists the moment a Mesa is chosen.
  categoriesByTeam: {},
  // A matriz Mesa x Prioridade e o expediente, que sao configuracao da mesma
  // Mesa que os Estagios e as Categorias - por isso vivem neste modulo.
  slaPoliciesByTeam: {},
  workingHoursByTeam: {},
  // Sprints do Modulo de Desenvolvimento - so' tem conteudo nas Mesas que
  // ligaram a flag, mas vive aqui pelo mesmo motivo que Categorias e SLA:
  // e' configuracao/estado por Mesa, igual ao resto deste modulo.
  sprintsByTeam: {},
  uiFlags: {
    isFetching: false,
    isUpdating: false,
  },
};

export const getters = {
  getUIFlags(_state) {
    return _state.uiFlags;
  },
  getBoard: _state => teamId => {
    return _state.records[teamId] || null;
  },
  getColumns: _state => teamId => {
    return _state.columnsByTeam[teamId] || [];
  },
  getSlaPolicies: _state => teamId => {
    return _state.slaPoliciesByTeam[teamId] || [];
  },
  getWorkingHours: _state => teamId => {
    return _state.workingHoursByTeam[teamId] || null;
  },
  getCategories: _state => teamId => {
    return _state.categoriesByTeam[teamId] || [];
  },
  getSprints: _state => teamId => {
    return _state.sprintsByTeam[teamId] || [];
  },
};

export const actions = {
  fetchBoard: async ({ commit }, teamId) => {
    commit(types.SET_TICKET_KANBAN_UI_FLAG, { isFetching: true });
    try {
      const response = await TeamsAPI.show(teamId);
      commit(types.SET_TICKET_KANBAN_BOARD, response.data);
      return response.data;
    } finally {
      commit(types.SET_TICKET_KANBAN_UI_FLAG, { isFetching: false });
    }
  },
  fetchColumns: async ({ commit }, teamId) => {
    if (!teamId) return [];

    const response = await TicketColumnsAPI.get(teamId);
    commit(types.SET_TICKET_COLUMNS_BY_TEAM, {
      teamId,
      columns: response.data,
    });
    return response.data;
  },
  fetchCategories: async ({ commit }, teamId) => {
    if (!teamId) return [];

    const response = await TicketCategoriesAPI.get(teamId);
    commit(types.SET_TICKET_CATEGORIES_BY_TEAM, {
      teamId,
      categories: response.data,
    });
    return response.data;
  },
  createCategory: async ({ dispatch }, { teamId, ...data }) => {
    await TicketCategoriesAPI.create(teamId, data);
    return dispatch('fetchCategories', teamId);
  },
  updateCategory: async ({ dispatch }, { teamId, categoryId, ...data }) => {
    await TicketCategoriesAPI.update(teamId, categoryId, data);
    return dispatch('fetchCategories', teamId);
  },
  deleteCategory: async ({ dispatch }, { teamId, categoryId }) => {
    await TicketCategoriesAPI.delete(teamId, categoryId);
    return dispatch('fetchCategories', teamId);
  },

  fetchSprints: async ({ commit }, teamId) => {
    if (!teamId) return [];

    const response = await SprintsAPI.get(teamId);
    commit(types.SET_SPRINTS_BY_TEAM, { teamId, sprints: response.data });
    return response.data;
  },
  createSprint: async ({ dispatch }, { teamId, ...data }) => {
    await SprintsAPI.create(teamId, data);
    return dispatch('fetchSprints', teamId);
  },
  updateSprint: async ({ dispatch }, { teamId, sprintId, ...data }) => {
    await SprintsAPI.update(teamId, sprintId, data);
    return dispatch('fetchSprints', teamId);
  },
  activateSprint: async ({ dispatch }, { teamId, sprintId }) => {
    await SprintsAPI.activate(teamId, sprintId);
    return dispatch('fetchSprints', teamId);
  },
  concludeSprint: async ({ dispatch }, { teamId, sprintId }) => {
    await SprintsAPI.conclude(teamId, sprintId);
    return dispatch('fetchSprints', teamId);
  },

  fetchSlaPolicies: async ({ commit }, teamId) => {
    if (!teamId) return;

    const response = await TicketSlaPoliciesAPI.get(teamId);
    commit(types.SET_TICKET_SLA_POLICIES_BY_TEAM, {
      teamId,
      policies: response.data.payload,
    });
  },
  // Uma prioridade sem linha na matriz simplesmente nao tem prazo; por isso
  // criar e atualizar sao acoes distintas, e apagar e como se zera um prazo.
  createSlaPolicy: async ({ dispatch }, { teamId, ...data }) => {
    await TicketSlaPoliciesAPI.create(teamId, data);
    return dispatch('fetchSlaPolicies', teamId);
  },
  updateSlaPolicy: async ({ dispatch }, { teamId, policyId, ...data }) => {
    await TicketSlaPoliciesAPI.update(teamId, policyId, data);
    return dispatch('fetchSlaPolicies', teamId);
  },
  deleteSlaPolicy: async ({ dispatch }, { teamId, policyId }) => {
    await TicketSlaPoliciesAPI.delete(teamId, policyId);
    return dispatch('fetchSlaPolicies', teamId);
  },

  fetchWorkingHours: async ({ commit }, teamId) => {
    if (!teamId) return;

    const response = await TicketSlaPoliciesAPI.getWorkingHours(teamId);
    commit(types.SET_TEAM_WORKING_HOURS, {
      teamId,
      workingHours: response.data,
    });
  },
  updateWorkingHours: async ({ commit }, { teamId, ...data }) => {
    const response = await TicketSlaPoliciesAPI.updateWorkingHours(
      teamId,
      data
    );
    commit(types.SET_TEAM_WORKING_HOURS, {
      teamId,
      workingHours: response.data,
    });
  },
  createColumn: async ({ dispatch }, { teamId, ...data }) => {
    await TicketColumnsAPI.create(teamId, data);
    await dispatch('fetchBoard', teamId);
  },
  updateColumn: async ({ dispatch }, { teamId, columnId, ...data }) => {
    await TicketColumnsAPI.update(teamId, columnId, data);
    await dispatch('fetchBoard', teamId);
    // Handing an Estagio to another Mesa leaves the destination board stale too.
    if (data.team_id && Number(data.team_id) !== Number(teamId)) {
      await dispatch('fetchBoard', Number(data.team_id));
    }
  },
  deleteColumn: async ({ dispatch }, { teamId, columnId }) => {
    await TicketColumnsAPI.delete(teamId, columnId);
    await dispatch('fetchBoard', teamId);
  },
  reorderColumns: async ({ commit }, { teamId, columnIds }) => {
    const response = await TicketColumnsAPI.reorder(teamId, columnIds);
    commit(types.SET_TICKET_KANBAN_BOARD, response.data);
  },
  // Estas cinco atualizam o quadro pelo MESMO caminho que o tempo real ja usa
  // para refletir a acao de outro agente (`UPSERT_TICKET_IN_KANBAN_BOARD`) -
  // o endpoint ja devolve o ticket com o formato completo do board (via
  // `_ticket_detail`, que comeca justamente pelo partial `_ticket`). Antes,
  // cada uma recarregava o quadro INTEIRO (todas as colunas, ate 300 tickets
  // cada) so para refletir a mudanca de UM ticket - um arrastar-e-soltar no
  // Kanban virava a chamada mais pesada da tela, repetida a cada carta movida.
  createTicket: async ({ commit }, { teamId, ...data }) => {
    const response = await TicketsAPI.create({ team_id: teamId, ...data });
    commit(types.UPSERT_TICKET_IN_KANBAN_BOARD, response.data);
    return response.data;
  },
  updateTicket: async ({ commit }, { id, ...data }) => {
    const response = await TicketsAPI.update(id, { ticket: data });
    commit(types.UPSERT_TICKET_IN_KANBAN_BOARD, response.data);
    return response.data;
  },
  // Reindexa os IRMAOS de coluna no servidor (posicoes 0,1,2...), mas nao
  // devolve-os - so o cartao movido. O proprio arrastar-e-soltar ja reflete a
  // ordem na tela sem depender disso; a `position` exata dos outros cartoes
  // so fica desatualizada no estado local ate o quadro recarregar por outro
  // motivo, o que nunca chega a ficar visivel.
  //
  // Otimista: o cartao muda de Estagio/posicao NO ESTADO na hora em que e' solto, antes da
  // resposta. Sem isso o estado so' mudava depois do servidor e qualquer atualizacao do quadro
  // nesse meio tempo (um aviso em tempo real, por exemplo) devolvia o cartao ao lugar antigo, e a
  // resposta ainda o jogava no FIM da coluna em vez de onde foi solto. Se o servidor recusa (ex.:
  // Estagio que exige Responsavel), o cartao volta para onde estava.
  moveTicket: async (
    { commit, state: boardState, rootGetters, getters: ownGetters },
    { id, ticketColumnId, position }
  ) => {
    const origin = locateTicket(boardState, id);
    // Lido ANTES de mexer no quadro: depois, o cartao ja consta no Estagio de destino.
    const { ticket, column } = findInBoards(boardState, id, ticketColumnId);
    commit(types.MOVE_TICKET_IN_KANBAN_BOARD, {
      ticketId: id,
      columnId: ticketColumnId,
      position,
    });
    try {
      const subject = ticket || (await fetchForPrompt(id));
      const target =
        column ||
        ownGetters
          ?.getColumns?.(subject?.team_id)
          ?.find(item => item.id === ticketColumnId);
      const team = rootGetters?.['teams/getTeam']?.(subject?.team_id);
      const moduleVersion = await moduleVersionForMove(subject, target, team);
      const response = await TicketsAPI.move(id, {
        ticketColumnId,
        position,
        moduleVersion,
      });
      commit(types.UPSERT_TICKET_IN_KANBAN_BOARD, response.data);
      return response.data;
    } catch (error) {
      if (origin) {
        commit(types.MOVE_TICKET_IN_KANBAN_BOARD, {
          ticketId: id,
          columnId: origin.columnId,
          position: origin.index,
        });
      }
      throw error;
    }
  },
  deleteTicket: async ({ commit }, { id }) => {
    await TicketsAPI.delete(id);
    commit(types.REMOVE_TICKET_FROM_KANBAN_BOARD, id);
  },
  linkConversation: async ({ commit }, { ticketId, conversationId }) => {
    const response = await TicketsAPI.linkConversation(
      ticketId,
      conversationId
    );
    commit(types.UPSERT_TICKET_IN_KANBAN_BOARD, response.data);
    return response.data;
  },
  unlinkConversation: async (
    { dispatch },
    { teamId, ticketId, conversationId }
  ) => {
    await TicketsAPI.unlinkConversation(ticketId, conversationId);
    await dispatch('fetchBoard', teamId);
  },
  // Applied when a `ticket.*` realtime event arrives (see actionCable.js),
  // so a Kanban board open in another tab/by another agent reflects
  // creates/moves/status changes without a full board refetch.
  applyRealtimeTicket: ({ commit }, ticket) => {
    commit(types.UPSERT_TICKET_IN_KANBAN_BOARD, ticket);
  },
  removeRealtimeTicket: ({ commit }, ticketId) => {
    commit(types.REMOVE_TICKET_FROM_KANBAN_BOARD, ticketId);
  },
  ensureDefaultMesa: async () => {
    const response = await TicketsAPI.ensureDefaultMesa();
    return response.data;
  },
};

export const mutations = {
  [types.SET_TICKET_KANBAN_UI_FLAG](_state, data) {
    _state.uiFlags = {
      ..._state.uiFlags,
      ...data,
    };
  },
  [types.SET_TICKET_COLUMNS_BY_TEAM](_state, { teamId, columns }) {
    _state.columnsByTeam = { ..._state.columnsByTeam, [teamId]: columns };
  },
  [types.SET_TICKET_SLA_POLICIES_BY_TEAM](_state, { teamId, policies }) {
    _state.slaPoliciesByTeam = {
      ..._state.slaPoliciesByTeam,
      [teamId]: policies,
    };
  },
  [types.SET_TEAM_WORKING_HOURS](_state, { teamId, workingHours }) {
    _state.workingHoursByTeam = {
      ..._state.workingHoursByTeam,
      [teamId]: workingHours,
    };
  },
  [types.SET_TICKET_CATEGORIES_BY_TEAM](_state, { teamId, categories }) {
    _state.categoriesByTeam = {
      ..._state.categoriesByTeam,
      [teamId]: categories,
    };
  },
  [types.SET_SPRINTS_BY_TEAM](_state, { teamId, sprints }) {
    _state.sprintsByTeam = { ..._state.sprintsByTeam, [teamId]: sprints };
  },
  [types.SET_TICKET_KANBAN_BOARD](_state, board) {
    _state.records = {
      ..._state.records,
      [board.id]: board,
    };
  },
  [types.UPSERT_TICKET_IN_KANBAN_BOARD](_state, ticket) {
    // A ticket that just left the board (cancelled) is removed rather than
    // upserted, so the card (and the column counter, which is derived from
    // this list) goes away without a refetch, here and on every other agent's
    // board over realtime. Resolved and closed tickets stay on the board.
    if (!isOnBoard(ticket)) {
      Object.values(_state.records).forEach(board => {
        (board.ticket_columns || []).forEach(column => {
          column.tickets = (column.tickets || []).filter(
            t => t.id !== ticket.id
          );
        });
      });
      return;
    }

    Object.values(_state.records).forEach(board => {
      let targetColumn = null;
      (board.ticket_columns || []).forEach(column => {
        if (column.id === ticket.ticket_column_id) targetColumn = column;

        const tickets = column.tickets || [];
        const index = tickets.findIndex(t => t.id === ticket.id);
        if (index === -1) return;

        if (column.id === ticket.ticket_column_id) {
          // Mescla, nao substitui: o payload de tempo real e mais estreito que
          // o do quadro, entao trocar o objeto inteiro apagaria do card os
          // campos que so a carga inicial traz.
          column.tickets = [
            ...tickets.slice(0, index),
            { ...tickets[index], ...ticket },
            ...tickets.slice(index + 1),
          ];
        } else {
          column.tickets = tickets.filter(t => t.id !== ticket.id);
        }
      });

      if (
        targetColumn &&
        !(targetColumn.tickets || []).some(t => t.id === ticket.id)
      ) {
        targetColumn.tickets = [...(targetColumn.tickets || []), ticket];
      }
    });
  },
  // Tira o ticket de onde esta e o poe no Estagio de destino, na posicao pedida (limitada ao
  // tamanho da lista). E' o que o arrastar-e-soltar faz no estado, antes da resposta do servidor.
  [types.MOVE_TICKET_IN_KANBAN_BOARD](
    _state,
    { ticketId, columnId, position }
  ) {
    Object.values(_state.records).forEach(board => {
      const columns = board.ticket_columns || [];
      const target = columns.find(column => column.id === columnId);
      if (!target) return;

      let moved = null;
      columns.forEach(column => {
        const found = (column.tickets || []).find(t => t.id === ticketId);
        if (!found) return;
        moved = found;
        column.tickets = column.tickets.filter(t => t.id !== ticketId);
      });
      if (!moved) return;

      const list = [...(target.tickets || [])];
      const index = Math.max(0, Math.min(Number(position) || 0, list.length));
      list.splice(index, 0, { ...moved, ticket_column_id: columnId });
      target.tickets = list;
    });
  },
  [types.REMOVE_TICKET_FROM_KANBAN_BOARD](_state, ticketId) {
    Object.values(_state.records).forEach(board => {
      (board.ticket_columns || []).forEach(column => {
        column.tickets = (column.tickets || []).filter(t => t.id !== ticketId);
      });
    });
  },
};

export default {
  namespaced: true,
  actions,
  state,
  getters,
  mutations,
};
