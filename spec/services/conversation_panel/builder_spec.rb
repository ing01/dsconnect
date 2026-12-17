require 'rails_helper'

RSpec.describe ConversationPanel::Builder do
  describe 'com a IA agora' do
    let(:account) { create(:account) }
    let(:inbox) { create(:inbox, account: account) }
    let(:attendant) { create(:agent_bot, account: account, bot_type: 'attendant') }
    let(:webhook_bot) { create(:agent_bot, account: account) }
    let(:team) { create(:team, account: account) }
    let(:ia_queue) { ServiceQueue.create!(account: account, team: team, name: 'IA & Triagem') }

    def conversation(**attributes)
      create(:conversation, account: account, inbox: inbox, **attributes)
    end

    def with_ai(queue_id: nil)
      described_class.new(account, queue_id: queue_id).perform[:counts][:with_ai]
    end

    it 'conta so as conversas que o Agente de atendimento esta segurando' do
      conversation(status: :pending, assignee_agent_bot: attendant)
      conversation(status: :pending, assignee_agent_bot: attendant, queue_id: ia_queue.id)
      conversation(status: :pending, assignee_agent_bot: webhook_bot)
      conversation(status: :open, assignee_agent_bot: attendant)
      conversation(status: :pending, assignee: create(:user, account: account))
      create(:conversation, status: :pending, assignee_agent_bot: create(:agent_bot, bot_type: 'attendant'))

      expect(with_ai).to eq(2)
    end

    it 'segue o filtro de fila do painel' do
      conversation(status: :pending, assignee_agent_bot: attendant)
      conversation(status: :pending, assignee_agent_bot: attendant, queue_id: ia_queue.id)

      expect(with_ai(queue_id: ia_queue.id)).to eq(1)
    end

    it 'mostra no filtro do Suporte as que a IA atende pela Mesa do Suporte' do
      support = ServiceQueue.create!(account: account, team: team, name: 'Suporte')
      other = ServiceQueue.create!(account: account, team: create(:team, account: account, name: 'financeiro'), name: 'Financeiro')
      conversation(status: :pending, assignee_agent_bot: attendant, queue_id: ia_queue.id, team_id: team.id)

      expect(with_ai(queue_id: support.id)).to eq(1)
      expect(with_ai(queue_id: other.id)).to eq(0)
    end

    it 'nao soma no Suporte a conversa sem fila e sem Mesa, mesmo o agente passando para ele' do
      support = ServiceQueue.create!(account: account, team: team, name: 'Suporte')
      attendant.update!(bot_config: { 'default_queue_id' => support.id })
      stuck = conversation(status: :pending, assignee_agent_bot: attendant)
      stuck.update_columns(queue_id: nil, team_id: nil) # rubocop:disable Rails/SkipsModelValidations

      expect(with_ai(queue_id: support.id)).to eq(0)
      expect(with_ai).to eq(1)
    end
  end
end
