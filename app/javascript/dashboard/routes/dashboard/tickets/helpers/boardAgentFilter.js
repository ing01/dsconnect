import { LocalStorage } from 'shared/helpers/localStorage';
import { UNASSIGNED_AGENT_ID } from './ticketFilters';

// O filtro de agente do Kanban e' trabalho de quem esta na tela: trocar de aba (Chat interno,
// por exemplo) desmonta o modulo de Tickets e, sem isto, o filtro voltava vazio. Fica guardado
// por conta e por Mesa - a mesma chave da ordenacao -, no navegador.
const FILTER_KEY_PREFIX = 'ticket-kanban-agent-filter';

const filterStorageKey = (accountId, teamId) =>
  `${FILTER_KEY_PREFIX}::${accountId}::${teamId}`;

/**
 * Os agentes que estavam filtrados nesta Mesa.
 * @param {number} accountId conta
 * @param {number} teamId Mesa
 * @returns {number[]} ids dos agentes (vazio = todos)
 */
export const readAgentFilter = (accountId, teamId) => {
  const stored = LocalStorage.get(filterStorageKey(accountId, teamId));
  if (!Array.isArray(stored)) return [];

  // Zero (UNASSIGNED_AGENT_ID) e' o "Sem responsavel" e tambem fica guardado.
  // `null` e booleanos viram 0 em Number(): so' um 0 de verdade pode ser o "Sem responsavel".
  return stored
    .filter(
      value => value !== null && typeof value !== 'boolean' && value !== ''
    )
    .map(Number)
    .filter(id => Number.isInteger(id) && id >= 0);
};

// Alem do navegador, o filtro fica nas preferencias da pessoa (no servidor): o app instalado
// pode abrir com o armazenamento do navegador vazio, e assim o filtro tambem acompanha a
// pessoa em outro computador. Um mapa unico, `conta::mesa` -> ids, porque a mesclagem das
// preferencias e' rasa.
export const SERVER_FILTER_KEY = 'ticket_kanban_agent_filters';

const serverFilterId = (accountId, teamId) => `${accountId}::${teamId}`;

const validIds = value =>
  Array.isArray(value)
    ? value.filter(id => Number.isInteger(id) && id >= 0)
    : null;

/**
 * O filtro desta Mesa: o das preferencias da pessoa e, na falta dele, o do navegador.
 * @param {Object} uiSettings preferencias da pessoa
 * @param {number} accountId conta
 * @param {number} teamId Mesa
 * @returns {number[]} ids dos agentes (vazio = todos)
 */
export const readSavedAgentFilter = (uiSettings, accountId, teamId) => {
  const fromServer = validIds(
    uiSettings?.[SERVER_FILTER_KEY]?.[serverFilterId(accountId, teamId)]
  );
  return fromServer?.length ? fromServer : readAgentFilter(accountId, teamId);
};

/**
 * As preferencias a enviar ao servidor com o filtro desta Mesa trocado. Sempre o mapa inteiro.
 * @param {Object} uiSettings preferencias atuais
 * @returns {Object} `{ ticket_kanban_agent_filters: {...} }`
 */
export const agentFilterSettings = (
  uiSettings,
  accountId,
  teamId,
  agentIds
) => {
  const all = { ...(uiSettings?.[SERVER_FILTER_KEY] || {}) };
  const id = serverFilterId(accountId, teamId);
  if (agentIds?.length) all[id] = agentIds;
  else delete all[id];

  return { [SERVER_FILTER_KEY]: all };
};

/**
 * Quem faz o filtro aparece em ordem: a pessoa logada primeiro e os demais por nome.
 * @param {{id: number, name: string}[]} agents membros da Mesa
 * @param {number} currentUserId pessoa logada
 * @returns {{id: number, name: string}[]} lista nova, sem alterar a original
 */
export const sortAgentsMeFirst = (agents, currentUserId) =>
  [...(agents || [])].sort((a, b) => {
    if (a.id === currentUserId) return -1;
    if (b.id === currentUserId) return 1;
    return String(a.name || '').localeCompare(String(b.name || ''), 'pt-BR', {
      sensitivity: 'base',
    });
  });

/**
 * Guarda os agentes filtrados nesta Mesa; lista vazia apaga o registro.
 * @param {number} accountId conta
 * @param {number} teamId Mesa
 * @param {number[]} agentIds ids dos agentes filtrados
 */
export const writeAgentFilter = (accountId, teamId, agentIds) => {
  const key = filterStorageKey(accountId, teamId);
  if (agentIds?.length) LocalStorage.set(key, agentIds);
  else LocalStorage.remove(key);
};

/**
 * Tira do filtro quem nao esta mais na Mesa (agente removido do time): um filtro preso a um
 * id que nao aparece na linha de avatares esconderia todos os tickets sem como desfazer.
 * @param {number[]} agentIds filtro atual
 * @param {{id: number}[]} members membros da Mesa
 * @returns {number[]} so os que ainda sao membros
 */
export const keepCurrentMembers = (agentIds, members) =>
  agentIds.filter(
    id => id === UNASSIGNED_AGENT_ID || members.some(member => member.id === id)
  );

/**
 * So quem tem ticket no quadro da Mesa aparece na linha de avatares. Estagio oculto nao conta.
 * Quem ja esta no filtro continua a vista, para dar para desmarcar.
 * @param {{id: number}[]} agents membros da Mesa
 * @param {Object} board quadro da Mesa (`ticket_columns[].tickets`)
 * @param {number[]} selectedIds agentes filtrados
 * @returns {{id: number}[]} membros na mesma ordem
 */
export const agentsWithTickets = (agents, board, selectedIds = []) => {
  const ids = new Set(selectedIds);
  (board?.ticket_columns || [])
    .filter(column => !column.hidden)
    .forEach(column => {
      (column.tickets || []).forEach(ticket => ids.add(ticket.assignee_id));
    });

  return agents.filter(agent => ids.has(agent.id));
};
