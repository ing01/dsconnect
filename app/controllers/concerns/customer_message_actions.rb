# Apagar e editar o que NOS enviamos ao cliente: WhatsApp (caixas UAZAPI) e chat do Portal.
# A mensagem nao sai do DSConnect. Usado por Api::V1::Accounts::Conversations::MessagesController.
module CustomerMessageActions
  extend ActiveSupport::Concern

  EDIT_WINDOW = 15.minutes

  def edit_content
    content = params[:content].to_s.strip
    return render_message_action_error('edit_not_allowed') unless editable_message? && content.present?
    return render_message_action_error('edit_failed') unless edit_at_provider(content)

    Whatsapp::MessageChange.edit(message, content)
    render 'destroy'
  end

  private

  def revisable_message?
    (uazapi_inbox? ? message.source_id.present? : @conversation.inbox.client_portal?) &&
      message.outgoing? && !message.private? && !message.failed? && !message.content_attributes['deleted']
  end

  def uazapi_inbox?
    channel = @conversation.inbox.channel
    channel.is_a?(Channel::Whatsapp) && channel.provider == 'uazapi'
  end

  def editable_message?
    revisable_message? && message.attachments.blank? && !message.content_attributes['deleted_on_whatsapp'] &&
      message.created_at > EDIT_WINDOW.ago
  end

  # No Portal basta gravar aqui. No WhatsApp so' grava se ele aceitar; o provedor monta o
  # texto (com o nome) a partir de uma copia da mensagem.
  def edit_at_provider(content)
    return true unless uazapi_inbox?

    draft = message.dup.tap { |copy| copy.assign_attributes(content: content, source_id: message.source_id, sender: message.sender) }
    whatsapp_provider.edit_message(draft)
  end

  def revoke_message
    unless message.content_attributes['deleted_on_whatsapp']
      return render_message_action_error('revoke_failed') if uazapi_inbox? && !whatsapp_provider.delete_message(message)

      Whatsapp::MessageChange.mark_deleted(message, uazapi_inbox? ? {} : { 'deleted_for_client' => true })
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
