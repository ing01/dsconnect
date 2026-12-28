// O texto de "Origem" de um ticket que ja nao tem conversa vinculada. Um ticket
// aberto de um chat cuja conversa foi apagada (ou desvinculada) dizia "Manual",
// como se ninguem tivesse falado com o cliente; o servidor devolve em
// `origin_conversation` o numero e a caixa do chat de onde ele veio.
//
// `t` e' a funcao de traducao do componente. Devolve `null` quando nao ha
// informacao de chat - quem chama mostra "Manual".
export const removedOriginLabel = (originConversation, t) => {
  if (!originConversation?.display_id) return null;

  const { display_id: id, inbox_name: inbox, removed } = originConversation;
  if (!inbox) return t('TICKET.DETAIL.ORIGIN.REMOVED_NO_INBOX', { id });

  const key =
    removed === 'unlinked'
      ? 'TICKET.DETAIL.ORIGIN.REMOVED_UNLINKED'
      : 'TICKET.DETAIL.ORIGIN.REMOVED_DELETED';
  return t(key, { inbox, id });
};
