# O que o DSConnect manda ao Agente de atendimento a cada mensagem do cliente
# (POST /v1/dsconnect/messages). Os nomes dos campos sao os do contrato do agente.
#
# O agente confia na empresa recebida aqui: ela e' a do contato (ou a identificada pela
# triagem). Empresa errada mostraria ao cliente dados de outra empresa.
class AttendantAgent::PayloadBuilder
  HISTORY_LIMIT = 50

  pattr_initialize [:message!]

  delegate :conversation, to: :message

  def perform
    {
      chatId: conversation.id.to_s,
      messageId: message.id.to_s,
      text: message.content.to_s,
      attachments: attachments,
      channel: channel,
      ticketNumber: ticket_number,
      customer: customer,
      history: history,
      conversation: { displayId: conversation.display_id, inbox: conversation.inbox&.name }
    }
  end

  private

  def customer
    contact = conversation.contact
    company = conversation.customer_company
    {
      name: contact&.name.presence,
      phone: contact&.phone_number.presence,
      email: contact&.email.presence,
      dsconnectContactId: contact&.id,
      dsconnectCompanyId: company&.id,
      companyName: company&.name,
      duerulesClient: company.try(:duerules_client).presence
    }
  end

  def channel
    inbox = conversation.inbox
    return 'portal' if inbox.try(:client_portal?)

    inbox.channel_type.to_s.demodulize.underscore.presence
  end

  # O chamado mais recente ligado ao chat - o aberto, se houver.
  def ticket_number
    tickets = conversation.tickets.reorder(created_at: :desc)
    (tickets.find_by(status: :open) || tickets.first)&.display_id
  end

  def attachments
    message.attachments.map { |attachment| { type: attachment.file_type, url: attachment.file_url } }
  end

  # As ultimas mensagens antes desta, da mais antiga para a mais nova. Notas internas
  # e mensagens de atividade ficam de fora.
  def history
    conversation.messages.where(message_type: %i[incoming outgoing], private: false)
                .where('messages.id < ?', message.id)
                .reorder(id: :desc).limit(HISTORY_LIMIT)
                .to_a.reverse
                .map { |item| { messageId: item.id.to_s, role: role_of(item), text: item.content.to_s, at: item.created_at.iso8601 } }
  end

  def role_of(item)
    return 'customer' if item.incoming?
    return 'assistant' if item.sender_type == 'AgentBot'

    'agent'
  end
end
