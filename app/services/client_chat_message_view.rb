# Como o CLIENTE do Portal ve uma mensagem que foi editada ou apagada. A equipe continua
# vendo tudo; o que sai para o cliente nao leva o texto antigo nem o que foi apagado.
module ClientChatMessageView
  HIDDEN_ATTRIBUTES = %w[edit_history translations deleted_on_whatsapp deleted_for_client].freeze

  module_function

  def deleted?(message)
    message.content_attributes['deleted_on_whatsapp'].present?
  end

  def edited?(message)
    !deleted?(message) && message.content_attributes['edit_history'].present?
  end

  def content(message)
    deleted?(message) ? I18n.t('client_area.chat.deleted_message', locale: :pt_BR) : message.content
  end

  def attachments(message)
    deleted?(message) ? [] : message.attachments
  end

  # O pacote do tempo real enviado ao contato. Mensagem intacta segue como esta.
  def push_data(message, data)
    return data unless deleted?(message) || edited?(message)

    safe = data.except(:previous_changes).merge(
      content: content(message),
      processed_message_content: content(message),
      content_attributes: data[:content_attributes].to_h.except(*HIDDEN_ATTRIBUTES),
      edited: edited?(message),
      deleted: deleted?(message)
    )
    safe[:attachments] = [] if deleted?(message)
    safe
  end
end
