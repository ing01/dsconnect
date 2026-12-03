# Um atendente respondeu o cliente enquanto a conversa estava com o Agente de atendimento:
# a conversa passa a ser dele (aberta, com ele de responsavel) e o agente para de responder.
class AttendantAgent::ReleaseJob < ApplicationJob
  queue_as :high

  def perform(conversation, user)
    conversation.with_lock do
      next unless AttendantAgent::Holding.holding?(conversation)

      # Ter responsavel ja tira o bot (Conversation#reset_agent_bot_when_assignee_present).
      conversation.update!(assignee_id: user.id, status: :open)
    end
  end
end
