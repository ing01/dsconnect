require 'rails_helper'

# Bot do tipo Agente de atendimento: o token e' gravado mas nunca volta para a tela.
RSpec.describe 'Agent bots: Agente de atendimento', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:base) { "/api/v1/accounts/#{account.id}/agent_bots" }

  def create_bot(extra = {})
    post base, params: { name: 'Agente', bot_type: 'attendant', outgoing_url: 'https://agente.test', auth_token: 'segredo',
                         bot_config: { timeout_seconds: '20', default_queue_id: '' } }.merge(extra),
               headers: admin.create_new_auth_token, as: :json
    AgentBot.find(response.parsed_body['id'])
  end

  it 'grava o token sem devolver' do
    bot = create_bot

    expect(response).to have_http_status(:success)
    expect(bot).to be_attendant
    expect(bot.auth_token).to eq('segredo')
    expect(bot.attendant_timeout).to eq(20)
    expect(bot.attendant_setting_id('default_queue_id')).to be_nil
    expect(response.body).not_to include('segredo')
    expect(response.parsed_body['auth_token_configured']).to be true
  end

  it 'token em branco na edicao mantem o atual; preenchido troca' do
    bot = create_bot

    patch "#{base}/#{bot.id}", params: { name: 'Agente 2', auth_token: '' }, headers: admin.create_new_auth_token, as: :json
    expect(bot.reload.auth_token).to eq('segredo')

    patch "#{base}/#{bot.id}", params: { auth_token: 'novo' }, headers: admin.create_new_auth_token, as: :json
    expect(bot.reload.auth_token).to eq('novo')
  end

  it 'exige o endereco do agente' do
    post base, params: { name: 'Agente', bot_type: 'attendant', outgoing_url: '' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'tempo de espera fica entre 5 e 120, e 30 quando vazio' do
    expect(build(:agent_bot, bot_config: { 'timeout_seconds' => '999' }).attendant_timeout).to eq(120)
    expect(build(:agent_bot, bot_config: {}).attendant_timeout).to eq(30)
  end
end
