require 'rails_helper'

RSpec.describe 'Conversations waiting on me API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }

  describe 'GET /api/v1/accounts/{account.id}/conversations/waiting_on_me' do
    it 'exige login' do
      get "/api/v1/accounts/#{account.id}/conversations/waiting_on_me"

      expect(response).to have_http_status(:unauthorized)
    end

    it 'devolve as conversas em que o cliente espera a resposta do agente' do
      create(:inbox_member, user: agent, inbox: inbox)
      conversation = create(:conversation, account: account, inbox: inbox, assignee: agent,
                                           agent_last_seen_at: 10.minutes.ago)
      create(:message, account: account, inbox: inbox, conversation: conversation,
                       message_type: :incoming, created_at: 2.minutes.ago)

      get "/api/v1/accounts/#{account.id}/conversations/waiting_on_me",
          headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['payload'].pluck('id')).to eq([conversation.display_id])
    end
  end
end
