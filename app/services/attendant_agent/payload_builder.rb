# O que o DSConnect manda ao Agente de atendimento a cada mensagem do cliente
# (POST /v1/dsconnect/messages). Os nomes dos campos sao os do contrato do agente.
#
# O agente confia na empresa recebida aqui: ela e' a do contato (ou a identificada pela
# triagem). Empresa errada mostraria ao cliente dados de outra empresa.
#
# O agente valida o corpo (IncomingMessageSchema): campo vazio vai ausente, nunca
# `null`, e cada texto respeita o limite do contrato - senao a chamada volta 400 e a
# conversa cai na fila sem o agente ter respondido.
class AttendantAgent::PayloadBuilder
  HISTORY_LIMIT = 50
  TEXT_LIMIT = 8000

  # `unread_attachments`: os anexos da mensagem que o agente nao recebeu (PDF, audio,
  # imagem grande demais...). Sem esse aviso no texto, a mensagem so' com anexo
  # chegaria vazia e o agente ficaria calado.
  # `audio_transcripts`: o que o cliente disse nos audios desta mensagem (AttendantAgent::Audios).
  # `bot`: define quais complexidades o agente pode escolher (as da Mesa dos chamados dele).
  pattr_initialize [:message!, :unread_attachments, :audio_transcripts, :bot]

  delegate :conversation, to: :message

  def perform
    {
      chatId: conversation.id.to_s,
      messageId: message.id.to_s,
      text: limit(text, TEXT_LIMIT) || '',
      channel: limit(channel, 50),
      ticketNumber: ticket_number,
      customer: customer,
      history: history,
      # Fora do contrato validado do agente, que aceita qualquer coisa aqui: `complexities`
      # e' a lista de onde ele tira o `classification.complexityId`.
      metadata: {
        displayId: conversation.display_id, inbox: conversation.inbox&.name, attachments: attachments,
        complexities: complexities
      }
    }.compact
  end

  private

  def text
    files = Array(unread_attachments).map { |attachment| attachment_name(attachment) }
    notice = I18n.t('conversations.attendant_agent.unread_attachments', files: files.join(', ')) if files.any?
    [message.content.to_s.strip.presence, *audio_lines(audio_transcripts), notice].compact.join("\n").presence
  end

  def audio_lines(transcripts)
    Array(transcripts).filter_map do |transcript|
      I18n.t('conversations.attendant_agent.audio_transcript', text: transcript) if transcript.present?
    end
  end

  def attachment_name(attachment)
    attachment.file.attached? ? attachment.file.filename.to_s : attachment.file_type.to_s
  end

  def customer
    contact = conversation.contact
    company = conversation.customer_company
    {
      id: contact&.id&.to_s,
      name: limit(contact&.name, 200),
      phone: limit(contact&.phone_number, 50),
      email: limit(contact&.email, 200),
      dsconnectContactId: contact&.id,
      dsconnectCompanyId: company&.id,
      company: limit(company&.name, 200),
      duerulesClient: limit(company.try(:duerules_client), 200)
    }.compact
  end

  def limit(value, size)
    value.to_s.strip.presence&.truncate(size)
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

  def complexities
    team_id = bot&.attendant_setting_id('ticket_team_id')
    list = conversation.account.ticket_complexities.active
    list = list.available_for_team(team_id) if team_id
    list.ordered.map { |complexity| { id: complexity.id, name: complexity.name } }
  end

  # As ultimas mensagens antes desta, da mais antiga para a mais nova. Notas internas
  # e mensagens de atividade ficam de fora.
  def history
    conversation.messages.where(message_type: %i[incoming outgoing], private: false)
                .where('messages.id < ?', message.id)
                .includes(:attachments)
                .reorder(id: :desc).limit(HISTORY_LIMIT)
                .to_a.reverse
                .map { |item| history_item(item) }
  end

  def history_item(item)
    { messageId: item.id.to_s, role: role_of(item), text: limit(history_text(item), TEXT_LIMIT) || '', at: item.created_at.iso8601 }
  end

  # Audio antigo entra pela transcricao ja' salva (sem transcrever de novo aqui).
  def history_text(item)
    transcripts = item.attachments.select(&:audio?).filter_map { |attachment| AttendantAgent::Audios.saved_transcript(attachment) }
    [item.content.to_s.strip.presence, *audio_lines(transcripts)].compact.join("\n")
  end

  def role_of(item)
    return 'customer' if item.incoming?
    return 'assistant' if item.sender_type == 'AgentBot'

    'agent'
  end
end
