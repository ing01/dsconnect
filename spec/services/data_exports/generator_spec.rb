require 'rails_helper'
require 'roo'

# As seis planilhas da exportacao (Configuracoes > Dados > Exportar), lidas de
# volta do .xlsx gerado - o que o usuario de fato abre no Excel.
RSpec.describe DataExports::Generator do
  let(:account) { create(:account, locale: 'pt_BR') }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ingrid') }
  let(:team) { create(:team, account: account, name: 'desenvolvimento') }

  def run_export(kind, filters = {})
    export = DataExport.create!(account: account, user: admin, kind: kind, filters: filters)
    described_class.new(export).perform
    export.reload
  end

  # Lê uma aba do arquivo gerado como array de hashes cabecalho => valor.
  def read_sheet(export, name)
    path = Rails.root.join('tmp', "data-export-spec-#{SecureRandom.hex(4)}.xlsx")
    File.binwrite(path, export.file.download)
    book = Roo::Excelx.new(path.to_s)
    sheet = book.sheet(name)
    headers = sheet.row(1)
    (2..sheet.last_row.to_i).map { |index| headers.zip(sheet.row(index)).to_h }
  ensure
    FileUtils.rm_f(path)
  end

  it 'conclui o pedido, anexa o arquivo e marca a validade' do
    create(:company, account: account, name: 'Padaria Alfa')

    export = run_export('companies')

    expect(export).to be_completed
    expect(export).to be_downloadable
    expect(export.row_count).to eq(1)
    expect(export.expires_at).to be > 6.days.from_now
    expect(export.filename).to end_with('.xlsx')
  end

  describe 'Clientes' do
    it 'traz o cadastro, e nunca as credenciais de acesso' do
      company = create(:company, account: account, name: 'Padaria Alfa', legal_name: 'Alfa Ltda', cnpj: '11222333000181',
                                 codigo: 'C-1', billing_type: 'monthly', billing_amount: 199.9)
      company.company_credentials.create!(account_id: account.id, label: 'Servidor', db_password: 'segredo-do-banco')

      export = run_export('companies')
      rows = read_sheet(export, 'Clientes')

      expect(rows.size).to eq(1)
      expect(rows.first).to include('Nome' => 'Padaria Alfa', 'Razão social' => 'Alfa Ltda', 'Código' => 'C-1',
                                    'Tipo de cobrança' => 'Mensal', 'Valor da cobrança' => 199.9)
      expect(rows.first.keys.join(' ')).not_to match(/senha|password|anydesk|rdp/i)
      expect(export.file.download).not_to include('segredo-do-banco')
    end

    it 'respeita o periodo e a situacao' do
      create(:company, account: account, name: 'Antiga').update_columns(created_at: Time.zone.parse('2026-01-10'))
      create(:company, account: account, name: 'Nova').update_columns(created_at: Time.zone.parse('2026-11-10'))
      create(:company, account: account, name: 'Inativa', status: 'inactive').update_columns(created_at: Time.zone.parse('2026-11-12'))

      period = read_sheet(run_export('companies', 'created_from' => '2026-11-01', 'created_to' => '2026-11-30'), 'Clientes')
      active = read_sheet(run_export('companies', 'created_from' => '2026-11-01', 'status' => 'active'), 'Clientes')

      expect(period.pluck('Nome')).to contain_exactly('Nova', 'Inativa')
      expect(active.pluck('Nome')).to eq(['Nova'])
    end

    it 'texto que parece formula sai como texto, nao como formula' do
      create(:company, account: account, name: '=1+1')

      rows = read_sheet(run_export('companies'), 'Clientes')

      expect(rows.first['Nome']).to eq('=1+1')
    end
  end

  describe 'Solicitantes' do
    it 'traz o contato e a empresa, sem dado de senha' do
      company = create(:company, account: account, name: 'Padaria Alfa')
      create(:contact, account: account, name: 'Renan', email: 'renan@alfa.com', company: company)

      rows = read_sheet(run_export('contacts'), 'Solicitantes')

      expect(rows.first).to include('Nome' => 'Renan', 'E-mail' => 'renan@alfa.com', 'Empresa principal' => 'Padaria Alfa')
      expect(rows.first.keys.join(' ')).not_to match(/senha|password|token/i)
    end
  end

  describe 'Tickets' do
    let(:column) { create(:ticket_column, team: team, name: 'Em andamento') }
    let(:category) { create(:ticket_category, team: team) }
    let!(:ticket) do
      create(:ticket, account: account, ticket_column: column, team: team, ticket_category: category,
                      title: 'Erro na NFe', compile_modules: ['DS Comercial', 'DS Fiscal'], compile_dll: true)
    end

    it 'traz o ticket com os modulos para compilar e a DLL' do
      rows = read_sheet(run_export('tickets'), 'Tickets')

      expect(rows.size).to eq(1)
      expect(rows.first).to include('Título' => 'Erro na NFe', 'Módulos para compilar' => 'DS Comercial; DS Fiscal',
                                    'Compilar DLL' => 'Sim')
    end

    it 'traz os apontamentos de horas numa segunda aba, uma linha por apontamento' do
      user = create(:user, account: account, role: :agent, name: 'Ana Souza')
      ticket.ticket_time_entries.create!(account_id: account.id, user: user, hours: 1.5, worked_on: Date.new(2026, 11, 10),
                                         category: 'desenvolvimento', note: 'Investigação')

      rows = read_sheet(run_export('tickets'), 'Apontamentos')

      expect(rows.size).to eq(1)
      expect(rows.first).to include('Título' => 'Erro na NFe', 'Atendente' => 'Ana Souza', 'Horas' => 1.5,
                                    'Data' => '10/11/2026')
    end

    it 'filtra por Mesa e leva so os apontamentos dos tickets filtrados' do
      other_team = create(:team, account: account, name: 'suporte')
      other = create(:ticket, account: account, ticket_column: create(:ticket_column, team: other_team),
                              team: other_team, ticket_category: create(:ticket_category, team: other_team), title: 'Outro')

      rows = read_sheet(run_export('tickets', 'team_id' => other_team.id.to_s), 'Tickets')

      expect(rows.pluck('Título')).to eq([other.title])
    end
  end

  describe 'Conversas' do
    it 'traz uma linha por conversa, com a quantidade de mensagens e sem o texto delas' do
      conversation = create(:conversation, account: account)
      create(:message, conversation: conversation, account: account, inbox: conversation.inbox, content: 'texto sigiloso')

      export = run_export('conversations')
      rows = read_sheet(export, 'Conversas')

      expect(rows.size).to eq(1)
      expect(rows.first).to include('Nº' => conversation.display_id, 'Qtde de mensagens' => 1)
      expect(export.file.download).not_to include('texto sigiloso')
    end

    it 'filtra por status' do
      create(:conversation, account: account, status: :resolved)
      open_one = create(:conversation, account: account, status: :open)

      rows = read_sheet(run_export('conversations', 'status' => 'open'), 'Conversas')

      expect(rows.pluck('Nº')).to eq([open_one.display_id])
    end
  end

  describe 'Projetos e Sprints' do
    it 'traz as duas abas' do
      create(:project, account: account, team: team, name: 'Implantação Alfa')
      create(:sprint, account: account, team: team, name: 'Sprint 7')

      export = run_export('projects')

      expect(read_sheet(export, 'Projetos').pluck('Nome')).to eq(['Implantação Alfa'])
      expect(read_sheet(export, 'Sprints').pluck('Nome')).to eq(['Sprint 7'])
    end
  end

  describe 'Equipe' do
    it 'traz usuarios, Mesas e Filas, sem senha nem token' do
      team.team_members.create!(user: admin)
      ServiceQueue.create!(account: account, team: team, name: 'Suporte')

      export = run_export('team')
      users = read_sheet(export, 'Usuários')

      expect(users.first).to include('Nome' => 'Ingrid', 'Função' => 'Administrador', 'Mesas' => team.name)
      expect(users.first.keys.join(' ')).not_to match(/senha|password|token/i)
      expect(read_sheet(export, 'Mesas').pluck('Nome')).to include(team.name)
      expect(read_sheet(export, 'Filas').pluck('Nome')).to eq(['Suporte'])
    end
  end

  describe 'quando nao da pra gerar' do
    it 'recusa uma exportacao grande demais, dizendo para restringir' do
      stub_const("#{described_class}::MAX_ROWS", 1)
      create_list(:company, 2, account: account)

      export = run_export('companies')

      expect(export).to be_failed
      expect(export.error_message).to include('limite')
      expect(export.file).not_to be_attached
    end

    it 'vira falha com mensagem, e nao fica processando para sempre' do
      allow(DataExports::Sheets).to receive(:for).and_raise(StandardError, 'quebrou')

      export = run_export('companies')

      expect(export).to be_failed
      expect(export.error_message).to eq(I18n.t('errors.data_export.failed', locale: :pt_BR))
    end
  end
end
