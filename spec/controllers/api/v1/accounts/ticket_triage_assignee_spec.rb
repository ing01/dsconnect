require 'rails_helper'

# Triagem: ao encaminhar, o responsavel pode ja ser escolhido.
RSpec.describe 'Ticket triage: responsavel', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:member) { create(:user, account: account, role: :agent) }
  let(:team) { create(:team, account: account) }
  let(:column) { create(:ticket_column, team: team) }
  let(:ticket) { create(:ticket, account: account, team: team, ticket_column: column, pending_triage: true) }

  before { create(:team_member, team: team, user: member) }

  def approve(extra = {})
    patch "/api/v1/accounts/#{account.id}/tickets/#{ticket.id}/approve_triage",
          params: { team_id: team.id, ticket_column_id: column.id }.merge(extra),
          headers: administrator.create_new_auth_token, as: :json
  end

  it 'atribui o responsavel escolhido' do
    approve(assignee_id: member.id)

    expect(response).to have_http_status(:success)
    expect(ticket.reload.assignee).to eq(member)
    expect(ticket.pending_triage).to be false
  end

  it 'sem responsavel, encaminha como antes' do
    approve

    expect(response).to have_http_status(:success)
    expect(ticket.reload.assignee).to be_nil
  end

  it 'recusa quem nao e da Mesa, e o chamado continua na triagem' do
    outsider = create(:user, account: account, role: :agent)

    approve(assignee_id: outsider.id)

    expect(response).to have_http_status(:not_found)
    expect(ticket.reload.pending_triage).to be true
  end
end
