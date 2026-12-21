/* global axios */

import ApiClient from './ApiClient';

const SUMMARY_POLL_MS = 2000;
const SUMMARY_MAX_ATTEMPTS = 45;

class TicketsAPI extends ApiClient {
  constructor() {
    super('tickets', { accountScoped: true });
  }

  // Overrides ApiClient#delete: the parent's own delete confirm offers a
  // choice when the ticket has children (destroy them too, or keep them
  // unlinked - the default `nullify` behaviour if this is left out).
  delete(id, { deleteChildren } = {}) {
    return axios.delete(`${this.url}/${id}`, {
      params: { delete_children: deleteChildren },
    });
  }

  getByConversation(conversationId) {
    return axios.get(this.url, {
      params: { conversation_id: conversationId },
    });
  }

  createForConversation(conversationId, ticketData) {
    return axios.post(this.url, {
      ticket: ticketData,
      conversation_id: conversationId,
    });
  }

  move(id, { ticketColumnId, position, moduleVersion }) {
    return axios.patch(`${this.url}/${id}/move`, {
      ticket_column_id: ticketColumnId,
      position,
      module_version: moduleVersion,
    });
  }

  linkConversation(ticketId, conversationId) {
    return axios.post(`${this.url}/${ticketId}/ticket_conversations`, {
      ticket_conversation: { conversation_id: conversationId },
    });
  }

  unlinkConversation(ticketId, conversationId) {
    return axios.delete(
      `${this.url}/${ticketId}/ticket_conversations/${conversationId}`
    );
  }

  resolve(id) {
    return axios.patch(`${this.url}/${id}/resolve`);
  }

  reopen(id) {
    return axios.patch(`${this.url}/${id}/reopen`);
  }

  // `resolution` e' a Resolucao escrita por quem fecha; vai junto, e o servidor
  // so' a grava se o fechamento for aceito.
  close(id, params = {}) {
    return axios.patch(`${this.url}/${id}/close`, params);
  }

  // Finaliza os filhos abertos de um pai ja fechado, com os dados dele.
  closeChildren(id) {
    return axios.post(`${this.url}/${id}/close_children`);
  }

  // A IA gera em segundo plano: enquanto vier `pending`, pergunta de novo.
  async summarizeConversation(id, signal) {
    const url = `${this.url}/${id}/summarize_conversation`;
    let response = await axios.post(url, {}, { signal });

    for (let attempt = 0; response.data?.pending; attempt += 1) {
      if (attempt >= SUMMARY_MAX_ATTEMPTS) throw new Error('summary_timeout');
      // eslint-disable-next-line no-await-in-loop
      await new Promise(resolve => {
        setTimeout(resolve, SUMMARY_POLL_MS);
      });
      // eslint-disable-next-line no-await-in-loop
      response = await axios.post(url, { waiting: true }, { signal });
    }

    return response;
  }

  // "Quem esta vendo": `startViewing` tambem renova a presenca.
  startViewing(ticketId) {
    return axios.post(`${this.url}/${ticketId}/viewers`);
  }

  stopViewing(ticketId) {
    return axios.delete(`${this.url}/${ticketId}/viewers`);
  }

  getComments(ticketId) {
    return axios.get(`${this.url}/${ticketId}/comments`);
  }

  createComment(ticketId, content, attachments = [], mentionedUserIds = []) {
    if (!attachments.length) {
      return axios.post(`${this.url}/${ticketId}/comments`, {
        ticket_comment: {
          content,
          ...(mentionedUserIds.length && {
            mentioned_user_ids: mentionedUserIds,
          }),
        },
      });
    }

    const formData = new FormData();
    formData.append('ticket_comment[content]', content);
    attachments.forEach(file =>
      formData.append('ticket_comment[attachments][]', file)
    );
    mentionedUserIds.forEach(id =>
      formData.append('ticket_comment[mentioned_user_ids][]', id)
    );
    return axios.post(`${this.url}/${ticketId}/comments`, formData, {
      headers: { 'Content-Type': 'multipart/form-data' },
    });
  }

