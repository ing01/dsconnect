# Prazo da conversa que espera um agente. O relogio liga quando ela entra na fila
# humana (aberta, com Fila e sem responsavel; com o bot ela fica Pendente e nao
# conta) e para quando um agente assume. Conta so' dentro do expediente do Time
# da Fila, quando ele tem um cadastrado.
module QueueAttendanceDeadline
  extend ActiveSupport::Concern

  included do
    # `before_create`/`before_update`, e nao `before_save`: o status de conversa nova
    # so' e decidido no `before_create`, e responsavel e Fila ainda mudam antes.
    before_create :sync_queue_deadline
    before_update :sync_queue_deadline
  end

  private

  def sync_queue_deadline
    return assign_attributes(queue_entered_at: nil, queue_due_at: nil) unless waiting_for_agent?

    entering = queue_entered_at.blank?
    self.queue_entered_at = Time.current if entering
    return unless entering || queue_due_at.blank? || priority_changed? || queue_id_changed?

    self.queue_due_at = queue_deadline
  end

  def waiting_for_agent?
    open? && queue_id.present? && assignee_id.blank?
  end

  # Trocar prioridade ou Fila muda o prazo, mas conta desde a mesma entrada.
  def queue_deadline
    Tickets::Sla::DeadlineCalculator.new(
      team: queue.team,
      start_time: queue_entered_at,
      threshold_seconds: queue.attendance_minutes(priority) * 60
    ).deadline
  end
end
