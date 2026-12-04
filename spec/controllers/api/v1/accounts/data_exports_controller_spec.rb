require 'rails_helper'

RSpec.describe 'Data Exports API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base) { "/api/v1/accounts/#{account.id}/data_exports" }

  describe 'POST /data_exports' do
    it 'cria o pedido e manda gerar em segundo plano' do
      expect do
        post base, params: { kind: 'tickets', filters: { created_from: '2026-11-01', status: 'open', evil: 'x' } },
                   headers: admin.create_new_auth_token, as: :json
      end.to have_enqueued_job(DataExports::GenerateJob)

      expect(response).to have_http_status(:created)
      body = response.parsed_body
      expect(body).to include('kind' => 'tickets', 'status' => 'pending')
      expect(body['filters']).to eq('created_from' => '2026-11-01', 'status' => 'open')
      expect(DataExport.last.user).to eq(admin)
    end

    it 'recusa tipo invalido e filtro invalido' do
      post base, params: { kind: 'senhas' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)

      post base, params: { kind: 'tickets', filters: { status: 'voando' } }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'so administrador exporta' do
      expect do
        post base, params: { kind: 'tickets' }, headers: agent.create_new_auth_token, as: :json
      end.not_to change(DataExport, :count)

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'GET /data_exports' do
    it 'lista so os pedidos da propria conta, do mais novo para o mais antigo' do
      older = create_export(kind: 'contacts')
      newer = create_export(kind: 'tickets')
      other = create(:account)
      DataExport.create!(account: other, kind: 'tickets')

      get base, headers: admin.create_new_auth_token

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['payload'].pluck('id')).to eq([newer.id, older.id])
    end

    it 'nega ao agente' do
      get base, headers: agent.create_new_auth_token

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'GET /data_exports/:id/download' do
    it 'baixa o arquivo pronto' do
      export = create_export
      export.file.attach(io: StringIO.new('conteudo'), filename: 'x.xlsx', content_type: 'application/octet-stream')
      export.mark_completed!(row_count: 1)

      get "#{base}/#{export.id}/download", headers: admin.create_new_auth_token

      expect(response).to have_http_status(:success)
      expect(response.body).to eq('conteudo')
      expect(response.headers['Content-Disposition']).to include('tickets-')
    end

    it 'diz que expirou quando o prazo passou' do
      export = create_export
      export.file.attach(io: StringIO.new('conteudo'), filename: 'x.xlsx', content_type: 'application/octet-stream')
      export.mark_completed!(row_count: 1)
      export.update!(expires_at: 1.day.ago)

      get "#{base}/#{export.id}/download", headers: admin.create_new_auth_token

      expect(response).to have_http_status(:gone)
    end

    it 'nao baixa pedido de outra conta' do
      foreign = DataExport.create!(account: create(:account), kind: 'tickets')

      get "#{base}/#{foreign.id}/download", headers: admin.create_new_auth_token

      expect(response).to have_http_status(:not_found)
    end

    it 'nega ao agente' do
      export = create_export

      get "#{base}/#{export.id}/download", headers: agent.create_new_auth_token

      expect(response).to have_http_status(:unauthorized)
    end
  end

  def create_export(kind: 'tickets')
    DataExport.create!(account: account, user: admin, kind: kind)
  end
end
