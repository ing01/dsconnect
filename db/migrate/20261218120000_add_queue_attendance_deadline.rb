# Prazo para ser atendido na fila humana: quando entrou, quando vence e os
# minutos por prioridade de cada Fila (vazio = padrao do ServiceQueue).
class AddQueueAttendanceDeadline < ActiveRecord::Migration[7.1]
  def up
    add_column :conversations, :queue_entered_at, :datetime
    add_column :conversations, :queue_due_at, :datetime
    add_column :queues, :attendance_targets, :jsonb, default: {}, null: false

    # Quem ja esta esperando: conta da devolucao (ou da abertura), em horas corridas.
    # status 0 = aberta; priority 0..3 = baixa, media, alta, urgente.
    execute <<~SQL.squish
      UPDATE conversations
      SET queue_entered_at = COALESCE(requeued_at, created_at),
          queue_due_at = COALESCE(requeued_at, created_at) + (
            CASE priority WHEN 3 THEN 15 WHEN 2 THEN 30 WHEN 0 THEN 120 ELSE 60 END
          ) * INTERVAL '1 minute'
      WHERE status = 0 AND assignee_id IS NULL AND queue_id IS NOT NULL
    SQL
  end

  def down
    remove_column :conversations, :queue_entered_at
    remove_column :conversations, :queue_due_at
    remove_column :queues, :attendance_targets
  end
end
