require 'rails_helper'

# O numero ao lado de cada time no menu lateral: quantas conversas estao na fila dele.
RSpec.describe 'Conversation queue counts by team', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let(:hidden_inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let(:support) { create(:team, account: account) }
  let(:sales) { create(:team, account: account) }
  let(:queue) { ServiceQueue.create!(account: account, team: support, name: 'Fila Suporte') }

  # Grava direto: o que se testa e a contagem, nao as regras de entrada na fila.
  def waiting(team, attributes = {})
    conversation = create(:conversation, { account: account, inbox: inbox }.merge(attributes))
    conversation.update_columns(team_id: team&.id, queue_id: queue.id, assignee_id: attributes[:assignee]&.id) # rubocop:disable Rails/SkipsModelValidations
    conversation
  end

  def counts(user, params = { status: 'open', by_team: true })
    get "/api/v1/accounts/#{account.id}/conversations/meta", params: params, headers: user.create_new_auth_token
    response.parsed_body['meta']
  end

  before do
    create(:inbox_member, user: agent, inbox: inbox)
    2.times { waiting(support) }
    waiting(sales)
  end

  it 'counts the waiting conversations of each team' do
    meta = counts(administrator)

    expect(meta['queue_count_by_team']).to eq(support.id.to_s => 2, sales.id.to_s => 1)
    expect(meta['queue_count']).to eq(3)
  end

  it 'leaves out the assigned, the resolved and the paused ones' do
    waiting(support, assignee: agent)
    waiting(support, status: :resolved)
    waiting(support, status: :snoozed)

    expect(counts(administrator)['queue_count_by_team'][support.id.to_s]).to eq(2)
  end

  it 'does not count a conversation that is outside any queue' do
    conversation = create(:conversation, account: account, inbox: inbox)
    conversation.update_columns(team_id: support.id, queue_id: nil) # rubocop:disable Rails/SkipsModelValidations

    expect(counts(administrator)['queue_count_by_team'][support.id.to_s]).to eq(2)
  end

  it 'ignores a waiting conversation without team in the team counts' do
    waiting(nil)

    meta = counts(administrator)

    expect(meta['queue_count_by_team'].values.sum).to eq(3)
    expect(meta['queue_count']).to eq(4)
  end

  it 'counts only what the person can see' do
    waiting(support, inbox: hidden_inbox)

    expect(counts(agent)['queue_count_by_team'][support.id.to_s]).to eq(2)
    expect(counts(administrator)['queue_count_by_team'][support.id.to_s]).to eq(3)
  end

  it 'matches the number of the "Na fila" tab of the team' do
    by_team = counts(administrator)['queue_count_by_team'][support.id.to_s]

    expect(counts(administrator, { status: 'open', team_id: support.id })['queue_count']).to eq(by_team)
  end

  it 'sends the team counts only when asked' do
    expect(counts(administrator, { status: 'open' })).not_to have_key('queue_count_by_team')
  end
end
