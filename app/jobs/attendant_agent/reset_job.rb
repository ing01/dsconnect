# Conversa resolvida: avisa o Agente de atendimento para esquecer o chat. Falhar aqui nao
# atrapalha ninguem, entao so' registra no log.
class AttendantAgent::ResetJob < ApplicationJob
  queue_as :low

  def perform(bot, conversation_id)
    AttendantAgent::Client.new(bot).reset_chat(conversation_id)
  rescue AttendantAgent::Client::Error => e
    Rails.logger.info("[AttendantAgent] reset da conversa #{conversation_id}: #{e.message}")
  end
end
