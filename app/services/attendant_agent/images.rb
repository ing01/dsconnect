# As imagens da mensagem do cliente vao ao agente antes do texto
# (POST /v1/dsconnect/chats/:chatId/images), uma por vez: a chamada de /messages que
# vem em seguida ja' responde olhando para elas.
#
# Vai o link TEMPORARIO do arquivo (`blob.url`, assinado, vale 5 minutos): o agente baixa
# a imagem na hora e sem credencial. O link permanente (`file_url`, o da tela) pede login
# (ver ActiveStorageAttachmentAccess) e voltaria 401. O agente recusa
# o que nao for PNG, JPEG, GIF ou WebP e o que passar de 3,5 MB, entao esses nem sao
# enviados. Imagem que falhar nao derruba o atendimento: fica de fora e o texto da
# mensagem avisa o agente (ver PayloadBuilder).
class AttendantAgent::Images
  CONTENT_TYPES = %w[image/png image/jpeg image/gif image/webp].freeze
  MAX_BYTES = (3.5 * 1024 * 1024).to_i
  # O agente guarda as 5 mais recentes de cada chat.
  LIMIT = 5

  pattr_initialize [:bot!, :message!]

  # Link que abre sem login por alguns minutos, no host do DSConnect.
  def self.public_link(blob)
    ActiveStorage::Current.url_options = Rails.application.routes.default_url_options if ActiveStorage::Current.url_options.blank?
    blob.url
  end

  # Os anexos que o agente NAO recebeu, para o texto da mensagem citar.
  def perform
    sendable = images.last(LIMIT)
    sent = sendable.select { |attachment| deliver(attachment) }
    message.attachments.reject { |attachment| sent.include?(attachment) }
  end

  private

  def images
    message.attachments.select do |attachment|
      attachment.image? && attachment.file.attached? &&
        CONTENT_TYPES.include?(attachment.file.content_type) && attachment.file.byte_size <= MAX_BYTES
    end
  end

  def deliver(attachment)
    AttendantAgent::Client.new(bot).send_image(message.conversation_id.to_s, self.class.public_link(attachment.file.blob))
    true
  rescue AttendantAgent::Client::Error => e
    Rails.logger.warn("[AttendantAgent] imagem #{attachment.id} da conversa #{message.conversation_id}: #{e.message}")
    false
  end
end
