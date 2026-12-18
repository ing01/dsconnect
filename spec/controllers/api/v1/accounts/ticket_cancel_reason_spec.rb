require 'rails_helper'

# O motivo do cancelamento tambem e' exigido e gravado quando se cancela pela Transferencia.
RSpec.describe 'Motivo do cancelamento do ticket', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:team) { create(:team, account: account) }
  let(:column) { create(:ticket_column, team: team) }
  let(:ticket) { create(:ticket, account: account, team: team, ticket_column: column) }

  def transfer(attributes)
    patch "/api/v1/accounts/#{account.id}/tickets/#{ticket.id}/transfer",
          params: { ticket: { team_id: team.id, ticket_column_id: column.id, status: 'cancelled' }.merge(attributes) },
          headers: admin.create_new_auth_token, as: :json
  end

  it 'recusa cancelar pela transferencia sem motivo' do
    transfer({})

    expect(response).to have_http_status(:unprocessable_entity)
    expect(ticket.reload).not_to be_cancelled
  end

  it 'grava o motivo e o devolve no detalhe' do
    transfer(cancel_reason: ' Cliente desistiu ')

    expect(response).to have_http_status(:success)
    expect(ticket.reload.close_reason).to eq('Cliente desistiu')
    expect(response.parsed_body['close_reason']).to eq('Cliente desistiu')
  end
end
