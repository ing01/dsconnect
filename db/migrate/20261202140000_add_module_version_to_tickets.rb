# Desenvolvimento: o modulo e a versao em que o ticket filho foi concluido (texto livre, ex.:
# "DS Vendas: 2026.12.3"). Pedida ao enviar o ticket para o Finalizado e copiada para o ticket pai.
class AddModuleVersionToTickets < ActiveRecord::Migration[7.1]
  def change
    add_column :tickets, :module_version, :string
  end
end
