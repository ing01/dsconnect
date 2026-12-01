class MessageTemplates::Template::Greeting
  include FileTypeHelper

  pattr_initialize [:conversation!]

  # Legenda maior que isso o WhatsApp recusa junto da midia.
  CAPTION_MAX_LENGTH = 1024

  def perform
    ActiveRecord::Base.transaction do
      if caption_fits?
        create_message(content: greeting_text, with_attachment: true)
      else
        create_message(content: greeting_text, with_attachment: false) if greeting_text.present? || !attachment?
        create_message(content: nil, with_attachment: true) if attachment?
      end
    end
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
    true
  end

  private

  delegate :contact, :account, to: :conversation
  delegate :inbox, to: :message

  def greeting_text
    @conversation.inbox&.greeting_message
  end

  def attachment_blob
    @conversation.inbox&.greeting_attachment&.blob
  end

  def attachment?
    attachment_blob.present?
  end

  # Com anexo, o texto vai como legenda dele: uma mensagem so, e o cliente ve
  # texto e video juntos. Audio nao tem legenda no WhatsApp (o texto se perderia)
  # e legenda longa demais e' recusada - nesses casos vao duas mensagens.
  def caption_fits?
    return false unless attachment?
    return true if greeting_text.blank?

    file_type(attachment_blob.content_type) != :audio && greeting_text.length <= CAPTION_MAX_LENGTH
  end

  def create_message(content:, with_attachment:)
    message = conversation.messages.new(
      account_id: @conversation.account_id,
      inbox_id: @conversation.inbox_id,
      message_type: :template,
      content: content
    )
    if with_attachment
      message.attachments.new(account_id: @conversation.account_id,
                              file_type: file_type(attachment_blob.content_type),
                              file: attachment_blob)
    end
    message.save!
  end
end
