# Envio de anexos do WhatsappCloudService, isolado para o arquivo principal
# nao estourar o limite de linhas por classe (Metrics/ClassLength).
#
# A mensagem do Chatwoot pode levar varios anexos de uma vez (ver tela de
# composicao), mas a API do WhatsApp so aceita UM midia por chamada - sem o
# loop em `send_attachment_message`, so o primeiro anexo saia e os demais
# eram descartados em silencio. O `source_id` gravado na mensagem fica sendo
# o do primeiro envio que deu certo, que e' o unico que cabe no campo (uma
# coluna, um id).
module Whatsapp::Providers::WhatsappCloudAttachmentSender
  private

  def send_attachment_message(phone_number, message)
    first_source_id = nil
    message.attachments.each_with_index do |attachment, index|
      source_id = send_single_attachment(phone_number, message, attachment, caption: index.zero?)
      first_source_id ||= source_id
    end
    first_source_id
  end

  def send_single_attachment(phone_number, message, attachment, caption:)
    normalize_opus_content_type(attachment)
    type = %w[image audio video].include?(attachment.file_type) ? attachment.file_type : 'document'
    media_id = upload_media(attachment, message)
    return if media_id.blank?

    type_content = build_attachment_content(type, attachment, message, media_id, caption: caption)
    response = HTTParty.post(
      "#{phone_id_path('v24.0')}/messages",
      headers: api_headers,
      body: {
        :messaging_product => 'whatsapp',
        :context => whatsapp_reply_context(message),
        **recipient_params(phone_number),
        'type' => type,
        type.to_s => type_content
      }.to_json
    )

    process_response(response, message)
  end

  # Sobe o arquivo para a Meta (POST /{phone_number_id}/media) e envia pelo id,
  # em vez de mandar um link para a Meta baixar. O link do anexo exige login
  # (ActiveStorageAttachmentAccess), entao a Meta recebia 401: aceitava o envio
  # com 200 e a mensagem falhava depois, sem o cliente receber o arquivo. O
  # upload tambem nao depende de o servidor estar acessivel de fora nem do
  # link expirar.
  def upload_media(attachment, message)
    blob = attachment.file.blob
    content_type = media_content_type(blob, attachment)
    body, boundary = media_multipart_body(blob.download, blob.filename.to_s, content_type)
    response = HTTParty.post(
      "#{phone_id_path('v24.0')}/media",
      headers: {
        'Authorization' => "Bearer #{whatsapp_channel.provider_config['api_key']}",
        'Content-Type' => "multipart/form-data; boundary=#{boundary}"
      },
      body: body,
      timeout: 120
    )

    media_id = response.parsed_response['id'] if response.success? && response.parsed_response.is_a?(Hash)
    return media_id if media_id.present?

    log_media_upload_failure(response, blob, content_type)
    handle_error(response, message)
    nil
  end

  # O tipo do arquivo vai na parte `file` do envio, e e' por ele que a Meta reconhece o arquivo. Um
  # anexo sem tipo util (ou so' "octet-stream") cai no tipo da extensao do nome.
  def media_content_type(blob, attachment)
    declared = attachment.file.content_type.to_s
    return declared unless declared.blank? || declared == 'application/octet-stream'

    Marcel::MimeType.for(name: blob.filename.to_s).presence || 'application/octet-stream'
  end

  # O corpo `multipart/form-data` montado aqui, e nao pelo HTTParty: ele escolhe o nome e o tipo da
  # parte do arquivo pela extensao do ARQUIVO TEMPORARIO, e um anexo sem extensao seguia como
  # "application/octet-stream" e sem nome - e a Meta respondia "(#100) The parameter file is
  # required". Aqui o nome e o tipo sao os do proprio anexo.
  def media_multipart_body(data, filename, content_type)
    boundary = "----DSConnect#{SecureRandom.hex(16)}"
    safe_name = ActiveSupport::Inflector.transliterate(filename.to_s).gsub(/["\\\r\n]/, '_').presence || 'arquivo'
    body = +''.b
    { messaging_product: 'whatsapp', type: content_type }.each do |name, value|
      body << "--#{boundary}\r\nContent-Disposition: form-data; name=\"#{name}\"\r\n\r\n#{value}\r\n".b
    end
    body << "--#{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"#{safe_name}\"\r\n".b
    body << "Content-Type: #{content_type}\r\n\r\n".b
    body << data.b << "\r\n--#{boundary}--\r\n".b
    [body, boundary]
  end

  def log_media_upload_failure(response, blob, content_type)
    Rails.logger.warn(
      "[WHATSAPP_CLOUD] upload de midia recusado: http=#{response.code} meta=#{error_message(response)} " \
      "arquivo=#{blob.filename} tipo=#{content_type} bytes=#{blob.byte_size} channel=#{whatsapp_channel.id}"
    )
  end

  def voice_message?(type, attachment)
    type == 'audio' && attachment.meta&.dig('is_voice_message') && attachment.file.content_type == 'audio/ogg'
  end

  # Marcel gem may re-detect OGG/Opus files as audio/opus after ActiveStorage
  # blob attachment, but WhatsApp Cloud API requires audio/ogg content type
  # for voice messages. Normalize so the download URL serves the correct
  # Content-Type header. No-op when the frontend already uploads as audio/ogg.
  def normalize_opus_content_type(attachment)
    return unless attachment.file.attached?

    blob = attachment.file.blob
    return unless blob.content_type == 'audio/opus'

    return if blob.update(content_type: 'audio/ogg')

    Rails.logger.error("Failed to normalize blob #{blob.id} content_type from audio/opus to audio/ogg")
  end

  # `caption:` so' vai true no PRIMEIRO anexo de uma mensagem com varios -
  # repetir `message.outgoing_content` em cada um faria o texto chegar
  # duplicado uma vez por arquivo no WhatsApp do cliente.
  def build_attachment_content(type, attachment, message, media_id, caption: true)
    type_content = { 'id' => media_id }
    type_content['caption'] = outgoing_content_with_agent_name(message) if caption && %w[audio sticker].exclude?(type)
    type_content['filename'] = attachment.file.filename if type == 'document'
    type_content['voice'] = true if voice_message?(type, attachment)
    type_content
  end
end
