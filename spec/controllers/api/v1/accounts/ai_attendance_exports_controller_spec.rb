require 'rails_helper'

RSpec.describe 'AI Attendance Exports API', type: :request do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:other_admin) { create(:user, account: account, role: :administrator) }
  let(:url) { "/api/v1/accounts/#{account.id}/ai_attendance_exports" }

  before do
    bot = create(:agent_bot, account: account, bot_type: :attendant, outgoing_url: 'http://agente.test')
    conversation = create(:conversation, account: account)
    create(:message, account: account, inbox: conversation.inbox, conversation: conversation,
                     message_type: :outgoing, content: 'Olá', sender: bot)
  end

  def request_export(format, user = admin, **extra)
    perform_enqueued_jobs(only: DataExports::GenerateJob) do
      post url, params: { file_format: format, **extra }, headers: user.create_new_auth_token, as: :json
    end
    response.parsed_body['id']
  end

  it 'builds the PDF in the background and delivers it' do
    id = request_export('pdf')

    get "#{url}/#{id}", headers: admin.create_new_auth_token
    expect(response.parsed_body['status']).to eq('completed')

    get "#{url}/#{id}/download", headers: admin.create_new_auth_token
    expect(response.headers['Content-Disposition']).to include('atendimentos-ia-', '.pdf')
    expect(response.body).to start_with('%PDF')
  end

  it 'builds the spreadsheet too' do
    id = request_export('xlsx')

    get "#{url}/#{id}/download", headers: admin.create_new_auth_token

    expect(response.headers['Content-Disposition']).to include('.xlsx')
  end

  it 'keeps each export to whoever asked for it, out of the data page' do
    id = request_export('pdf')

    get "#{url}/#{id}", headers: other_admin.create_new_auth_token
    expect(response).to have_http_status(:not_found)

    get "/api/v1/accounts/#{account.id}/data_exports", headers: admin.create_new_auth_token
    expect(response.parsed_body['payload']).to be_empty
  end

  it 'reports the limit instead of failing silently' do
    stub_const('AiAttendanceReport::Builder::MAX_TRANSCRIPTS', 0)
    id = request_export('pdf', include_messages: true)

    get "#{url}/#{id}", headers: admin.create_new_auth_token

    expect(response.parsed_body).to include('status' => 'failed')
    expect(response.parsed_body['error_message']).to include('0')
  end
end
