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
    return unless bot

    AttendantAgent::ResetJob.perform_later(bot, conversation.id)
    # A ficha do que a IA atendeu fecha com a resolucao, inclusive o que a equipe fez.
    return unless conversation.messages.exists?(sender_type: 'AgentBot', sender_id: bot.id)

    AiAttendanceReport::SummarizeJob.set(wait: 30.seconds).perform_later(conversation)
  end

  def human_reply?(message)
    message.outgoing? && message.sender_type == 'User' && message.content_attributes.to_h['automation_rule_id'].blank?
  end
end
