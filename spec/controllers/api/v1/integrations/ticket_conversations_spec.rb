require 'rails_helper'

# Vinculo chamado <-> conversa pela API de Integracao (o `chatId` do Agente de atendimento
# e' o id da conversa).
RSpec.describe 'Integration API: chamado e conversa', type: :request do
  let(:account) { create(:account) }
  let!(:ticket_api_key) { create(:ticket_api_key, account: account) }
  let(:headers) { { 'X-Ticket-Api-Key' => ticket_api_key.token } }
  let(:team) { create(:team, account: account) }
  let(:column) { create(:ticket_column, team: team) }
  let(:ticket) { create(:ticket, ticket_column: column, account: account) }
  let(:conversation) { create(:conversation, account: account) }

  def link(conversation_id)
    post "/api/v1/integrations/tickets/#{ticket.id}/conversations", params: { conversation_id: conversation_id }, headers: headers, as: :json
  end

  it 'liga, sem duplicar quando repete' do
    link(conversation.id)
    expect(response).to have_http_status(:created)
    expect(response.parsed_body).to include('id' => conversation.id, 'display_id' => conversation.display_id)

    link(conversation.id)
    expect(response).to have_http_status(:ok)
    expect(ticket.reload.conversations).to eq([conversation])
  end

  it 'lista e desliga' do
    link(conversation.id)

    get "/api/v1/integrations/tickets/#{ticket.id}/conversations", headers: headers
    expect(response.parsed_body['payload'].pluck('id')).to eq([conversation.id])

    delete "/api/v1/integrations/tickets/#{ticket.id}/conversations/#{conversation.id}", headers: headers
    expect(response).to have_http_status(:no_content)
    expect(ticket.reload.conversations).to be_empty
  end

  it 'conversa de outra conta: 404, sem vinculo' do
    link(create(:conversation).id)

    expect(response).to have_http_status(:not_found)
    expect(ticket.reload.conversations).to be_empty
  end

  it 'sem a chave: 401' do
    post "/api/v1/integrations/tickets/#{ticket.id}/conversations", params: { conversation_id: conversation.id }, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'o chamado mostra as conversas e a lista filtra pela conversa' do
    link(conversation.id)
    create(:ticket, ticket_column: column, account: account)

    get "/api/v1/integrations/tickets/#{ticket.id}", headers: headers
    expect(response.parsed_body['conversations'].pluck('id')).to eq([conversation.id])

    get '/api/v1/integrations/tickets', params: { conversation_id: conversation.id }, headers: headers
    expect(response.parsed_body['payload'].pluck('id')).to eq([ticket.id])
  end

  describe 'abrir o chamado ja ligado a conversa' do
    def create_ticket(extra = {})
      post '/api/v1/integrations/tickets',
           params: { ticket: { title: 'Erro', description: 'Nao emite', priority: 'medium', ticket_column_id: column.id,
                               ticket_category_id: team.ticket_categories.first.id }.merge(extra) },
           headers: headers, as: :json
    end

    it 'liga ao criar' do
      create_ticket(conversation_id: conversation.id)

      expect(response).to have_http_status(:created)
      expect(Ticket.find(response.parsed_body['id']).conversations).to eq([conversation])
    end

    it 'conversa de outra conta: 404 e o chamado nao e criado' do
      expect { create_ticket(conversation_id: create(:conversation).id) }.not_to change(Ticket, :count)
      expect(response).to have_http_status(:not_found)
    end
  end
end
