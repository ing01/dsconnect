require 'rails_helper'

RSpec.describe Inboxes::ArchiveConversationsService do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, name: 'Whatsapp Suporte') }

  it 'does nothing when the inbox has no conversations' do
    expect(described_class.new(inbox).perform).to be_nil
    expect(account.inboxes.where(name: 'Whatsapp Suporte (arquivo)')).to be_empty
  end

  it 'moves conversations, messages and contact inboxes to an archive inbox' do
    agent = create(:user, account: account, role: :agent)
    create(:inbox_member, user: agent, inbox: inbox)
    conversation = create(:conversation, account: account, inbox: inbox)
    message = create(:message, account: account, inbox: inbox, conversation: conversation)

    archive = described_class.new(inbox).perform

    expect(archive.name).to eq('Whatsapp Suporte (arquivo)')
    expect(archive.channel).to be_a(Channel::Api)
    expect(conversation.reload.inbox_id).to eq(archive.id)
    expect(message.reload.inbox_id).to eq(archive.id)
    expect(conversation.contact_inbox.reload.inbox_id).to eq(archive.id)
    expect(archive.members).to include(agent)
    expect(inbox.reload.conversations).to be_empty
  end
end
