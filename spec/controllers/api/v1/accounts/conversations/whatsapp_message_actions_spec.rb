require 'rails_helper'

# Apagar e editar no WhatsApp (UAZAPI): a mensagem continua no DSConnect.
RSpec.describe 'Apagar e editar mensagem no WhatsApp', type: :request do
  let(:channel) do
    allow_any_instance_of(Whatsapp::Providers::WhatsappUazapiService).to receive(:setup_webhook!) # rubocop:disable RSpec/AnyInstance
    create(:channel_whatsapp, provider: 'uazapi', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'token' => 'segredo', 'base_url' => 'https://uaz.test' })
  end
  let(:account) { channel.account }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana') }
  let(:conversation) { create(:conversation, inbox: channel.inbox, account: account) }
  let!(:message) do
    create(:message, conversation: conversation, account: account, inbox: channel.inbox, sender: admin,
                     message_type: :outgoing, content: 'preco 10', source_id: 'AAA')
  end
  let(:url) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/messages/#{message.id}" }
  let(:ok) { { status: 200, body: '{}', headers: { 'Content-Type' => 'application/json' } } }

  it 'apaga no WhatsApp e mantem o texto aqui' do
    request = stub_request(:post, 'https://uaz.test/message/delete').with(body: { id: 'AAA' }.to_json).to_return(ok)

    delete url, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(request).to have_been_requested
    expect(message.reload.content).to eq('preco 10')
    expect(message.content_attributes['deleted_on_whatsapp']).to be(true)
  end

  it 'nao marca como apagada se o WhatsApp recusar' do
    stub_request(:post, 'https://uaz.test/message/delete').to_return(status: 404)

    delete url, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(message.reload.content_attributes['deleted_on_whatsapp']).to be_nil
  end

  it 'edita com o nome do atendente e guarda o texto antigo' do
    request = stub_request(:post, 'https://uaz.test/message/edit')
              .with(body: { id: 'AAA', text: "*Ana:*\npreco 12" }.to_json).to_return(ok)

    post "#{url}/edit_content", params: { content: 'preco 12' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(request).to have_been_requested
    expect(message.reload.content).to eq('preco 12')
    expect(message.content_attributes['edit_history'].first['content']).to eq('preco 10')
  end

  it 'recusa editar depois de 15 minutos' do
    message.update!(created_at: 20.minutes.ago)

    post "#{url}/edit_content", params: { content: 'preco 12' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(message.reload.content).to eq('preco 10')
  end
end
