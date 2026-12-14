require 'rails_helper'

RSpec.describe ReportTimezone do
  let(:time) { Time.utc(2026, 12, 14, 13, 39) }

  it 'uses Brasilia time when the account has no timezone' do
    account = create(:account)

    expect(described_class.name_for(account)).to eq('America/Sao_Paulo')
    expect(described_class.stamp(account, time)).to eq('20261214-1039')
  end

  it 'respects the timezone of the account' do
    account = create(:account, reporting_timezone: 'UTC')

    expect(described_class.stamp(account, time)).to eq('20261214-1339')
  end
end
