require 'rails_helper'

# Modulos alterados + "Compilar DLL" do ticket de desenvolvimento (Ingrid,
# 2026-12-02): quem compila precisa saber o que compilar e se e' DLL.
RSpec.describe 'Tickets API - modulos a compilar', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:team) { create(:team, account: account) }
  let(:ticket_column) { create(:ticket_column, team: team) }
  let(:url) { "/api/v1/accounts/#{account.id}/tickets" }

  def creation_params(extra = {})
    { title: 'DM-2 Corrige Y', description: 'detalhes', priority: 'medium',
      ticket_column_id: ticket_column.id,
      ticket_category_id: team.ticket_categories.first.id }.merge(extra)
  end

  def criar_ticket(extra = {})
    post url, params: { ticket: creation_params(extra) }, headers: agent.create_new_auth_token, as: :json
  end

  def atualizar(ticket, params)
    patch "#{url}/#{ticket.id}", params: { ticket: params }, headers: agent.create_new_auth_token, as: :json
  end

  it 'ticket novo comeca sem modulos e sem DLL' do
    criar_ticket

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['compile_modules']).to eq([])
    expect(response.parsed_body['compile_dll']).to be(false)
  end

  it 'grava e devolve os modulos e a DLL' do
    ticket = create(:ticket, ticket_column: ticket_column)

    atualizar(ticket, compile_modules: ['DS Comercial', 'DS Estoque'], compile_dll: true)

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['compile_modules']).to eq(['DS Comercial', 'DS Estoque'])
    expect(response.parsed_body['compile_dll']).to be(true)
    expect(ticket.reload.compile_modules).to eq(['DS Comercial', 'DS Estoque'])
  end

  it 'limpar a lista de modulos esvazia o campo' do
    ticket = create(:ticket, ticket_column: ticket_column, compile_modules: ['DS PDV'], compile_dll: true)

    atualizar(ticket, compile_modules: [], compile_dll: false)

    expect(ticket.reload.compile_modules).to eq([])
    expect(ticket.compile_dll).to be(false)
  end

  describe 'modulos informados' do
    let(:ticket) { create(:ticket, ticket_column: ticket_column) }

    it 'tira espacos, vazios e repetidos' do
      ticket.update!(compile_modules: ['  DS PDV ', '', 'DS PDV', 'DS Fiscal'])

      expect(ticket.compile_modules).to eq(['DS PDV', 'DS Fiscal'])
    end

    it 'recusa mais de 30 modulos' do
      ticket.compile_modules = Array.new(31) { |i| "Modulo #{i}" }

      expect(ticket).not_to be_valid
      expect(ticket.errors[:compile_modules]).to be_present
    end

    it 'recusa nome de modulo longo demais' do
      ticket.compile_modules = ['x' * 121]

      expect(ticket).not_to be_valid
    end
  end
end
