require 'rails_helper'

RSpec.describe 'AI Attendance Reports API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/ai_attendance_reports" }

  before do
    bot = create(:agent_bot, account: account, bot_type: :attendant, outgoing_url: 'http://agente.test')
    conversation = create(:conversation, account: account)
    create(:message, account: account, inbox: conversation.inbox, conversation: conversation,
                     message_type: :outgoing, content: 'Olá', sender: bot)
  end

  it 'refuses an agent without the report permission' do
    get url, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:unauthorized)
  end

  it 'lists the conversations with the totals' do
    get url, headers: admin.create_new_auth_token

    expect(response.parsed_body['meta']['count']).to eq(1)
    expect(response.parsed_body['summary']['total']).to eq(1)
    expect(response.parsed_body['payload'].first).not_to have_key('sort_at')
  end

  it 'returns the whole conversation only when the AI attended it' do
    attended = account.conversations.first
    other = create(:conversation, account: account)

    get "#{url}/#{attended.display_id}", headers: admin.create_new_auth_token
    expect(response.parsed_body['messages'].pluck('role', 'content')).to include(%w[ai Olá])

    get "#{url}/#{other.display_id}", headers: admin.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end

  it 'exports the spreadsheet and the PDF' do
    get "#{url}/export", params: { format_type: 'xlsx' }, headers: admin.create_new_auth_token
    expect(response.headers['Content-Disposition']).to include('atendimentos-ia-', '.xlsx')

    get "#{url}/export", params: { format_type: 'pdf' }, headers: admin.create_new_auth_token
    expect(response.body).to start_with('%PDF')
  end
end
