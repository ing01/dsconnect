# Exportacao de dados (Configuracoes > Dados > Exportar). A linha e' o pedido de
# exportacao E o registro de auditoria: quem pediu, quando, o que e com quais
# filtros. O arquivo (ActiveStorage) expira, a linha fica - por causa dos dados
# pessoais que saem do sistema (LGPD).
class CreateDataExports < ActiveRecord::Migration[7.1]
  def change
    create_table :data_exports do |t|
      t.references :account, null: false, foreign_key: true
      # `on_delete: :nullify`: apagar o usuario nao pode apagar a auditoria; o
      # nome fica guardado em `requested_by_name`.
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :requested_by_name
      t.string :kind, null: false
      t.jsonb :filters, null: false, default: {}
      t.integer :status, null: false, default: 0 # pending/processing/completed/failed
      t.integer :row_count
      t.text :error_message
      t.datetime :started_at
      t.datetime :completed_at
      t.datetime :expires_at
      t.timestamps
    end
    add_index :data_exports, [:account_id, :created_at]
  end
end
