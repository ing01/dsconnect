require 'rails_helper'

RSpec.describe DataExport do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ingrid') }

  def build_export(kind: 'tickets', filters: {})
    described_class.new(account: account, user: admin, kind: kind, filters: filters)
  end

  it 'comeca pendente e guarda o nome de quem pediu' do
    export = build_export.tap(&:save!)

    expect(export).to be_pending
    expect(export.requested_by_name).to eq('Ingrid')
  end

  it 'recusa um tipo que nao existe' do
    expect(build_export(kind: 'senhas')).not_to be_valid
  end

  describe 'filtros' do
    it 'descarta o que o tipo nao aceita' do
      export = build_export(kind: 'contacts', filters: { 'created_from' => '2026-01-01', 'status' => 'open', 'team_id' => '3' })
      export.valid?

      expect(export.filters).to eq('created_from' => '2026-01-01')
    end

    it 'a Equipe nao aceita filtro nenhum' do
      export = build_export(kind: 'team', filters: { 'created_from' => '2026-01-01' })
      export.valid?

      expect(export.filters).to eq({})
    end

    it 'recusa data invalida e periodo que termina antes de comecar' do
      expect(build_export(filters: { 'created_from' => 'ontem' })).not_to be_valid
      expect(build_export(filters: { 'created_from' => '2026-02-01', 'created_to' => '2026-01-01' })).not_to be_valid
    end

    it 'recusa status que nao existe naquele tipo' do
      expect(build_export(kind: 'tickets', filters: { 'status' => 'open' })).to be_valid
      expect(build_export(kind: 'tickets', filters: { 'status' => 'voando' })).not_to be_valid
    end

    it 'recusa id que nao e numero' do
      expect(build_export(filters: { 'team_id' => '1; drop table' })).not_to be_valid
    end
  end

  describe '#downloadable?' do
    let(:export) { build_export.tap(&:save!) }

    def attach_file
      export.file.attach(io: StringIO.new('x'), filename: 'a.xlsx', content_type: 'application/octet-stream')
    end

    it 'so quando concluida, com arquivo e dentro do prazo' do
      expect(export).not_to be_downloadable
      attach_file
      export.mark_completed!(row_count: 1)

      expect(export).to be_downloadable
      export.update!(expires_at: 1.minute.ago)
      expect(export).not_to be_downloadable
    end
  end
end
