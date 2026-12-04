require 'rails_helper'

RSpec.describe DataExports::CleanupJob do
  let(:account) { create(:account) }

  def completed_export(expires_at:)
    DataExport.create!(account: account, kind: 'team').tap do |export|
      export.file.attach(io: StringIO.new('x'), filename: 'a.xlsx', content_type: 'application/octet-stream')
      export.mark_completed!(row_count: 1)
      export.update!(expires_at: expires_at)
    end
  end

  it 'apaga o arquivo vencido e mantem o registro (a auditoria)' do
    expired = completed_export(expires_at: 1.day.ago)
    fresh = completed_export(expires_at: 3.days.from_now)

    described_class.perform_now

    expect(DataExport.exists?(expired.id)).to be(true)
    expect(expired.reload.file).not_to be_attached
    expect(fresh.reload.file).to be_attached
  end

  it 'fecha como falha a exportacao que ficou processando' do
    stuck = DataExport.create!(account: account, kind: 'team', status: :processing, started_at: 2.hours.ago)

    described_class.perform_now

    expect(stuck.reload).to be_failed
  end
end
