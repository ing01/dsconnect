# Apagar e editar no WhatsApp (caixas UAZAPI) as mensagens que NOS enviamos. A mensagem
# nao sai do DSConnect. Usado por Api::V1::Accounts::Conversations::MessagesController.
module WhatsappMessageActions
  extend ActiveSupport::Concern

  EDIT_WINDOW = 15.minutes

  def edit_content
    content = params[:content].to_s.strip
    return render_message_action_error('edit_not_allowed') unless editable_on_whatsapp? && content.present?

    # O provedor monta o texto (com o nome) a partir da mensagem: so' grava se o WhatsApp aceitar.
    draft = message.dup.tap { |copy| copy.assign_attributes(content: content, source_id: message.source_id, sender: message.sender) }
    return render_message_action_error('edit_failed') unless whatsapp_provider.edit_message(draft)

    Whatsapp::MessageChange.edit(message, content)
    render 'destroy'
  end

  private

  # Mensagem nossa, que saiu por uma caixa UAZAPI.
  def sent_through_uazapi?
    channel = @conversation.inbox.channel
    channel.is_a?(Channel::Whatsapp) && channel.provider == 'uazapi' &&
      message.outgoing? && !message.private? && !message.failed? && message.source_id.present? &&
      !message.content_attributes['deleted']
  end

  def editable_on_whatsapp?
    sent_through_uazapi? && message.attachments.blank? && !message.content_attributes['deleted_on_whatsapp'] &&
      message.created_at > EDIT_WINDOW.ago
  end

  def delete_on_whatsapp
    unless message.content_attributes['deleted_on_whatsapp']
      return render_message_action_error('revoke_failed') unless whatsapp_provider.delete_message(message)

      Whatsapp::MessageChange.mark_deleted(message)
    end
    render 'destroy'
  end

  def whatsapp_provider
    @conversation.inbox.channel.provider_service
  end

  def render_message_action_error(key)
    render json: { error: I18n.t("conversations.messages.whatsapp.#{key}") }, status: :unprocessable_entity
  end
end
