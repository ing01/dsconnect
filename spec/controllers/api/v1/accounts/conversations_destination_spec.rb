require 'rails_helper'

# Nova conversa: o time/fila escolhido na abertura.
RSpec.describe 'Conversations API: time e fila na abertura', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account) }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox) }
  let(:team) { create(:team, account: account, allow_auto_assign: false) }
  let(:queue) { ServiceQueue.create!(account: account, team: team, name: 'Suporte') }

  before { create(:inbox_member, user: agent, inbox: inbox) }

  def open_conversation(extra = {})
    post "/api/v1/accounts/#{account.id}/conversations",
         params: { source_id: contact_inbox.source_id, inbox_id: inbox.id, contact_id: contact.id, assignee_id: agent.id }.merge(extra),
         headers: agent.create_new_auth_token, as: :json
    account.conversations.order(:id).last
  end

  it 'sem escolher, continua como antes' do
    conversation = open_conversation

    expect(response).to have_http_status(:success)
    expect(conversation.team_id).to be_nil
    expect(conversation.queue_id).to be_nil
    expect(conversation.assignee).to eq(agent)
  end

  it 'na fila escolhida, com o time dela, quem abriu e do time continua responsavel' do
    create(:team_member, team: team, user: agent)

    conversation = open_conversation(queue_id: queue.id)

    expect(conversation.queue_id).to eq(queue.id)
    expect(conversation.team_id).to eq(team.id)
    expect(conversation.assignee).to eq(agent)
  end

  it 'so o time' do
    create(:team_member, team: team, user: agent)

    conversation = open_conversation(team_id: team.id)

    expect(conversation.team_id).to eq(team.id)
    expect(conversation.assignee).to eq(agent)
  end

  it 'quem nao e do time escolhido nao fica como responsavel' do
    conversation = open_conversation(queue_id: queue.id)

    expect(conversation.queue_id).to eq(queue.id)
    expect(conversation.assignee).to be_nil
  end

  it 'recusa fila ou time de outra conta, sem criar a conversa' do
    other = create(:account)
    foreign_team = create(:team, account: other)
    foreign_queue = ServiceQueue.create!(account: other, team: foreign_team, name: 'Fora')

    expect { open_conversation(queue_id: foreign_queue.id) }.not_to(change { account.conversations.count })
    expect(response).to have_http_status(:not_found)
    expect { open_conversation(team_id: foreign_team.id) }.not_to(change { account.conversations.count })
  end

  it 'caixa que reaproveita a conversa tambem recebe a escolha' do
    create(:team_member, team: team, user: agent)
    inbox.update!(lock_to_single_conversation: true)
    existing = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)

    open_conversation(queue_id: queue.id)

    expect(existing.reload.queue_id).to eq(queue.id)
    expect(existing.team_id).to eq(team.id)
  end
end