  deleteComment(ticketId, commentId) {
    return axios.delete(`${this.url}/${ticketId}/comments/${commentId}`);
  }

  getActivities(ticketId) {
    return axios.get(`${this.url}/${ticketId}/activities`);
  }

  getAttachments(ticketId) {
    return axios.get(`${this.url}/${ticketId}/attachments`);
  }

  // Plain multipart: the generic /upload blob endpoint would need two
  // round-trips (blob, then attach) and carries no size guard of its own.
  createAttachment(ticketId, file) {
    const formData = new FormData();
    formData.append('file', file);
    return axios.post(`${this.url}/${ticketId}/attachments`, formData, {
      headers: { 'Content-Type': 'multipart/form-data' },
    });
  }

  deleteAttachment(ticketId, attachmentId) {
    return axios.delete(`${this.url}/${ticketId}/attachments/${attachmentId}`);
  }

  // Attaches the SAME blob an anexo on another Ticket already points to,
  // instead of re-uploading the bytes - used when a Ticket de Desenvolvimento
  // is created from a Ticket that already has anexos.
  copyAttachment(ticketId, sourceTicketAttachmentId) {
    return axios.post(`${this.url}/${ticketId}/attachments`, {
      source_ticket_attachment_id: sourceTicketAttachmentId,
    });
  }

  // `responseType: 'blob'` - the response is a .zip, not JSON; letting axios
  // parse it as text would corrupt the binary content.
  downloadAllAttachments(ticketId) {
    return axios.get(`${this.url}/${ticketId}/attachments/download_all`, {
      responseType: 'blob',
    });
  }

  // One entry point for every creation path. `conversationId` links the chat the
  // ticket was opened from; `parentId` is handled by `create_child`, which also
  // carries the copy options the form cannot express.
  createTicket({ ticket, conversationId }) {
    return axios.post(this.url, { ticket, conversation_id: conversationId });
  }

  // The three ids together: the server walks the hierarchy and refuses an
  // Area that is not in the Catalogo, or an Item that is not in the Area.
  classify(
    id,
    { serviceCatalogId, serviceCatalogAreaId, serviceCatalogItemId }
  ) {
    return axios.patch(`${this.url}/${id}/classify`, {
      service_catalog_id: serviceCatalogId,
      service_catalog_area_id: serviceCatalogAreaId,
      service_catalog_item_id: serviceCatalogItemId,
    });
  }

  getCustomerCommunications(ticketId) {
    return axios.get(`${this.url}/${ticketId}/customer_communications`);
  }

  // Synchronous on the server: the response says whether the message actually
  // left, which is what the closing flow depends on.
  // No subject: the server titles every customer message with the ticket
  // header, the closing notice included.
  // `notifyCustomer` false registra a mensagem sem enviar e-mail: o cliente
  // continua vendo o texto na Area do Cliente. Ausente quer dizer enviar - e o
  // servidor entende do mesmo jeito.
  sendCustomerCommunication(
    ticketId,
    {
      body,
      closing,
      notifyCustomer = true,
      attachments = [],
      mentionedUserIds = [],
    }
  ) {
    if (!attachments.length) {
      return axios.post(`${this.url}/${ticketId}/customer_communications`, {
        body,
        closing,
        notify_customer: notifyCustomer,
        ...(mentionedUserIds.length && {
          mentioned_user_ids: mentionedUserIds,
        }),
      });
    }

    const formData = new FormData();
    formData.append('body', body);
    formData.append('closing', closing);
    formData.append('notify_customer', notifyCustomer);
    attachments.forEach(file => formData.append('attachments[]', file));
    mentionedUserIds.forEach(id => formData.append('mentioned_user_ids[]', id));
    return axios.post(
      `${this.url}/${ticketId}/customer_communications`,
      formData,
      {
        headers: { 'Content-Type': 'multipart/form-data' },
      }
    );
  }

