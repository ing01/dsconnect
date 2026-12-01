# "Fila padrao" no cadastro da Empresa (pedido da Ingrid, 2026-12-01): o cliente
# que chama cai direto nesta Fila, qualquer que seja a caixa de entrada. Toda
# Empresa comeca na Fila "Suporte" da propria conta - inclusive as que ja
# existem, preenchidas aqui. Conta sem Fila "Suporte" deixa o campo vazio, e
# vazio continua usando a Fila da caixa.
class AddDefaultQueueToCompanies < ActiveRecord::Migration[7.2]
  def up
    add_reference :companies, :default_queue, foreign_key: { to_table: :queues, on_delete: :nullify }, index: true

    execute <<~SQL.squish
      UPDATE companies
      SET default_queue_id = suporte.id
      FROM (
        SELECT DISTINCT ON (account_id) id, account_id
        FROM queues
        WHERE LOWER(TRIM(name)) = 'suporte'
        ORDER BY account_id, active DESC, id
      ) suporte
      WHERE suporte.account_id = companies.account_id
    SQL
  end

  def down
    remove_reference :companies, :default_queue, foreign_key: { to_table: :queues }, index: true
  end
end
