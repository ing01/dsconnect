import { LocalStorage } from 'shared/helpers/localStorage';

// O que a pessoa deixou na tela de Backlog: a aba (Backlog / Sprint ativo), os filtros e o Sprint do
// quadro. Fica guardado por conta e por Mesa - Estagios e Categorias pertencem a uma Mesa -, no
// navegador e tambem nas preferencias da pessoa (no servidor): o app instalado pode abrir com o
// armazenamento do navegador vazio, e assim o estado acompanha a pessoa em outro computador. A busca
// por texto nao e' guardada: um texto antigo esconderia tickets sem ninguem lembrar de te-lo digitado.
const LOCAL_KEY_PREFIX = 'ticket-backlog-view';
export const SERVER_KEY = 'ticket_backlog_view_states';

export const VIEW_MODES = ['backlog', 'board'];
const PRIORITIES = ['low', 'medium', 'high', 'urgent'];

const stateId = (accountId, teamId) => `${accountId}::${teamId}`;
const localKey = (accountId, teamId) =>
  `${LOCAL_KEY_PREFIX}::${stateId(accountId, teamId)}`;

const idOrNull = value => (Number.isInteger(value) && value > 0 ? value : null);

const idList = value =>
  Array.isArray(value)
    ? value.filter(id => Number.isInteger(id) && id >= 0)
    : [];

export const emptyBacklogView = () => ({
  viewMode: 'backlog',
  assigneeIds: [],
  priority: '',
  columnId: null,
  categoryId: null,
  hideWithoutParent: false,
  boardSprintId: null,
});

/**
 * Aceita so' o que a tela entende: um registro estragado ou de uma versao antiga volta ao padrao.
 * @param {Object} raw o que foi lido
 * @returns {Object} estado completo e valido
 */
export const sanitizeBacklogView = raw => {
  const value = raw && typeof raw === 'object' ? raw : {};
  return {
    viewMode: VIEW_MODES.includes(value.viewMode) ? value.viewMode : 'backlog',
    assigneeIds: idList(value.assigneeIds),
    priority: PRIORITIES.includes(value.priority) ? value.priority : '',
    columnId: idOrNull(value.columnId),
    categoryId: idOrNull(value.categoryId),
    hideWithoutParent: value.hideWithoutParent === true,
    boardSprintId: idOrNull(value.boardSprintId),
  };
};

const isDefault = view =>
  JSON.stringify(view) === JSON.stringify(emptyBacklogView());

/**
 * O estado guardado desta Mesa: o das preferencias da pessoa e, na falta dele, o do navegador.
 */
export const readBacklogView = (uiSettings, accountId, teamId) => {
  const fromServer = uiSettings?.[SERVER_KEY]?.[stateId(accountId, teamId)];
  return sanitizeBacklogView(
    fromServer || LocalStorage.get(localKey(accountId, teamId))
  );
};

/**
 * Guarda no navegador; o estado igual ao padrao apaga o registro.
 */
export const writeBacklogView = (accountId, teamId, view) => {
  const key = localKey(accountId, teamId);
  const clean = sanitizeBacklogView(view);
  if (isDefault(clean)) LocalStorage.remove(key);
  else LocalStorage.set(key, clean);
};

/**
 * As preferencias a enviar ao servidor com o estado desta Mesa trocado - o mapa inteiro, porque a
 * mesclagem das preferencias e' rasa. Devolve `null` quando nada muda, para nao gravar a toa.
 */
export const backlogViewSettings = (uiSettings, accountId, teamId, view) => {
  const current = uiSettings?.[SERVER_KEY] || {};
  const id = stateId(accountId, teamId);
  const clean = sanitizeBacklogView(view);
  const next = { ...current };
  if (isDefault(clean)) delete next[id];
  else next[id] = clean;

  return JSON.stringify(next) === JSON.stringify(current)
    ? null
    : { [SERVER_KEY]: next };
};
