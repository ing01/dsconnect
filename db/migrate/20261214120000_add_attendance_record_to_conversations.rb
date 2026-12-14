# Ficha do atendimento (motivo, o que foi feito, resolucao...) gerada pela IA. Coluna
# propria, e nao `additional_attributes`: aquele campo vai nos eventos em tempo real,
# que tambem chegam ao widget do cliente.
class AddAttendanceRecordToConversations < ActiveRecord::Migration[7.1]
  def change
    add_column :conversations, :attendance_record, :jsonb
  end
end
