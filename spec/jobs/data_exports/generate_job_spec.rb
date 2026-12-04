require 'rails_helper'

RSpec.describe DataExports::GenerateJob do
  let(:account) { create(:account) }
  let(:export) { DataExport.create!(account: account, kind: 'team') }

  it 'gera o arquivo de um pedido pendente' do
    described_class.perform_now(export.id)

    expect(export.reload).to be_completed
  end

  it 'nao gera de novo um pedido que ja foi tratado' do
    export.update!(status: :completed)
    allow(DataExports::Generator).to receive(:new)

    described_class.perform_now(export.id)

    expect(DataExports::Generator).not_to have_received(:new)
  end
end
