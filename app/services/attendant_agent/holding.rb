# Quando uma conversa esta com o Agente de atendimento.
#
# Liga-se por caixa de entrada: a caixa escolhe o bot do tipo "Agente de atendimento"
# em Configuracoes > Caixas de entrada > Bot. Caixa sem esse bot nao passa pelo agente.
# Enquanto o agente conversa, a conversa fica Pendente, sem fila e sem atendente; ela so'
# entra na fila quando o agente pede uma pessoa (AttendantAgent::Handoff).
module AttendantAgent::Holding
  module_function

  # O bot de Agente de atendimento ativo na caixa, se houver.
  def inbox_bot(inbox)
    return unless inbox&.agent_bot_inbox&.active?

    bot = inbox.agent_bot
    bot if bot&.attendant?
  end

  # A conversa esta com o agente agora.
  def holding?(conversation)
    conversation.pending? && conversation.assignee_id.blank? && conversation.assignee_agent_bot&.attendant? == true
  end

  # Conversa nova que o agente vai atender: ela nao entra na fila ao nascer.
  def takes_new?(conversation)
    return false if conversation.assignee_id.present? || conversation.campaign_id.present?
    return false if conversation.contact&.blocked?

    inbox_bot(conversation.inbox).present?
  end

  # A mensagem do cliente deve ir ao agente: conversa com ele, ou que voltou a ficar
  # pendente sem ninguem (cliente escreveu de novo numa conversa resolvida).
  def candidate?(conversation)
    return false unless conversation.pending? && conversation.assignee_id.blank?
    return false if conversation.additional_attributes.to_h['agent_initiated'].present?
    return conversation.assignee_agent_bot.attendant? if conversation.assignee_agent_bot.present?

    inbox_bot(conversation.inbox).present?
  end

  # A fila em que a conversa fica enquanto o agente atende (bot_config
  # `holding_queue_id`, ex.: "IA & Triagem"). Nenhuma: a conversa fica sem fila.
  # Enquanto o agente atende a conversa e Pendente, e a distribuicao a ignora.
  def holding_queue(bot)
    return if bot.blank?

    queue = bot.account&.queues&.find_by(id: bot.attendant_setting_id('holding_queue_id'))
    queue if queue&.active?
  end

  # Fila (e Mesa dela) para quem o agente esta atendendo.
  def holding_attributes(bot)
    queue = holding_queue(bot)
    return { queue_id: nil } if queue.blank?

    { queue_id: queue.id, team_id: queue.team_id }.compact
  end

  # Confirma (e, na conversa reaberta, devolve ao agente) antes de chamar. A fila que
  # ficou gravada do atendimento anterior sai (vale a fila de espera do agente, se
  # houver), senao a conversa apareceria na fila antiga enquanto o agente conversa.
  def claim(conversation)
    conversation.with_lock do
      next unless candidate?(conversation)
      next conversation.assignee_agent_bot if conversation.assignee_agent_bot.present?

      bot = inbox_bot(conversation.inbox)
      conversation.update!(assignee_agent_bot: bot, **holding_attributes(bot))
      bot
    end
  end
end
