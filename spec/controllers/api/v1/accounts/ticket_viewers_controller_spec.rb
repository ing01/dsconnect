require 'rails_helper'

RSpec.describe 'Quem esta vendo o ticket', type: :request do
  let(:account) { create(:account) }
  let(:ana) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:bia) { create(:user, account: account, role: :agent, name: 'Bia') }
  let(:ticket) { create(:ticket, ticket_column: create(:ticket_column, team: create(:team, account: account))) }
  let(:path) { "/api/v1/accounts/#{account.id}/tickets/#{ticket.id}/viewers" }

  before { allow(ActionCable.server).to receive(:broadcast) }

  def enter(user)
    post path, headers: user.create_new_auth_token, as: :json
    response.parsed_body['payload'].pluck('id')
  end

  it 'lista quem esta com o ticket aberto e avisa so quando a lista muda' do
    expect(enter(ana)).to eq([ana.id])
    expect(enter(bia)).to eq([ana.id, bia.id])
    enter(bia)

    expect(ActionCable.server).to have_received(:broadcast)
      .with("account_#{account.id}", hash_including(event: 'ticket.viewers_changed')).twice
  end

  it 'tira quem saiu e quem parou de avisar' do
    enter(ana)
    enter(bia)

    delete path, headers: bia.create_new_auth_token, as: :json
    expect(enter(ana)).to eq([ana.id])

    travel_to(2.minutes.from_now) { expect(enter(bia)).to eq([bia.id]) }
  end

  it 'recusa quem nao esta logado e ticket de outra conta' do
    post path, as: :json
    expect(response).to have_http_status(:unauthorized)

    other = create(:ticket)
    post "/api/v1/accounts/#{account.id}/tickets/#{other.id}/viewers", headers: ana.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)
  end
end
