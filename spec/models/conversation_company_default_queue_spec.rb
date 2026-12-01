require 'rails_helper'

# A Fila padrao da Empresa do cliente vale mais que a da caixa de entrada
# (pedido da Ingrid, 2026-12-01). Uma Fila escolhida na propria etapa do fluxo
# continua vencendo as duas.
RSpec.describe Conversation do
  let(:account) { create(:account) }
  let(:suporte_team) { create(:team, account: account, name: 'suporte') }
  let(:comercial_team) { create(:team, account: account, name: 'comercial') }
  let(:fila_caixa) { ServiceQueue.create!(account: account, team: comercial_team, name: 'Comercial') }
  let(:fila_empresa) { ServiceQueue.create!(account: account, team: suporte_team, name: 'Financeiro') }
  let(:inbox) { create(:inbox, account: account) }
  let(:company) { create(:company, account: account, default_queue: fila_empresa) }
  let(:contact) { create(:contact, account: account, company: company) }

  before { inbox.update!(default_queue: fila_caixa) }

  def new_conversation(for_contact: contact)
    create(:conversation, account: account, inbox: inbox, contact: for_contact, assignee: nil)
  end

  describe 'quando a conversa nasce' do
    it 'cai na Fila da Empresa, e no Time dela, mesmo com Fila na caixa' do
      conversation = new_conversation

      expect(conversation.queue).to eq(fila_empresa)
      expect(conversation.team).to eq(suporte_team)
    end

    it 'usa a Fila da caixa quando o contato nao tem Empresa' do
      conversation = new_conversation(for_contact: create(:contact, account: account))

      expect(conversation.queue).to eq(fila_caixa)
    end

    it 'usa a Fila da caixa quando a Empresa esta sem Fila padrao' do
      company.update!(default_queue: nil)

      expect(new_conversation.queue).to eq(fila_caixa)
    end

    it 'ignora a Fila da Empresa quando ela esta inativa' do
      fila_empresa.update!(active: false)

      expect(new_conversation.queue).to eq(fila_caixa)
    end
  end

  # Quem trabalha em mais de uma Empresa: vale a que o fluxo identificou na
  # conversa, nao a principal do contato.
  it 'prefere a Empresa identificada pelo fluxo' do
    fila_outra = ServiceQueue.create!(account: account, team: comercial_team, name: 'Especialista')
    outra = create(:company, account: account, default_queue: fila_outra)
    conversation = new_conversation
    rule = create(:automation_rule, account: account, flow_steps: [])
    run = create(:automation_flow_run, account: account, automation_rule: rule, conversation: conversation)
    run.write_variable('empresa.id', outra.id)

    expect(conversation.routing_default_queue).to eq(fila_outra)
  end

  describe 'no encaminhamento para humano do fluxo' do
    let(:conversation) { new_conversation.tap { |c| c.update!(queue: nil, team: nil) } }
    let(:rule) { create(:automation_rule, account: account, flow_steps: []) }
    let(:run) { create(:automation_flow_run, account: account, automation_rule: rule, conversation: conversation) }
    let(:resolver) { AutomationRules::Flow::VariableResolver.new(run) }

    def handoff(params = {})
      step = { 'id' => 'h1', 'type' => 'handoff', 'params' => params, 'next' => nil, 'branches' => {} }
      AutomationRules::Flow::Steps::Handoff.new(run: run, step: step, resolver: resolver).perform
      conversation.reload
    end

    it 'sem Fila na etapa, vai para a Fila da Empresa' do
      expect(handoff.queue).to eq(fila_empresa)
    end

    it 'com Fila escolhida na etapa, a etapa vence' do
      fila_etapa = ServiceQueue.create!(account: account, team: comercial_team, name: 'Etapa')

      expect(handoff('queue_id' => fila_etapa.id).queue).to eq(fila_etapa)
    end
  end
end
