require 'rails_helper'

RSpec.describe 'Conversation Attendance Record API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:outsider) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }
  let(:url) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/attendance_record" }

  it 'shows the saved record' do
    conversation.update!(attendance_record: { 'pedido' => 'Emitir nota', 'message_id' => 1 })

    get url, headers: admin.create_new_auth_token

    expect(response.parsed_body).to include('record' => { 'pedido' => 'Emitir nota' }, 'outdated' => false)
  end

  it 'asks the AI for a new one in the background' do
    expect { post url, headers: admin.create_new_auth_token }.to have_enqueued_job(AiAttendanceReport::SummarizeJob)
    expect(response).to have_http_status(:accepted)
  end

  it 'is only for who can see the conversation' do
    get url, headers: outsider.create_new_auth_token

    expect(response).to have_http_status(:unauthorized)
  end
end