  // Impedimento: o ticket para de andar mas continua aberto, entao isto nao
  // pertence ao grupo de cancelar/fechar - ver TicketBlocking no servidor.
  // Quantos chamados esperam na Triagem. So o numero: quem quer a fila usa o
  // `get({ pending_triage: true })`, e o contador do menu lateral nao precisa
  // carregar chamado nenhum para mostrar um numero.
  triageCount() {
    return axios.get(`${this.url}/triage_count`);
  }

  // Triagem: aceita o chamado do cliente e o encaminha, numa acao so.
  approveTriage(id, { teamId, ticketColumnId, ticketCategoryId, assigneeId }) {
    return axios.patch(`${this.url}/${id}/approve_triage`, {
      team_id: teamId,
      ticket_column_id: ticketColumnId,
      ticket_category_id: ticketCategoryId,
      assignee_id: assigneeId || undefined,
    });
  }

  block(id, reason) {
    return axios.patch(`${this.url}/${id}/block`, { reason });
  }

  unblock(id, resolution = null) {
    return axios.patch(`${this.url}/${id}/unblock`, { resolution });
  }

  acknowledgeChildCompleted(id) {
    return axios.patch(`${this.url}/${id}/acknowledge_child_completed`);
  }

  cancel(id, reason) {
    return axios.patch(`${this.url}/${id}/cancel`, { reason });
  }

  // Mesa, Estagio, Status, Prioridade and Responsavel in one auditable step.
  transfer(id, ticket) {
    return axios.patch(`${this.url}/${id}/transfer`, { ticket });
  }

  // `options` says which parts of the parent to copy; `ticket` carries the
  // fields the agent chose not to copy and typed instead.
  createChild(id, { options, ticket }) {
    return axios.post(`${this.url}/${id}/create_child`, { options, ticket });
  }

  // A blank `parentId` clears the reference - `belongs_to :parent` holds one.
  setParent(id, parentId) {
    return axios.patch(`${this.url}/${id}/set_parent`, {
      parent_id: parentId || null,
    });
  }

  // `id` survives; `sourceId` is closed into it.
  merge(id, sourceId) {
    return axios.post(`${this.url}/${id}/merge`, { source_id: sourceId });
  }

  duplicate(id) {
    return axios.post(`${this.url}/${id}/duplicate`);
  }

  assignToMe(id) {
    return axios.patch(`${this.url}/${id}/assign_to_me`);
  }

  // A exportacao da Busca detalhada. Recebe o arquivo pronto do servidor, que
  // usa os mesmos filtros da lista - sem paginacao.
  exportSearch(params, formatType) {
    return axios.get(`${this.url}/export`, {
      params: { ...params, format_type: formatType },
      responseType: 'blob',
    });
  }

  // Ajusta um prazo, por horas concedidas ou por uma data e hora exata - uma
  // das duas, nunca as duas. `sla_kind` e obrigatorio: o servidor recusa um
  // ajuste sem dizer qual dos tres prazos mexer.
  adjustSla(id, { hours, dueAt, reason, slaKind }) {
    return axios.post(`${this.url}/${id}/add_sla_hours`, {
      hours,
      due_at: dueAt,
      reason,
      sla_kind: slaKind,
    });
  }

  getFollowers(ticketId) {
    return axios.get(`${this.url}/${ticketId}/followers`);
  }

  addFollower(ticketId, userId) {
    return axios.post(`${this.url}/${ticketId}/followers`, { user_id: userId });
  }

  removeFollower(ticketId, followerId) {
    return axios.delete(`${this.url}/${ticketId}/followers/${followerId}`);
  }

  // Backs the ticket pickers in "Referenciar ticket pai" and "Agrupar ticket".
  // `q` already matches both the ticket number and the title server-side.
  search(query, params = {}) {
    return axios.get(this.url, {
      params: { q: query, per_page: 20, ...params },
    });
  }

  // Provisions the default Mesa de Servico for an account that has none, so a
  // fresh install lands on a usable Kanban. Idempotent server-side.
  ensureDefaultMesa() {
    return axios.post(`${this.url}/ensure_default_mesa`);
  }
}

export default new TicketsAPI();
