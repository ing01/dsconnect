# O que mudou numa mensagem que ja estava na conversa: apagada no WhatsApp ou editada.
# A mensagem continua no DSConnect; so' ganha as marcas que a tela mostra.
module Whatsapp::MessageChange
  module_function

  def mark_deleted(message, extra = {})
    return if message.content_attributes['deleted_on_whatsapp']

    message.update!(content_attributes: message.content_attributes.merge('deleted_on_whatsapp' => true, **extra))
  end

  # Guarda o texto anterior antes de trocar, para a tela mostrar o antigo e o novo.
  def edit(message, content)
    return if content.blank? || content == message.content

    history = Array(message.content_attributes['edit_history'])
    history += [{ 'content' => message.content.to_s, 'at' => Time.current.to_i }]
    message.update!(content: content, content_attributes: message.content_attributes.merge('edit_history' => history))
  end
end
