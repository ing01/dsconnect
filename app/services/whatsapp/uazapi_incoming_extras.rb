# Partes do recebimento da UAZAPI que nao sao traducao de mensagem: o evento de
# conexao e a mensagem citada. Incluido em Whatsapp::IncomingMessageUazapiService.
module Whatsapp::UazapiIncomingExtras
  # O evento `connection` nao traz mensagem: e' tratado aqui. Mensagem chegando com a
  # caixa marcada como desconectada confere o status, caso o aviso de volta se perca.
  def perform
    if params[:EventType] == 'connection'
      connection.apply(params.dig(:instance, :status)) if authentic_payload?
      return
    end

    connection.confirm if message_event? && authentic_payload?
    super
  end

  private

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
