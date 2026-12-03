require 'rails_helper'

# A tela do ticket decide se pergunta o modulo e a versao pelo tipo do Estagio, e le a lista enxuta.
RSpec.describe 'Ticket Columns API: tipo do Estagio na lista', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:team) { create(:team, account: account) }

  it 'diz qual Estagio e o Finalizado' do
    final = team.ticket_columns.find_by(kind: 'completed') || create(:ticket_column, team: team, kind: 'completed')
    common = create(:ticket_column, team: team, name: 'Compilar')

    get "/api/v1/accounts/#{account.id}/teams/#{team.id}/ticket_columns",
        headers: agent.create_new_auth_token, as: :json

    kinds = response.parsed_body.to_h { |column| [column['id'], column['kind']] }
    expect(kinds[final.id]).to eq('completed')
    expect(kinds[common.id]).to eq('normal')
  end
end
