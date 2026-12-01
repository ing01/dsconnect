require 'rails_helper'

# "Fila padrao" no cadastro da Empresa (pedido da Ingrid, 2026-12-01): toda
# Empresa comeca na Fila "Suporte" da conta, e o cliente dela cai direto nessa
# Fila, qualquer que seja a caixa de entrada.
RSpec.describe Company do
  let(:account) { create(:account) }
  let(:team) { create(:team, account: account) }

  describe 'a Fila padrao de uma Empresa nova' do
    it 'e a Fila Suporte da conta' do
      suporte = ServiceQueue.create!(account: account, team: team, name: 'Suporte')

      company = create(:company, account: account)

      expect(company.default_queue).to eq(suporte)
    end

    it 'acha a Fila Suporte sem ligar para maiusculas e espacos' do
      suporte = ServiceQueue.create!(account: account, team: team, name: ' SUPORTE ')

      expect(create(:company, account: account).default_queue).to eq(suporte)
    end

    it 'respeita uma Fila escolhida na criacao' do
      ServiceQueue.create!(account: account, team: team, name: 'Suporte')
      comercial = ServiceQueue.create!(account: account, team: team, name: 'Comercial')

      expect(create(:company, account: account, default_queue: comercial).default_queue).to eq(comercial)
    end

    it 'fica vazia na conta sem Fila Suporte' do
      expect(create(:company, account: account).default_queue).to be_nil
    end
  end

  # Limpar o campo depois e' uma escolha, e o "Suporte" nao volta sozinho.
  it 'continua vazia quando alguem limpa o campo' do
    ServiceQueue.create!(account: account, team: team, name: 'Suporte')
    company = create(:company, account: account)

    company.update!(default_queue: nil)

    expect(company.reload.default_queue).to be_nil
  end

  it 'recusa a Fila de outra conta' do
    other = create(:account)
    queue = ServiceQueue.create!(account: other, team: create(:team, account: other), name: 'Suporte')

    company = build(:company, account: account, default_queue: queue)

    expect(company).not_to be_valid
    expect(company.errors[:default_queue]).to be_present
  end
end
