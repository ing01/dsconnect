require 'rails_helper'

RSpec.describe Conversation do
  let(:account) { create(:account) }
  let(:team) { create(:team, account: account) }
  let(:queue) { ServiceQueue.create!(account: account, team: team, name: 'Suporte') }
  let(:noon) { Time.zone.parse('2026-12-18 12:00') }

  def waiting(priority, at)
    travel_to(at) { create(:conversation, account: account, queue_id: queue.id, team: team, priority: priority) }
  end

  def order_of_queue
    described_class.where(queue_id: queue.id).sort_on_queue_position.to_a
  end

  it 'starts the clock with the priority target and stops when an agent takes it' do
    conversation = waiting(:high, noon)
    expect(conversation.queue_due_at).to be_within(1.second).of(noon + 30.minutes)

    conversation.update!(assignee: create(:user, account: account))
    expect(conversation.queue_due_at).to be_nil
  end

  it 'treats no priority as medium and recalculates from the same entry' do
    conversation = waiting(nil, noon)
    expect(conversation.queue_due_at).to be_within(1.second).of(noon + 1.hour)

    travel_to(noon + 10.minutes) { conversation.update!(priority: :low) }
    expect(conversation.queue_due_at).to be_within(1.second).of(noon + 2.hours)
  end

  it 'uses the targets configured on the queue' do
    queue.update!(attendance_targets: { 'high' => 5 })

    expect(waiting(:high, noon).queue_due_at).to be_within(1.second).of(noon + 5.minutes)
  end

  it 'puts an old low ahead of a new high, and urgent ahead of both' do
    low = waiting(:low, noon)
    early_high = waiting(:high, noon + 30.minutes)
    late_high = waiting(:high, noon + 3.hours)
    urgent = waiting(:urgent, noon + 4.hours)

    expect(order_of_queue).to eq([urgent, early_high, low, late_high])
  end
end
