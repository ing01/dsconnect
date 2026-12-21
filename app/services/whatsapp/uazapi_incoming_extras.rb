# Partes do recebimento da UAZAPI que nao sao traducao de mensagem: o evento de
# conexao e a mensagem citada. Incluido em Whatsapp::IncomingMessageUazapiService.
module Whatsapp::UazapiIncomingExtras
  # O evento `connection` nao traz mensagem: e' tratado aqui. Mensagem chegando com a
  # caixa marcada como desconectada confere o status, caso o aviso de volta se perca.
  def perform
    if %w[connection messages messages_update].include?(params[:EventType]) && authentic_payload?
      return if handled_apart?

      connection.confirm if message_event?
    end

    super
    hand_over_to_team if outgoing_echo
    Channels::Whatsapp::UazapiAvatarJob.schedule(@contact, inbox.channel) if @contact
  end

  private

  # O que nao vira mensagem nova: conexao, exclusao e edicao.
  def handled_apart?
    case params[:EventType]
    when 'connection' then connection.apply(params.dig(:instance, :status)) || true
    when 'messages_update' then deletion_event? && (mark_deleted_messages || true)
    else params.dig(:message, :edited).present? && apply_edit
    end
  end

  # Mensagem escrita no celular do proprio numero.
  def outgoing_echo
    params.dig(:message, :fromMe) == true
  end

  def recipient_phone(message)
    chat = params[:chat] || {}
    jid = [message[:chatid], chat[:wa_chatid]].find { |value| value.to_s.end_with?('@s.whatsapp.net') }
    (jid.to_s.split('@').first.presence || chat[:phone]).to_s.gsub(/\D/, '').presence
  end

  # Quem respondeu pelo celular assumiu o atendimento: a IA para de responder e a
  # conversa (nova ou que estava com ela) fica aberta para a equipe.
  def hand_over_to_team
    return unless @message&.persisted? && held_by_bot?(@message.conversation)

    @message.conversation.update!(assignee_agent_bot: nil, status: :open)
  end

  def held_by_bot?(conversation)
    conversation.pending? && conversation.assignee_id.blank? && conversation.assignee_agent_bot&.attendant?
  end

  def deletion_event?
    params[:EventType] == 'messages_update' && params[:type] == 'DeletedMessage'
  end

  def mark_deleted_messages
    ids = Array(params.dig(:event, :MessageIDs)).compact_blank
    inbox.messages.where(source_id: ids).find_each { |message| Whatsapp::MessageChange.mark_deleted(message) }
  end

  # A edicao chega como mensagem nova, com `edited` apontando a original. Devolve false
  # quando a original nao existe aqui (ai segue como mensagem normal). Texto igual ou vazio
  # e' a copia em alta definicao de foto/video: ignora.
  def apply_edit
    original = inbox.messages.find_by(source_id: params.dig(:message, :edited))
    return false unless original

    text = params.dig(:message, :text).to_s
    text = text.sub(/\A\*[^*\n]+:\*\n/, '') if original.outgoing?
    Whatsapp::MessageChange.edit(original, text)
    true
  end

  def connection
    Whatsapp::UazapiConnection.new(inbox.channel)
  end

  # A mensagem citada pelo contato. Vazio em `quoted`, o id vem no `contextInfo`.
  def quoted_id(message)
    return message[:quoted] if message[:quoted].present?

    content = message[:content]
    content.to_h.dig('contextInfo', 'stanzaID').presence if content.respond_to?(:key?)
  end
end
