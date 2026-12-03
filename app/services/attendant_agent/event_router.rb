# Liga os eventos da conversa ao Agente de atendimento (chamado pelo AgentBotListener).
module AttendantAgent::EventRouter
  module_function

  def message_created(message)
    conversation = message.conversation
    return if conversation.blank? || message.private?

    if message.incoming?
      AttendantAgent::ReplyJob.perform_later(message) if AttendantAgent::Holding.candidate?(conversation)
    elsif human_reply?(message) && AttendantAgent::Holding.holding?(conversation)
      AttendantAgent::ReleaseJob.perform_later(conversation, message.sender)
    end
  end

  def conversation_resolved(conversation)
    bot = AttendantAgent::Holding.inbox_bot(conversation.inbox)
    AttendantAgent::ResetJob.perform_later(bot, conversation.id) if bot
  end

  def human_reply?(message)
    message.outgoing? && message.sender_type == 'User' && message.content_attributes.to_h['automation_rule_id'].blank?
  end
end
