require 'rails_helper'

RSpec.describe Notification::RemoveDuplicateNotificationJob do
  let(:user) { create(:user) }
  let(:conversation) { create(:conversation) }

  it 'enqueues the job' do
    duplicate_notification = create(:notification, user: user, notification_type: 'conversation_creation', primary_actor: conversation)
    expect do
      described_class.perform_later(duplicate_notification)
    end.to have_enqueued_job(described_class)
      .on_queue('default')
  end

  it 'removes duplicate notifications' do
    create(:notification, user: user, notification_type: 'conversation_creation', primary_actor: conversation)
    duplicate_notification = create(:notification, user: user, notification_type: 'conversation_creation', primary_actor: conversation)

    described_class.perform_now(duplicate_notification)
    expect(Notification.count).to eq(1)
  end

  it 'keeps the notice of another subject that has the same id' do
    account = conversation.account
    team = create(:team, account: account)
    column = create(:ticket_column, team: team, position: 0)
    ticket = create(:ticket, account: account, team: team, ticket_column: column, id: conversation.id)
    create(:notification, user: user, notification_type: 'conversation_creation', primary_actor: conversation)
    mention = create(:notification, user: user, account: account, notification_type: 'ticket_mention', primary_actor: ticket)

    described_class.perform_now(mention)

    expect(Notification.where(user: user).pluck(:primary_actor_type)).to contain_exactly('Conversation', 'Ticket')
  end
end
