require 'rails_helper'

RSpec.describe 'Ticket activity origin', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:column) { create(:ticket_column, team: create(:team, account: account)) }
  let(:ticket) { create(:ticket, account: account, team: column.team, ticket_column: column) }
  let(:powershell) { 'Mozilla/5.0 (Windows NT; Windows NT 10.0; pt-BR) WindowsPowerShell/5.1' }

  def change_title(headers)
    patch "/api/v1/accounts/#{account.id}/tickets/#{ticket.id}",
          params: { ticket: { title: 'Novo titulo' } }, headers: headers, as: :json
  end

  def activities_as(user)
    get "/api/v1/accounts/#{account.id}/tickets/#{ticket.id}/activities", headers: user.create_new_auth_token, as: :json
    response.parsed_body.find { |activity| activity['activity_type'] == 'title_changed' }
  end

  it 'records the access token and the program used' do
    change_title('api_access_token' => admin.access_token.token, 'User-Agent' => powershell)

    origin = ticket.ticket_activities.title_changed.last.meta['request']
    expect(origin).to include('via' => 'access_token', 'client' => 'powershell')
    expect(origin['ip']).to be_present
  end

  it 'shows the IP to administrators only' do
    change_title(admin.create_new_auth_token.merge('User-Agent' => 'Mozilla/5.0 Chrome'))

    for_admin = activities_as(admin)
    expect(for_admin['request_origin']).to include('via' => 'session', 'client' => 'browser', 'ip' => '127.0.0.1')
    expect(for_admin['meta']).not_to have_key('request')
    expect(activities_as(agent)['request_origin'].keys).to contain_exactly('via', 'client')
  end

  it 'records the integration key' do
    key = TicketApiKey.create!(account: account)

    patch "/api/v1/integrations/tickets/#{ticket.id}",
          params: { observation: 'Pela integracao' }, headers: { 'X-Ticket-Api-Key' => key.token }, as: :json

    expect(response).to have_http_status(:success)
    expect(ticket.ticket_activities.observation_changed.last.meta['request']).to include('via' => 'integration_key')
  end
end
