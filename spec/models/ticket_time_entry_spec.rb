require 'rails_helper'

RSpec.describe TicketTimeEntry do
  describe 'associations' do
    it { is_expected.to belong_to(:account) }
    it { is_expected.to belong_to(:ticket) }
    it { is_expected.to belong_to(:user) }
  end

  describe 'validations' do
    it { is_expected.to validate_inclusion_of(:category).in_array(described_class::CATEGORIES) }
    it { is_expected.to validate_presence_of(:hours) }
    it { is_expected.to validate_numericality_of(:hours).is_greater_than(0) }
  end

  describe 'defaults' do
    it 'defaults worked_on to today and user to Current.user' do
      account = create(:account)
      ticket = create(:ticket, ticket_column: create(:ticket_column, team: create(:team, account: account)))
      agent = create(:user, account: account)
      Current.user = agent

      entry = described_class.create!(account: account, ticket: ticket, category: 'implantacao', hours: 1.5)

      expect(entry.worked_on).to eq(Time.zone.today)
      expect(entry.user).to eq(agent)
    ensure
      Current.reset
    end
  end

  # O tempo de um atendimento por telefone (Suporte): so' vale em ticket marcado como ligacao.
  describe 'categoria ligacao' do
    let(:account) { create(:account) }
    let(:agent) { create(:user, account: account) }
    let(:column) { create(:ticket_column, team: create(:team, account: account)) }

    def lancar(ticket, **attrs)
      described_class.new(account: account, ticket: ticket, user: agent, hours: 0.5, category: 'ligacao', **attrs)
    end

    it 'e aceita no ticket marcado como atendimento por telefone' do
      ticket = create(:ticket, ticket_column: column, phone_call: true)

      expect(lancar(ticket)).to be_valid
    end

    it 'e recusada no ticket comum, com a razao dita' do
      entry = lancar(create(:ticket, ticket_column: column))

      expect(entry).not_to be_valid
      expect(entry.errors.full_messages.join).to match(/Ligação|Phone call/)
    end

    it 'continua valendo o que ja foi lancado se a marca sair do ticket depois' do
      ticket = create(:ticket, ticket_column: column, phone_call: true)
      entry = lancar(ticket).tap(&:save!)
      ticket.update!(phone_call: false)

      expect(entry.reload.update(note: 'ajuste')).to be(true)
    end

    it 'fica fora das categorias dos projetos' do
      expect(described_class::PROJECT_CATEGORIES).not_to include('ligacao')
      expect(described_class::CATEGORIES).to include('ligacao')
    end
  end
end
