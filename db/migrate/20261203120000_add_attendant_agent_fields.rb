# Agente de atendimento (servico externo que responde o cliente pelo DSConnect):
# - agent_bots.auth_token: o token fixo que o DSConnect manda no `Authorization: Bearer`
#   ao chamar o agente. Quem entrega e' a equipe do agente; fica criptografado.
# - companies.duerules_client: o nome da empresa exatamente como esta no DueRules,
#   para o agente consultar a base de conhecimento certa. Nao da para deduzir.
class AddAttendantAgentFields < ActiveRecord::Migration[7.1]
  def change
    add_column :agent_bots, :auth_token, :string
    add_column :companies, :duerules_client, :string
  end
end
