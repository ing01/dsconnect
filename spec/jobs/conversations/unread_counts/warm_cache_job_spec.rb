require 'rails_helper'

RSpec.describe Conversations::UnreadCounts::WarmCacheJob do
  let(:account) { create(:account) }
  let(:builder) { instance_double(Conversations::UnreadCounts::Builder, build_base!: true, build_assignment!: true) }
  let(:store) { Conversations::UnreadCounts::Store }

  before do
    account.enable_features!('conversation_unread_counts')
    allow(Conversations::UnreadCounts::Builder).to receive(:new).with(account).and_return(builder)
  end

  it 'rebuilds the base cache of an account that already uses it' do
    allow(store).to receive(:base_ready?).with(account.id).and_return(true)
    allow(store).to receive(:assignment_ready?).with(account.id).and_return(false)

    described_class.perform_now

    expect(builder).to have_received(:build_base!)
    expect(builder).not_to have_received(:build_assignment!)
  end

  it 'rebuilds the assignment cache too when it is ready' do
    allow(store).to receive(:base_ready?).with(account.id).and_return(true)
    allow(store).to receive(:assignment_ready?).with(account.id).and_return(true)

    described_class.perform_now

    expect(builder).to have_received(:build_base!)
    expect(builder).to have_received(:build_assignment!)
  end

  it 'leaves alone an account whose cache was never built' do
    allow(store).to receive(:base_ready?).with(account.id).and_return(false)
    allow(store).to receive(:assignment_ready?).with(account.id).and_return(false)

    described_class.perform_now

    expect(builder).not_to have_received(:build_base!)
    expect(builder).not_to have_received(:build_assignment!)
  end

  it 'keeps going when one account fails' do
    other = create(:account)
    other.enable_features!('conversation_unread_counts')
    other_builder = instance_double(Conversations::UnreadCounts::Builder, build_base!: true)
    allow(Conversations::UnreadCounts::Builder).to receive(:new).with(other).and_return(other_builder)
    allow(store).to receive(:base_ready?).and_return(true)
    allow(store).to receive(:assignment_ready?).and_return(false)
    allow(builder).to receive(:build_base!).and_raise(StandardError, 'boom')

    expect { described_class.perform_now }.not_to raise_error
    expect(other_builder).to have_received(:build_base!)
  end
end
