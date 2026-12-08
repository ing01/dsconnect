# Reacao (emoji) do WhatsApp: fica guardada na propria mensagem reagida, em
# `content_attributes['reactions']`. Nao cria mensagem, nao reabre conversa e
# nao notifica. Formato recebido (o mesmo da Cloud API):
#   { from: '5511...', reaction: { message_id: '<source_id>', emoji: '👍' } }
# Emoji vazio ou ausente = o contato tirou a reacao.
class Whatsapp::MessageReactionService
  pattr_initialize [:inbox!, :payload!]

  def perform
    message = target_message
    return if message.blank?

    message.with_lock do
      others = Array(message.content_attributes['reactions']).reject { |item| item['from'] == from }
      others << { 'from' => from, 'emoji' => emoji } if emoji.present?
      message.update!(content_attributes: message.content_attributes.merge('reactions' => others))
    end
  end

  private

  def from
    payload[:from].to_s
  end

  def emoji
    payload.dig(:reaction, :emoji).to_s
  end

  # Alguns gateways prefixam o id com o numero ("5511...:3EB0..."); o source_id
  # guardado e' so' o id do WhatsApp. Sempre restrito a caixa do webhook.
  def target_message
    id = payload.dig(:reaction, :message_id).to_s
    return if id.blank?

    inbox.messages.find_by(source_id: [id, id.split(':').last].uniq)
  end
end
