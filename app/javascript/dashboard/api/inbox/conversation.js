/* global axios */
import ApiClient from '../ApiClient';

class ConversationApi extends ApiClient {
  constructor() {
    super('conversations', { accountScoped: true });
  }

  get({
    inboxId,
    status,
    assigneeType,
    page,
    labels,
    teamId,
    conversationType,
    sortBy,
    updatedWithin,
  }) {
    return axios.get(this.url, {
      params: {
        inbox_id: inboxId,
        team_id: teamId,
        status,
        assignee_type: assigneeType,
        page,
        labels,
        conversation_type: conversationType,
        sort_by: sortBy,
        updated_within: updatedWithin,
      },
    });
  }

  filter(payload) {
    return axios.post(`${this.url}/filter`, payload.queryData, {
      params: {
        page: payload.page,
      },
    });
  }

  search({ q }) {
    return axios.get(`${this.url}/search`, {
      params: {
        q,
        page: 1,
      },
    });
  }

  toggleStatus({
    conversationId,
    status,
    snoozedUntil = null,
    cancelled,
    cancelReason,
    cancelTicketIds = [],
  }) {
    return axios.post(`${this.url}/${conversationId}/toggle_status`, {
      status,
      snoozed_until: snoozedUntil,
      ...(cancelled
        ? {
            cancelled: true,
            cancel_reason: cancelReason,
            cancel_ticket_ids: cancelTicketIds,
          }
        : {}),
    });
  }

  // Tickets em andamento ligados a conversa (e se tem outras conversas): o que
  // "Cancelar conversa" cancelaria junto.
  getLinkedTickets(conversationId) {
    return axios.get(`${this.url}/${conversationId}/linked_tickets`);
  }

  // Estende o prazo de uma pausa por inatividade (motivo obrigatorio).
  extendPause({ conversationId, hours, minutes, reason, notifyCustomer }) {
    return axios.post(`${this.url}/${conversationId}/extend_pause`, {
      hours,
      minutes,
      reason,
      notify_customer: notifyCustomer,
    });
  }

  togglePriority({ conversationId, priority }) {
    return axios.post(`${this.url}/${conversationId}/toggle_priority`, {
      priority,
    });
  }

  assignAgent({ conversationId, agentId, assigneeType }) {
    return axios.post(`${this.url}/${conversationId}/assignments`, {
      assignee_id: agentId,
      assignee_type: assigneeType,
    });
  }

  assignTeam({ conversationId, teamId }) {
    const params = { team_id: teamId };
    return axios.post(`${this.url}/${conversationId}/assignments`, params);
  }

  assignQueue({ conversationId, queueId }) {
    const params = { queue_id: queueId };
    return axios.post(`${this.url}/${conversationId}/assignments`, params);
  }

  markMessageRead({ id }) {
    return axios.post(`${this.url}/${id}/update_last_seen`);
  }

  markMessagesUnread({ id }) {
    return axios.post(`${this.url}/${id}/unread`);
  }

  toggleTyping({ conversationId, status, isPrivate }) {
    return axios.post(`${this.url}/${conversationId}/toggle_typing_status`, {
      typing_status: status,
      is_private: isPrivate,
    });
  }

  mute(conversationId) {
    return axios.post(`${this.url}/${conversationId}/mute`);
  }

  unmute(conversationId) {
    return axios.post(`${this.url}/${conversationId}/unmute`);
  }

  meta({
    inboxId,
    status,
    assigneeType,
    labels,
    teamId,
    conversationType,
    byTeam,
    queueIds,
  }) {
    return axios.get(`${this.url}/meta`, {
      params: {
        queue_ids: queueIds,
        inbox_id: inboxId,
        status,
        assignee_type: assigneeType,
        labels,
        team_id: teamId,
        conversation_type: conversationType,
        by_team: byTeam,
      },
    });
  }

  // As conversas minhas em que o cliente espera resposta (aviso "!"). Rota leve:
  // so' os numeros, em vez da lista de conversas inteira.
  waitingOnMe() {
    return axios.get(`${this.url}/waiting_on_me`);
  }

  sendEmailTranscript({ conversationId, email }) {
    return axios.post(`${this.url}/${conversationId}/transcript`, { email });
  }

  updateCustomAttributes({ conversationId, customAttributes }) {
    return axios.post(`${this.url}/${conversationId}/custom_attributes`, {
      custom_attributes: customAttributes,
    });
  }

  fetchParticipants(conversationId) {
    return axios.get(`${this.url}/${conversationId}/participants`);
  }

  updateParticipants({ conversationId, userIds }) {
    return axios.patch(`${this.url}/${conversationId}/participants`, {
      user_ids: userIds,
    });
  }

  getAllAttachments(conversationId) {
    return axios.get(`${this.url}/${conversationId}/attachments`);
  }

  getInboxAssistant(conversationId) {
    return axios.get(`${this.url}/${conversationId}/inbox_assistant`);
  }

  delete(conversationId) {
    return axios.delete(`${this.url}/${conversationId}`);
  }

  // "Abrir ticket automaticamente": a IA le a conversa e devolve um rascunho
  // (Mesa/Categoria/titulo/descricao) - nunca cria o ticket sozinha.
  createTicketDraft(conversationId) {
    return axios.post(`${this.url}/${conversationId}/ticket_draft`);
  }
}

export default new ConversationApi();
