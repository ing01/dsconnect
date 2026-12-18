require 'rails_helper'

# Editar e apagar no chat do Portal: a equipe continua vendo, o cliente nao.
RSpec.describe 'Client portal message revision', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator) }
  let(:customer) do
    contact = create(:contact, account: account, email: 'cliente@exemplo.com.br')
    contact.enable_client_access!(password: 'SenhaDoCliente@01')
    contact
  end
  let(:inbox) { Inboxes::EnsureClientPortalInboxService.new(account: account).perform }
  let(:conversation) do
    create(:conversation, account: account, inbox: inbox, contact: customer,
                          contact_inbox: ContactInboxBuilder.new(contact: customer, inbox: inbox).perform)
  end
  let!(:message) do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content: 'preco 10', sender: agent)
  end
  let(:base) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/messages/#{message.id}" }

  def client_view
    post '/api/v1/client/session', params: { email: 'cliente@exemplo.com.br', password: 'SenhaDoCliente@01' }, as: :json
    get '/api/v1/client/chat', headers: { api_access_token: response.parsed_body['api_access_token'] }, as: :json
    response.parsed_body['messages'].find { |item| item['id'] == message.id }
  end

  it 'edita: o cliente ve so o texto novo' do
    post "#{base}/edit_content", params: { content: 'preco 12' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(message.reload.content_attributes['edit_history'].first['content']).to eq('preco 10')
    expect(client_view).to include('content' => 'preco 12', 'edited' => true, 'deleted' => false)
    expect(response.body).not_to include('preco 10')
  end

  it 'apaga: o texto continua para a equipe e some para o cliente' do
    delete base, headers: agent.create_new_auth_token, as: :json

    expect(message.reload.content).to eq('preco 10')
    expect(message.content_attributes).to include('deleted_on_whatsapp' => true, 'deleted_for_client' => true)
    expect(client_view).to include('content' => 'Mensagem apagada', 'deleted' => true, 'attachments' => [])
    expect(response.body).not_to include('preco 10')
  end

  it 'nao leva o texto antigo no tempo real do contato' do
    message.content_attributes = { 'deleted_on_whatsapp' => true }
    data = message.push_event_data.merge(previous_changes: { 'content' => %w[antes preco] })

    safe = ClientChatMessageView.push_data(message, data)

    expect(safe.to_json).not_to include('preco 10', 'antes')
  end
end
