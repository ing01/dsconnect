require 'rails_helper'

# O que o Perfil de acesso esconde na tela, o servidor recusa. Agente sem perfil nao muda.
RSpec.describe 'Perfis de acesso no servidor', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:base) { "/api/v1/accounts/#{account.id}" }

  before { create(:inbox_member, user: agent, inbox: inbox) }

  def give_role(*permissions)
    role = create(:custom_role, account: account, permissions: permissions)
    agent.account_users.find_by(account: account).update!(custom_role: role)
  end

  def call(verb, path, params = {})
    public_send(verb, "#{base}/#{path}", params: params, headers: agent.create_new_auth_token, as: (verb == :get ? nil : :json))
  end

  def reply(target)
    # Nota interna: a resposta publica tem outras regras (estar online e ser o responsavel).
    call(:post, "conversations/#{target.display_id}/messages", content: 'Oi', private: true)
  end

  describe 'telas sem a permissao' do
    before { give_role('conversation_manage') }

    it 'recusa o Chat interno, as notificacoes e a implantacao' do
      %w[chat_channels notifications implementation_reports/monthly].each do |path|
        call(:get, path)
        expect(response).to have_http_status(:unauthorized), path
      end
    end

    it 'recusa o quadro e a triagem de tickets, mas nao os tickets da conversa' do
      call(:get, 'tickets')
      expect(response).to have_http_status(:unauthorized)

      call(:get, 'tickets', pending_triage: true)
      expect(response).to have_http_status(:unauthorized)

      call(:get, 'tickets', conversation_id: conversation.id)
      expect(response).to have_http_status(:ok)

      call(:get, 'tickets', q: 'impressora')
      expect(response).to have_http_status(:ok)
    end

    it 'recusa a Agenda, menos os compromissos de um ticket para quem tem Tickets' do
      team = create(:team, account: account)

      call(:get, 'calendar_events', team_id: team.id)
      expect(response).to have_http_status(:unauthorized)

      give_role('ticket_manage')
      call(:get, 'calendar_events', team_id: team.id)
      expect(response).to have_http_status(:unauthorized)

      call(:get, 'calendar_events', ticket_id: 1)
      expect(response).to have_http_status(:ok)
    end

    it 'libera a tela para quem tem a permissao' do
      give_role('internal_chat_manage', 'ticket_manage', 'notification_view')

      %w[chat_channels notifications tickets].each do |path|
        call(:get, path)
        expect(response).to have_http_status(:ok), path
      end
    end
  end

  it 'nao muda nada para o agente sem perfil de acesso' do
    %w[chat_channels notifications tickets].each do |path|
      call(:get, path)
      expect(response).to have_http_status(:ok), path
    end

    reply(conversation)
    expect(response).to have_http_status(:ok)
  end

  describe '"Apenas visualizar"' do
    it 'sozinho: le, marca como lida, mas nao responde nem age' do
      give_role('conversation_view')

      call(:get, "conversations/#{conversation.display_id}")
      expect(response).to have_http_status(:ok)

      call(:post, "conversations/#{conversation.display_id}/update_last_seen")
      expect(response).to have_http_status(:ok)

      reply(conversation)
      expect(response).to have_http_status(:unauthorized)

      call(:post, "conversations/#{conversation.display_id}/toggle_status", status: 'resolved')
      expect(response).to have_http_status(:unauthorized)
      expect(conversation.reload).to be_open

      call(:post, 'bulk_actions', type: 'Conversation', ids: [conversation.display_id], fields: { status: 'resolved' })
      expect(response).to have_http_status(:unauthorized)
    end

    it 'com "participantes": responde so onde participa' do
      give_role('conversation_view', 'conversation_participating_manage')
      mine = create(:conversation, account: account, inbox: inbox, assignee: agent)

      reply(mine)
      expect(response).to have_http_status(:ok)

      reply(conversation)
      expect(response).to have_http_status(:unauthorized)

      call(:post, "conversations/#{conversation.display_id}/participants", user_ids: [agent.id])
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
