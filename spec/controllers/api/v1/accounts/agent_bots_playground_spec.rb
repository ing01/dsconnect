require 'rails_helper'

# Testar o Agente de atendimento pela tela: so' conversa com o agente, nada e' gravado.
# O teste roda em segundo plano (o agente pode passar dos 15 s do rack-timeout).
RSpec.describe 'Agent bots: teste do Agente de atendimento', type: :request do
  include ActiveJob::TestHelper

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

  # Pede o teste, roda o job e busca o resultado, como a tela faz.
  def run_playground(**params)
    post url, params: params, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:accepted)
    request_id = response.parsed_body['request_id']
    expect(fetch_result(request_id)['status']).to eq('pending')

    run_enqueued_playground_job
    fetch_result(request_id)
  end

  def fetch_result(request_id)
    get "#{url}_result", params: { request_id: request_id }, headers: admin.create_new_auth_token
    response.parsed_body
  end

  def run_enqueued_playground_job
    job = enqueued_jobs.find { |item| item[:job] == AttendantAgent::PlaygroundJob }
    AttendantAgent::PlaygroundJob.perform_now(*ActiveJob::Arguments.deserialize(job[:args]))
  end

  it 'manda a empresa e o historico ao agente e devolve a resposta' do
    stub = stub_agent(reply: 'Oi!', handoff: { required: false }, actions: [], knowledgeLookups: %w[perfil_da_empresa buscar_regras],
                      meta: { durationMs: 1200 })

    result = run_playground(session_id: 'abc', company_id: company.id, text: 'Como emito nota?',
                            history: [{ role: 'customer', text: 'Oi' }, { role: 'assistant', text: 'Olá' }])

    expect(result['status']).to eq('done')
    expect(result['data']['reply']).to eq('Oi!')
    expect(result['data']['knowledge_lookups']).to eq(%w[perfil_da_empresa buscar_regras])
    expect(result['data']['handoff']).to be_nil
    expect(stub.with do |request|
      body = JSON.parse(request.body)
      request.headers['Authorization'] == 'Bearer segredo' &&
        body['chatId'] == "playground-#{bot.id}-#{admin.id}-abc" && body['text'] == 'Como emito nota?' &&
        body['customer'].slice('company', 'duerulesClient') == { 'company' => 'Serrana', 'duerulesClient' => 'serrana' } &&
        body['history'].pluck('role', 'text') == [%w[customer Oi], %w[assistant Olá]]
    end).to have_been_requested
  end

  it 'mostra a fila do handoff sem mexer em nada' do
    stub_agent(reply: 'Vou transferir', handoff: { required: true, queue: 'suporte', reason: 'pediu' }, actions: ['texto solto'])

    result = nil
    expect { result = run_playground(session_id: 'abc', text: 'Quero um atendente') }.not_to change(Conversation, :count)

    expect(result['data']['handoff_queue']).to eq('id' => queue.id, 'name' => 'Suporte')
    expect(result['data']['handoff']['reason']).to eq('pediu')
    expect(result['data']['actions']).to eq([])
  end

  it 'sem empresa nao manda company nem duerulesClient' do
    stub = stub_agent(reply: 'Qual a empresa?')

    run_playground(session_id: 'abc', text: 'Oi')

    expect(stub.with { |request| JSON.parse(request.body)['customer'].keys.exclude?('duerulesClient') }).to have_been_requested
  end

  it 'erro do agente volta com o motivo' do
    stub_request(:post, agent_url).to_return(status: 401, body: 'token invalido')

    result = run_playground(session_id: 'abc', text: 'Oi')

    expect(result['status']).to eq('error')
    expect(result['error']).to include('401')
  end

  it 'o resultado de um usuario nao aparece para outro' do
    other_admin = create(:user, account: account, role: :administrator)
    post url, params: { session_id: 'abc', text: 'Oi' }, headers: admin.create_new_auth_token, as: :json
    request_id = response.parsed_body['request_id']

    get "#{url}_result", params: { request_id: request_id }, headers: other_admin.create_new_auth_token

    expect(response).to have_http_status(:not_found)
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

  describe 'imagem do cliente' do
    let(:images_url) { "https://agente.test/v1/dsconnect/chats/playground-#{bot.id}-#{admin.id}-abc/images" }

    # Multipart (o arquivo vai junto), como a tela manda quando ha' imagem.
    def run_playground_with_image(file, content_type, text: '')
      post url, params: { session_id: 'abc', text: text, image: fixture_file_upload(Rails.root.join('spec/assets', file), content_type) },
                headers: admin.create_new_auth_token
      response
    end

    it 'manda o link sem login da imagem antes da mensagem e depois apaga o arquivo' do
      image_stub = stub_request(:post, images_url).to_return(status: 200, body: { ok: true, images: 1 }.to_json)
      message_stub = stub_agent(reply: 'Vi o print.')

      expect(run_playground_with_image('sample.png', 'image/png')).to have_http_status(:accepted)
      request_id = response.parsed_body['request_id']
      perform_enqueued_jobs { run_enqueued_playground_job }

      expect(fetch_result(request_id)['data']['reply']).to eq('Vi o print.')
      expect(image_stub.with do |request|
        link = JSON.parse(request.body)['url']
        link.include?('/rails/active_storage/disk/') && link.end_with?('sample.png')
      end).to have_been_requested
      expect(message_stub.with { |request| JSON.parse(request.body)['text'] == '' }).to have_been_requested
      expect(ActiveStorage::Blob.count).to eq(0)
    end

    it 'recusa arquivo que nao e imagem aceita pelo agente' do
      expect(run_playground_with_image('sample.pdf', 'application/pdf')).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to include('PNG')
      expect(ActiveStorage::Blob.count).to eq(0)
    end

    it 'imagem recusada pelo agente volta como erro do teste' do
      stub_request(:post, images_url).to_return(status: 422, body: { error: 'nao e imagem' }.to_json)

      run_playground_with_image('sample.png', 'image/png')
      request_id = response.parsed_body['request_id']
      run_enqueued_playground_job

      expect(fetch_result(request_id)['status']).to eq('error')
      expect(WebMock).not_to have_requested(:post, agent_url)
    end
  end
end
