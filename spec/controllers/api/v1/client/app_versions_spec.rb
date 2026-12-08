require 'rails_helper'

RSpec.describe 'Api::V1::Client::AppVersions', type: :request do
  describe 'GET /api/v1/client/app_version' do
    before do
      allow(GlobalConfigService).to receive(:load).and_call_original
      allow(GlobalConfigService).to receive(:load).with('MOBILE_APP_LATEST_VERSION', '').and_return('1.0.140')
      allow(GlobalConfigService).to receive(:load).with('MOBILE_APP_MIN_VERSION', '').and_return('1.0.137')
    end

    it 'answers without any login, so the app can ask before signing in' do
      get '/api/v1/client/app_version', params: { platform: 'android', version: '1.0.136' }, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include('update_available' => true, 'update_required' => true,
                                              'latest_version' => '1.0.140')
      expect(response.parsed_body['store_url']).to include('play.google.com')
    end

    it 'says there is nothing to update when the app is current' do
      get '/api/v1/client/app_version', params: { platform: 'android', version: '1.0.140' }, as: :json

      expect(response.parsed_body).to include('update_available' => false, 'update_required' => false)
    end
  end
end
