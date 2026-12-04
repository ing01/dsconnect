require 'rails_helper'

# Ticket filho pela API de Integracao - o mesmo que a aba Desenvolvimento faz na tela.
RSpec.describe 'Integration API: ticket filho', type: :request do
  let(:account) { create(:account) }
  let!(:ticket_api_key) { create(:ticket_api_key, account: account) }
  let(:headers) { { 'X-Ticket-Api-Key' => ticket_api_key.token } }

  let(:specialists) { create(:team, account: account, name: 'Especialistas') }
  let(:specialists_column) { specialists.ticket_columns.order(:position, :id).first }
  let(:specialists_category) { specialists.ticket_categories.find_by!(name: 'Dúvida') }

  let!(:dev_team) { create(:team, account: account, name: 'Desenvolvimento', development_module_enabled: true) }
  # A Mesa ja nasce com os Estagios padrao: o "primeiro" e' o de menor posicao.
  let!(:dev_first_column) { dev_team.ticket_columns.order(:position, :id).first }
  let!(:dev_second_column) { dev_team.ticket_columns.order(:position, :id).second }
  let!(:dev_category) { dev_team.ticket_categories.find_by!(name: 'Erro') }

  let(:company) { create(:company, account: account) }
  let(:contact) { create(:contact, account: account, company_id: company.id) }
  let!(:parent) do
    create(:ticket, account: account, team: specialists, ticket_column: specialists_column, ticket_category: specialists_category,
                    title: 'Nota fiscal rejeitada', description: '<p>Rejeicao 539 ao emitir</p>', company: company, contact: contact,
                    priority: :high)
  end

  def create_child(body)
    post "/api/v1/integrations/tickets/#{parent.id}/children", params: body, headers: headers, as: :json
  end

  describe 'POST /tickets/:id/children' do
    it 'abre na Mesa de Desenvolvimento, no primeiro Estagio, com o que vem do pai' do
      create_child(ticket: { ticket_category_id: dev_category.id })

      expect(response).to have_http_status(:created)
      child = Ticket.find(response.parsed_body['id'])
      expect(child).to have_attributes(
        parent_id: parent.id, team_id: dev_team.id, ticket_column_id: dev_first_column.id, ticket_category_id: dev_category.id,
        title: 'Nota fiscal rejeitada', description: 'Rejeicao 539 ao emitir', company_id: company.id, contact_id: contact.id,
        priority: 'medium'
      )
      expect(response.parsed_body['parent_ticket_id']).to eq(parent.id)
      expect(parent.ticket_activities.where(activity_type: :child_created).last.new_value).to eq(child.display_id.to_s)
      expect(child.ticket_activities.where(activity_type: :parent_changed).last.new_value).to eq(parent.display_id.to_s)
    end

    it 'usa os campos enviados (titulo, Estagio, responsavel, tipo e campos do desenvolvimento)' do
      dev = create(:user, account: account)
      create(:team_member, team: dev_team, user: dev)

      create_child(ticket: {
                     title: 'Corrigir rejeicao 539', description: 'Detalhe tecnico', ticket_category_id: dev_category.id,
                     ticket_column_id: dev_second_column.id, assignee_id: dev.id, priority: 'urgent', development_type: 'bug',
                     estimativa_original_horas: '2,5'
                   })

      expect(response).to have_http_status(:created)
      child = Ticket.find(response.parsed_body['id'])
      expect(child).to have_attributes(title: 'Corrigir rejeicao 539', description: 'Detalhe tecnico',
                                       ticket_column_id: dev_second_column.id, assignee_id: dev.id, priority: 'urgent',
                                       development_type: 'bug')
      expect(child.custom_attributes['estimativa_original_horas']).to eq(2.5)
    end

    it 'copia os anexos do pai, cada um com o proprio arquivo; copy_attachments false nao copia' do
      create(:ticket_attachment, ticket: parent)

      create_child(ticket: { ticket_category_id: dev_category.id })
      child = Ticket.find(response.parsed_body['id'])
      expect(child.ticket_attachments.count).to eq(1)
      expect(child.ticket_attachments.first.file.blob_id).not_to eq(parent.ticket_attachments.first.file.blob_id)

      create_child(ticket: { ticket_category_id: dev_category.id }, copy_attachments: false)
      expect(Ticket.find(response.parsed_body['id']).ticket_attachments).to be_empty
    end

    it 'sem Categoria: 422 e nada e criado' do
      expect { create_child(ticket: { title: 'X' }) }.not_to change(Ticket, :count)
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'Categoria de outra Mesa: 422' do
      expect { create_child(ticket: { ticket_category_id: specialists_category.id }) }.not_to change(Ticket, :count)
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'com team_id abre na Mesa enviada' do
      create_child(ticket: { team_id: specialists.id, ticket_category_id: specialists_category.id })

      expect(response).to have_http_status(:created)
      expect(Ticket.find(response.parsed_body['id'])).to have_attributes(team_id: specialists.id, ticket_column_id: specialists_column.id)
    end

    it 'sem Mesa de Desenvolvimento na conta: 422 pedindo team_id' do
      dev_team.update!(development_module_enabled: false, name: 'Outra')

      create_child(ticket: { ticket_category_id: dev_category.id })

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['attributes']).to eq(['team_id'])
    end

    it 'pai de outra conta: 404' do
      other = create(:ticket)

      body = { ticket: { ticket_category_id: dev_category.id } }
      post "/api/v1/integrations/tickets/#{other.id}/children", params: body, headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'listar, vincular e desvincular' do
    let!(:existing) { create(:ticket, account: account, team: dev_team, ticket_column: dev_first_column, ticket_category: dev_category) }

    it 'vincula um ticket que ja existe, lista e desvincula' do
      put "/api/v1/integrations/tickets/#{parent.id}/children/#{existing.id}", headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(existing.reload.parent_id).to eq(parent.id)

      get "/api/v1/integrations/tickets/#{parent.id}/children", headers: headers
      expect(response.parsed_body['payload'].pluck('id')).to eq([existing.id])

      delete "/api/v1/integrations/tickets/#{parent.id}/children/#{existing.id}", headers: headers
      expect(response).to have_http_status(:no_content)
      expect(existing.reload.parent_id).to be_nil
    end

    it 'vincular o proprio pai como filho dele: 422' do
      put "/api/v1/integrations/tickets/#{parent.id}/children/#{parent.id}", headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'desvincular um ticket que nao e filho: 404' do
      delete "/api/v1/integrations/tickets/#{parent.id}/children/#{existing.id}", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end
end
