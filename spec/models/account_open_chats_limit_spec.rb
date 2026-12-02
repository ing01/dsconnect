require 'rails_helper'

# "Limite de conversas abertas por agente" vale para a conta inteira, e nao para
# cada caixa: com limite 2, o agente nao recebia mais 2 de uma caixa e 2 de outra.
RSpec.describe Account, 'limite de conversas abertas por agente (todas as caixas)' do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other_agent) { create(:user, account: account, role: :agent) }
  let(:inbox_a) { create(:inbox, account: account) }
  let(:inbox_b) { create(:inbox, account: account) }

  def open_chat(inbox, assignee, status: :open)
    create(:conversation, account: account, inbox: inbox, assignee: assignee, status: status)
  end

  describe 'Account#open_chats_count_for' do
    it 'soma as conversas abertas de todas as caixas' do
      2.times { open_chat(inbox_a, agent) }
      open_chat(inbox_b, agent)

      expect(account.open_chats_count_for(agent.id)).to eq(3)
    end

    it 'so conta abertas: pausada, adiada e resolvida ficam de fora' do
      open_chat(inbox_a, agent)
      open_chat(inbox_a, agent, status: :pending)
      open_chat(inbox_b, agent, status: :snoozed)
      open_chat(inbox_b, agent, status: :resolved)

      expect(account.open_chats_count_for(agent.id)).to eq(1)
    end

    it 'nao conta conversa de outro agente nem de outra conta' do
      open_chat(inbox_a, other_agent)
      other_account = create(:account)
      create(:conversation, account: other_account, inbox: create(:inbox, account: other_account), assignee: agent)

      expect(account.open_chats_count_for(agent.id)).to eq(0)
    end

    it 'deixa de fora a conversa que esta sendo decidida' do
      keep = open_chat(inbox_a, agent)
      open_chat(inbox_b, agent)

      expect(account.open_chats_count_for(agent.id, except_id: keep.id)).to eq(1)
    end
  end

  describe 'Conversation#assignee_at_open_chats_limit?' do
    before do
      inbox_a.update!(channel: create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud',
                                                         sync_templates: false, validate_provider_config: false))
      account.update!(whatsapp_auto_assignment_max_open_chats: 2)
    end

    it 'o limite 2 ja foi atingido com 1 conversa em cada caixa' do
      open_chat(inbox_a, agent)
      open_chat(inbox_b, agent)
      incoming = create(:conversation, account: account, inbox: inbox_a)

      expect(incoming.assignee_at_open_chats_limit?(agent.id)).to be true
    end

    it 'abaixo do limite, o agente ainda pode receber' do
      open_chat(inbox_b, agent)
      incoming = create(:conversation, account: account, inbox: inbox_a)

      expect(incoming.assignee_at_open_chats_limit?(agent.id)).to be false
    end
  end

  describe 'rodizio comum da caixa (AutoAssignmentHandler)' do
    let(:whatsapp_inbox) do
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false,
                                validate_provider_config: false).inbox
    end

    before { account.update!(whatsapp_auto_assignment_max_open_chats: 2) }

    it 'tira do rodizio quem ja tem o total aberto em outras caixas' do
      open_chat(whatsapp_inbox, agent)
      open_chat(inbox_b, agent)
      incoming = create(:conversation, account: account, inbox: whatsapp_inbox)

      expect(incoming.send(:apply_distribution_exceptions, [agent.id, other_agent.id])).to eq([other_agent.id])
    end

    it 'sem limite configurado, ninguem sai' do
      account.update!(whatsapp_auto_assignment_max_open_chats: nil)
      3.times { open_chat(inbox_b, agent) }
      incoming = create(:conversation, account: account, inbox: whatsapp_inbox)

      expect(incoming.send(:apply_distribution_exceptions, [agent.id])).to eq([agent.id])
    end
  end

  describe 'Queues::DistributionService' do
    let(:team) { create(:team, account: account) }
    let(:queue) { ServiceQueue.create!(account: account, team: team, name: 'Suporte', distribution_strategy: :round_robin) }
    let(:whatsapp_inbox) do
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false,
                                validate_provider_config: false).inbox
    end

    before do
      create(:team_member, team: team, user: agent)
      account.update!(whatsapp_auto_assignment_max_open_chats: 2)
      allow(OnlineStatusTracker).to receive(:get_available_users).and_return(agent.id.to_s => 'online')
    end

    def reason_for_agent(conversation)
      Queues::DistributionService.new(conversation).diagnostics.find { |row| row[:agent] == agent }[:reason]
    end

    it 'agente com 1 conversa em cada caixa esta no teto e nao recebe da fila' do
      open_chat(whatsapp_inbox, agent)
      open_chat(inbox_b, agent)
      waiting = create(:conversation, account: account, inbox: whatsapp_inbox, queue: queue, status: :open)

      expect(reason_for_agent(waiting)).to eq(:max_open_chats_reached)
      expect(Queues::DistributionService.new(waiting).perform).to be_nil
      expect(waiting.reload.assignee_id).to be_nil
    end

    it 'abaixo do teto, recebe' do
      open_chat(inbox_b, agent)
      waiting = create(:conversation, account: account, inbox: whatsapp_inbox, queue: queue, status: :open)

      expect(reason_for_agent(waiting)).to eq(:online)
    end
  end
end
