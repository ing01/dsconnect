# A prioridade e a complexidade que o Agente de atendimento analisou. Vem na resposta:
#   "classification": { "priority": "low|medium|high|urgent", "complexityId": 3 }
# Grava a prioridade na conversa e as duas no chamado do atendimento. So' e' chamado
# enquanto a conversa esta com o agente: ajuste feito depois por uma pessoa nao e'
# sobrescrito. Valor ausente ou invalido nao muda nada (nada de "media" por padrao).
class AttendantAgent::Classification
  pattr_initialize [:conversation!, :bot!, :data!]

  def apply
    return unless data.is_a?(Hash)

    apply_to_conversation
    apply_to_ticket
  end

  private

  def apply_to_conversation
    return if priority.blank? || conversation.priority == priority

    # A atividade "mudou a prioridade" sai com o nome do robo.
    conversation.activity_actor_name = bot.name
    conversation.update!(priority: priority)
  end

  def apply_to_ticket
    ticket = AttendantAgent::TicketActions.current_ticket(conversation)
    return if ticket.blank?

    attributes = { priority: priority, ticket_complexity: complexity_for(ticket) }.compact
    ticket.update!(attributes) if attributes.any?
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.warn("[AttendantAgent] conversa #{conversation.id}: classificacao do chamado #{ticket.id} recusada: #{e.message}")
  end

  # Aceita tambem os nomes em portugues, como a prioridade do chamado.
  def priority
    name = AttendantAgent::Handoff.normalize(data.with_indifferent_access[:priority])
    return name if AttendantAgent::TicketActions::PRIORITIES.include?(name)

    AttendantAgent::TicketActions::PRIORITY_NAMES[name]
  end

  def complexity_for(ticket)
    id = data.with_indifferent_access.values_at(:complexityId, :complexity_id).compact.first
    complexity = conversation.account.ticket_complexities.find_by(id: id) if id
    complexity if complexity&.available_for_team?(ticket.team_id)
  end
end
