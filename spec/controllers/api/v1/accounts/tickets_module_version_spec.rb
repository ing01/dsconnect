require 'rails_helper'

# Mesa de Desenvolvimento: ao enviar o ticket FILHO para o Finalizado, o modulo e a versao sao
# OPCIONAIS; o pai recebe a versao e a Documentacao do filho como comentario interno, mesmo que o
# filho nao seja fechado.
RSpec.describe 'Tickets API: modulo e versao ao finalizar', type: :request do
  let(:account) { create(:account) }
  let(:developer) { create(:user, account: account, role: :agent) }
  let(:analyst) { create(:user, account: account, role: :agent) }
  let(:team) { create(:team, account: account, development_module_enabled: true) }
  let(:working) { create(:ticket_column, team: team, name: 'Teste') }
  let(:finalized) { team.ticket_columns.find_by(kind: 'completed') || create(:ticket_column, team: team, name: 'Finalizado', kind: 'completed') }
  let(:parent) { create(:ticket, account: account, ticket_column: working, team: team, assignee: analyst) }
  let(:child) do
    create(:ticket, account: account, ticket_column: working, team: team, parent: parent, assignee: developer,
                    title: 'Ajustar relatorio', custom_attributes: { 'documentacao' => 'Troquei o filtro de datas.' })
  end

  def move_child(extra = {})
    patch "/api/v1/accounts/#{account.id}/tickets/#{child.id}/move",
          params: { ticket_column_id: finalized.id, position: 0 }.merge(extra),
          headers: developer.create_new_auth_token, as: :json
  end

  describe 'enviar o filho para o Finalizado' do
    it 'move sem o modulo e a versao: nada e obrigatorio' do
      move_child

      expect(response).to have_http_status(:success)
      expect(child.reload.ticket_column_id).to eq(finalized.id)
      expect(child.module_version).to be_nil
    end

    it 'avisa o pai ao entrar no Finalizado, sem fechar o ticket' do
      child

      expect { move_child }.to have_enqueued_job(Tickets::ChildCompletedJob).with(child.id)
      expect(child.reload).not_to be_closed
    end

    it 'fechar depois de ja estar no Finalizado nao avisa de novo' do
      move_child

      expect { child.reload.update!(status: :closed, closed_at: Time.current) }
        .not_to have_enqueued_job(Tickets::ChildCompletedJob)
    end

    it 'fechar fora do Finalizado avisa uma vez so, mesmo indo para la em seguida' do
      finalized
      child

      expect { child.close!(developer, skip_requirements: true) }
        .to have_enqueued_job(Tickets::ChildCompletedJob).exactly(:once)
      expect(child.reload.ticket_column_id).to eq(finalized.id)
    end

    it 'aceita com o modulo e a versao, e grava no filho' do
      move_child(module_version: ' DS Vendas: 2026.12.3 ')

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['module_version']).to eq('DS Vendas: 2026.12.3')
      expect(child.reload.ticket_column_id).to eq(finalized.id)
    end

    it 'nao pede para mover entre estagios comuns' do
      other = create(:ticket_column, team: team, name: 'Em teste')

      patch "/api/v1/accounts/#{account.id}/tickets/#{child.id}/move",
            params: { ticket_column_id: other.id, position: 0 },
            headers: developer.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
    end

    it 'um ticket sem pai nao precisa de versao' do
      parent_ticket = create(:ticket, account: account, ticket_column: working, team: team, assignee: developer)

      patch "/api/v1/accounts/#{account.id}/tickets/#{parent_ticket.id}/move",
            params: { ticket_column_id: finalized.id, position: 0 },
            headers: developer.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
    end

    it 'fora de uma Mesa de Desenvolvimento nao pede versao' do
      team.update!(development_module_enabled: false)

      move_child

      expect(response).to have_http_status(:success)
    end
  end

  describe 'fechar o filho pelo botao Finalizar' do
    before do
      child.update!(resolution: 'ok', ticket_category: team.ticket_categories.first)
      allow_any_instance_of(Ticket).to receive(:classified?).and_return(true) # rubocop:disable RSpec/AnyInstance
    end

    it 'nao lista a versao entre o que falta' do
      expect(child.reload.missing_close_requirements).not_to include('module_version')
    end

    it 'fecha quando a versao e informada' do
      patch "/api/v1/accounts/#{account.id}/tickets/#{child.id}/close",
            params: { resolution: 'ok', module_version: 'DS Vendas: 2026.12.3' },
            headers: developer.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(child.reload).to be_closed
      expect(child.module_version).to eq('DS Vendas: 2026.12.3')
    end

    it 'fecha sem a versao' do
      patch "/api/v1/accounts/#{account.id}/tickets/#{child.id}/close",
            params: { resolution: 'ok' },
            headers: developer.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(child.reload).to be_closed
    end
  end

  describe 'ao concluir o filho' do
    def complete(version: 'DS Vendas: 2026.12.3')
      child.update!(module_version: version)
      child.ticket_activities.create!(account_id: account.id, user: developer, activity_type: :closed)
      Tickets::ChildCompletedNotificationBuilder.new(ticket: child).perform
    end

    it 'grava a versao tambem no pai' do
      complete

      expect(parent.reload.module_version).to eq('DS Vendas: 2026.12.3')
    end

    it 'envia a Documentacao como comentario interno no pai, assinado por quem concluiu' do
      expect { complete }.to change { parent.ticket_comments.count }.by(1)

      comment = parent.ticket_comments.last
      expect(comment.user).to eq(developer)
      expect(comment.content).to include("##{child.display_id}", 'DS Vendas: 2026.12.3', 'Troquei o filtro de datas.')
    end

    it 'sem pessoa na conclusao, assina o responsavel do filho' do
      child.update!(module_version: 'X: 1')
      Tickets::ChildCompletedNotificationBuilder.new(ticket: child).perform

      expect(parent.ticket_comments.last.user).to eq(developer)
    end

    it 'sem responsavel no filho, assina o responsavel do pai' do
      child.update!(assignee: nil, module_version: 'X: 1')

      Tickets::ChildCompletedNotificationBuilder.new(ticket: child).perform

      expect(parent.ticket_comments.last.user).to eq(analyst)
    end

    it 'sem Documentacao, nao cria comentario mas a versao chega ao pai' do
      child.update!(custom_attributes: {})

      expect { complete }.not_to(change { parent.ticket_comments.count })
      expect(parent.reload.module_version).to eq('DS Vendas: 2026.12.3')
    end

    it 'o historico do pai diz o modulo e a versao' do
      complete

      note = parent.ticket_activities.where(activity_type: :automation_note).last
      expect(note.new_value).to include('DS Vendas: 2026.12.3')
    end

    it 'pai ja encerrado nao recebe nada' do
      parent.update_columns(status: Ticket.statuses[:closed]) # rubocop:disable Rails/SkipsModelValidations

      expect { complete }.not_to(change { parent.ticket_comments.count })
      expect(parent.reload.module_version).to be_nil
    end
  end
end
