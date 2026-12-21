# Acoes da UAZAPI alem do envio: citar, apagar, editar e foto do contato. Incluido em
# Whatsapp::Providers::WhatsappUazapiService.
module Whatsapp::Providers::UazapiMessageActions
  # Apaga para todos no WhatsApp. No DSConnect a mensagem continua (quem chama marca).
  def delete_message(message)
    post_message_action('delete', id: message.source_id)
  end

  # O WhatsApp so' aceita editar ate' 15 minutos depois do envio. O texto vai com o
  # nome do atendente, como no envio.
  def edit_message(message)
    post_message_action('edit', id: message.source_id, text: outgoing_content_with_agent_name(message))
  end

  # Link temporario da foto do contato; nil quando nao ha foto ou a consulta falha.
  def profile_picture_url(number)
    body = { number: number, preview: false }.to_json
    response = HTTParty.post("#{base_url}/chat/avatar", headers: api_headers, body: body, timeout: 10)
    response.parsed_response.to_h['url'].presence if response.success?
  rescue StandardError => e
    Rails.logger.warn("[UAZAPI] consultar foto falhou: #{e.class}: #{e.message}")
    nil
  end

  private

  def post_message_action(action, body)
    response = HTTParty.post("#{base_url}/message/#{action}", headers: api_headers, body: body.to_json, timeout: 15)
    Rails.logger.warn("[UAZAPI] #{action} falhou: #{response.code} #{error_message(response)}") unless response.success?
    response.success?
  rescue StandardError => e
    Rails.logger.warn("[UAZAPI] #{action} falhou: #{e.class}: #{e.message}")
    false
  end

  # "Responder" numa mensagem: o cliente ve a citacao. O id e' o `messageid` do WhatsApp,
  # o mesmo que fica gravado em `source_id`.
  def reply_fields(message)
    reply_to = message.content_attributes[:in_reply_to_external_id]
    reply_to.present? ? { replyid: reply_to } : {}
  end
end
