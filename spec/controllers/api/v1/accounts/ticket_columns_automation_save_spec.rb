require 'rails_helper'

# Salvar um Estagio com a automacao da tela (Mudar o status + Mover o ticket pai) respondia 500.
RSpec.describe 'Ticket Columns API: salvar automacao do Estagio', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:team) { create(:team, account: account) }
  let(:other_team) { create(:team, account: account) }
  let(:target) { create(:ticket_column, team: other_team, name: 'GAP liberado') }
  let(:column) { create(:ticket_column, team: team, name: 'Teste') }

  let(:payload) do
    {
      ticket_column: {
        name: 'Teste',
        automations_enabled: true,
        require_assignee: true,
        require_due_date: false,
        automation_actions: [
          { type: 'set_status', value: 'closed' },
          { type: 'move_parent_to_column', value: { team_id: other_team.id, ticket_column_id: target.id } }
        ]
      }
    }
  end

  def save_stage
    patch "/api/v1/accounts/#{account.id}/teams/#{team.id}/ticket_columns/#{column.id}",
          params: payload, headers: administrator.create_new_auth_token, as: :json
  end

  it 'grava as acoes e devolve o Estagio' do
    save_stage

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['automation_actions'].pluck('type')).to eq(%w[set_status move_parent_to_column])
    expect(column.reload.automations_enabled).to be true
  end

  it 'grava com tickets dentro do Estagio' do
    create_list(:ticket, 2, account: account, team: team, ticket_column: column)

    save_stage

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['tickets'].size).to eq(2)
  end
end
