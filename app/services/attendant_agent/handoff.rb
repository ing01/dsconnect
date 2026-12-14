# O agente pediu uma pessoa (ou falhou): a conversa sai dele e entra na fila.
#
# A fila e' a que o agente indicou pelo nome (ex.: "suporte"), comparada sem acento e
# sem diferenca de maiuscula. Se nao existir: a Fila padrao do bot, depois a da Empresa
# ou da caixa, depois a Fila geral da conta. Entrar na fila dispara a distribuicao.
class AttendantAgent::Handoff
  # `signals`: o que se sabe sobre a falha/duvida da IA (guardrail, understood, failed).
  pattr_initialize [:conversation!, :bot!, :queue_name, :reason, :signals]

  # Nomes comparados sem acento, maiuscula ou espaco sobrando ("Suporte " = "suporte").
  def self.normalize(text)
    I18n.transliterate(text.to_s).downcase.squish
  end

  def perform
    queue = target_queue
    handed_off = conversation.with_lock do
      next false unless AttendantAgent::Holding.holding?(conversation)

      conversation.update!(handoff_attributes(queue))
      true
    end
    return false unless handed_off

    after_handoff(queue)
    true
  end

  private

  def handoff_attributes(queue)
    attributes = { assignee_agent_bot: nil, status: :open }
    attributes[:waiting_since] = Time.current if conversation.waiting_since.blank?
    if queue
      attributes[:queue_id] = queue.id
      attributes[:team_id] = queue.team_id if queue.team_id.present?
    end
    attributes
  end

  def after_handoff(queue)
    conversation.dispatch_bot_handoff_event
    # Mesma fila de antes nao dispara a distribuicao sozinha (ela olha a troca de fila).
    ::Queues::AutoAssignJob.perform_later(conversation) if queue && !conversation.saved_change_to_queue_id? && conversation.assignee_id.blank?
    move_ticket_to_queue_stage
    post_note(queue)
    # A ficha do atendimento vai em seguida, em outra nota (a IA leva alguns segundos).
    AiAttendanceReport::SummarizeJob.set(queue: :default).perform_later(conversation, post_note: true)
  end

  # O chamado do atendimento vai para o "Estagio ao passar para o suporte" do robo. Chamado
  # que ja tem responsavel nao e' mexido: alguem esta trabalhando nele. Uma exigencia do
  # estagio que o chamado nao cumpra nao pode travar o handoff.
  def move_ticket_to_queue_stage
    ticket = AttendantAgent::TicketActions.current_ticket(conversation)
    return if ticket.blank? || ticket.assignee_id.present?

    column = ticket.team.ticket_columns.find_by(id: bot.attendant_setting_id('handoff_column_id'))
    return if column.blank? || ticket.ticket_column_id == column.id

    ticket.move_to!(ticket_column: column, position: (column.tickets.maximum(:position) || -1) + 1)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
  end

  def target_queue
    queues = conversation.account.queues.active
    by_name(queues) ||
      queues.find_by(id: bot.attendant_setting_id('default_queue_id')) ||
      conversation.routing_default_queue ||
      queues.find_by(id: conversation.account.helpdesk_default_queue_id)
  end

  def by_name(queues)
    wanted = self.class.normalize(queue_name)
    return if wanted.blank?

    queues.detect { |queue| self.class.normalize(queue.name) == wanted }
  end

  # Nota interna para quem pegar a conversa: por que o agente passou adiante.
  def post_note(queue)
    lines = [I18n.t('conversations.attendant_agent.handoff', queue: queue&.name || I18n.t('conversations.attendant_agent.no_queue'))]
    lines << I18n.t('conversations.attendant_agent.requested_queue', queue: queue_name) if queue_name.present? && !matched?(queue)
    lines << I18n.t('conversations.attendant_agent.reason', reason: reason) if reason.present?
    conversation.messages.create!(
      account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :outgoing,
      private: true, sender: bot, content: lines.join("\n"), content_attributes: { attendant_agent: note_data(queue) }
    )
  end

  # O mesmo que a nota diz, em campos: e' o que o relatorio de atendimentos da IA le.
  def note_data(queue)
    { event: 'handoff', queue: queue&.name, reason: reason.presence }.merge(signals.to_h).compact
  end

  def matched?(queue)
    queue.present? && self.class.normalize(queue.name) == self.class.normalize(queue_name)
  end
end
