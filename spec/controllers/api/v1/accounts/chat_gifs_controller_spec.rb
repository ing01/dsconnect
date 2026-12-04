require 'rails_helper'

RSpec.describe 'Api::V1::Accounts::ChatGifs' do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }

  describe 'GET /api/v1/accounts/:account_id/chat_gifs' do
    it 'requires login' do
      get "/api/v1/accounts/#{account.id}/chat_gifs"
      expect(response).to have_http_status(:unauthorized)
    end

    it 'says the bank is not configured when there is no key' do
      allow(ChatGifs::GiphyClient).to receive(:configured?).and_return(false)
      get "/api/v1/accounts/#{account.id}/chat_gifs", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['configured']).to be false
    end

    it 'returns the search result' do
      allow(ChatGifs::GiphyClient).to receive(:configured?).and_return(true)
      allow_any_instance_of(ChatGifs::GiphyClient).to receive(:search) # rubocop:disable RSpec/AnyInstance
        .with(query: 'gato', offset: nil).and_return({ items: [{ id: 'a' }], next_offset: 24 })
      get "/api/v1/accounts/#{account.id}/chat_gifs", params: { q: 'gato' }, headers: agent.create_new_auth_token, as: :json
      expect(response.parsed_body['payload']).to eq([{ 'id' => 'a' }])
      expect(response.parsed_body['next_offset']).to eq(24)
    end

    it 'answers 502 when Giphy fails' do
      allow(ChatGifs::GiphyClient).to receive(:configured?).and_return(true)
      allow_any_instance_of(ChatGifs::GiphyClient).to receive(:search).and_raise(ChatGifs::GiphyClient::Error) # rubocop:disable RSpec/AnyInstance
      get "/api/v1/accounts/#{account.id}/chat_gifs", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:bad_gateway)
    end
  end
end
