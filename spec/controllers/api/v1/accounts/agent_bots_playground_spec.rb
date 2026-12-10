require 'rails_helper'

# Testar o Agente de atendimento pela tela: so' conversa com o agente, nada e' gravado.
RSpec.describe 'Agent bots: teste do Agente de atendimento', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:team) { create(:team, account: account) }
  let!(:queue) { ServiceQueue.create!(account: account, team: team, name: 'Suporte') }
  let(:company) { create(:company, account: account, name: 'Serrana', duerules_client: 'serrana') }
  let(:bot) do
    create(:agent_bot, account: account, bot_type: 'attendant', outgoing_url: 'https://agente.test', auth_token: 'segredo')
  end
  let(:url) { "/api/v1/accounts/#{account.id}/agent_bots/#{bot.id}/playground" }
  let(:agent_url) { 'https://agente.test/v1/dsconnect/messages' }

  def stub_agent(body)
    stub_request(:post, agent_url).to_return(status: 200, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  it 'manda a empresa e o historico ao agente e devolve a resposta' do
    stub = stub_agent(reply: 'Oi!', handoff: { required: false }, actions: [], knowledgeLookups: %w[perfil_da_empresa buscar_regras],
                      meta: { durationMs: 1200 })

    post url, params: { session_id: 'abc', company_id: company.id, text: 'Como emito nota?',
                        history: [{ role: 'customer', text: 'Oi' }, { role: 'assistant', text: 'Olá' }] },
              headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['reply']).to eq('Oi!')
    expect(response.parsed_body['knowledge_lookups']).to eq(%w[perfil_da_empresa buscar_regras])
    expect(response.parsed_body['handoff']).to be_nil
    expect(stub.with do |request|
      body = JSON.parse(request.body)
      request.headers['Authorization'] == 'Bearer segredo' &&
        body['chatId'] == "playground-#{bot.id}-#{admin.id}-abc" && body['text'] == 'Como emito nota?' &&
        body['customer'].slice('company', 'duerulesClient') == { 'company' => 'Serrana', 'duerulesClient' => 'serrana' } &&
        body['history'].pluck('role', 'text') == [%w[customer Oi], %w[assistant Olá]]
    end).to have_been_requested
  end

  it 'mostra a fila do handoff sem mexer em nada' do
    stub_agent(reply: 'Vou transferir', handoff: { required: true, queue: 'suporte', reason: 'pediu' }, actions: [])

    expect do
      post url, params: { session_id: 'abc', text: 'Quero um atendente' }, headers: admin.create_new_auth_token, as: :json
    end.not_to change(Conversation, :count)

    expect(response.parsed_body['handoff_queue']).to eq('id' => queue.id, 'name' => 'Suporte')
    expect(response.parsed_body['handoff']['reason']).to eq('pediu')
  end

  it 'sem empresa nao manda company nem duerulesClient' do
    stub = stub_agent(reply: 'Qual a empresa?')

    post url, params: { session_id: 'abc', text: 'Oi' }, headers: admin.create_new_auth_token, as: :json

    expect(stub.with { |request| JSON.parse(request.body)['customer'].keys.exclude?('duerulesClient') }).to have_been_requested
  end

  it 'erro do agente vira 422 com o motivo' do
    stub_request(:post, agent_url).to_return(status: 401, body: 'token invalido')

    post url, params: { session_id: 'abc', text: 'Oi' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('401')
  end

  it 'limpa a sessao no agente' do
    stub = stub_request(:post, "https://agente.test/v1/dsconnect/chats/playground-#{bot.id}-#{admin.id}-abc/reset")

    post "#{url}_reset", params: { session_id: 'abc' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(stub).to have_been_requested
  end

  it 'so administrador testa' do
    post url, params: { session_id: 'abc', text: 'Oi' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'recusa bot que nao e Agente de atendimento' do
    webhook = create(:agent_bot, account: account)

    post "/api/v1/accounts/#{account.id}/agent_bots/#{webhook.id}/playground", params: { session_id: 'abc', text: 'Oi' },
                                                                               headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end
end
