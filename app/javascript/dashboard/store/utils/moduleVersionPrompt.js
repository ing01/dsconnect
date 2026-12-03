import { reactive } from 'vue';

// Enviar um ticket FILHO de uma Mesa de Desenvolvimento para o Finalizado pergunta o modulo e a versao
// em que o trabalho terminou (o pai recebe o mesmo valor). O campo e' opcional. A pergunta vive aqui, e nao em cada tela
// que move tickets: o Kanban, o Backlog, o Sprint ativo e a tela do ticket passam todos pelas mesmas
// acoes da loja, e uma unica janela (TicketModuleVersionDialog) responde por todos.
export const modulePrompt = reactive({
  isOpen: false,
  ticket: null,
  resolver: null,
});

/**
 * Abre a janela e espera a resposta.
 * @param {Object} ticket o ticket que esta sendo finalizado
 * @returns {Promise<string|null>} o texto digitado, ou null se a pessoa desistiu
 */
export const askModuleVersion = ticket =>
  new Promise(resolve => {
    // Uma pergunta de cada vez: a anterior que ficou sem resposta conta como desistencia.
    modulePrompt.resolver?.(null);
    modulePrompt.ticket = ticket;
    modulePrompt.resolver = resolve;
    modulePrompt.isOpen = true;
  });

export const answerModuleVersion = value => {
  const { resolver } = modulePrompt;
  modulePrompt.isOpen = false;
  modulePrompt.ticket = null;
  modulePrompt.resolver = null;
  resolver?.(value);
};

/**
 * So' o filho de uma Mesa com o Modulo de Desenvolvimento, indo para um Estagio Finalizado
 * (`kind: completed`) em que ainda nao esta.
 */
export const needsModuleVersion = (ticket, targetColumn, team) =>
  Boolean(
    ticket?.parent_id &&
      team?.development_module_enabled &&
      targetColumn?.kind === 'completed' &&
      ticket.ticket_column_id !== targetColumn.id
  );

// A pessoa desistiu da janela: quem chamou desfaz o movimento e nao mostra erro.
export const cancelledMove = () =>
  Object.assign(new Error('module_version_cancelled'), { cancelled: true });

/**
 * O modulo e a versao a enviar junto do movimento: `undefined` quando nao se pede nada, o texto
 * digitado quando se pede, e uma desistencia levanta `cancelledMove()`.
 */
export const moduleVersionForMove = async (ticket, targetColumn, team) => {
  if (!needsModuleVersion(ticket, targetColumn, team)) return undefined;

  const answer = await askModuleVersion(ticket);
  if (answer === null) throw cancelledMove();
  // Em branco: move sem mexer na versao.
  return answer || undefined;
};
