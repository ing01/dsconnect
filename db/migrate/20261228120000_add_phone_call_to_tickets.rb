# Marca o ticket que e' para atendimento por telefone (Suporte). Um booleano simples:
# o ticket continua sendo o mesmo, so' ganha um selo e um filtro.
class AddPhoneCallToTickets < ActiveRecord::Migration[7.0]
  def change
    add_column :tickets, :phone_call, :boolean, default: false, null: false
    # Parcial: so' os marcados entram no indice, que sao poucos perto do total, e e'
    # exatamente o que o filtro "so ligacoes" procura.
    add_index :tickets, [:account_id, :team_id], where: 'phone_call', name: 'index_tickets_on_account_and_team_phone_call'
  end
end
