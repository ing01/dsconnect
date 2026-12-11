require 'rails_helper'

RSpec.describe Conversations::ListPreloader do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }

  def conversation_with(*types, seen_at: 1.hour.ago)
    conversation = create(:conversation, account: account, inbox: inbox, agent_last_seen_at: seen_at)
    types.each_with_index do |type, index|
      create(:message, account: account, inbox: inbox, conversation: conversation,
                       message_type: type, created_at: (types.size - index).minutes.ago)
    end
    conversation
  end

  # O que o partial calculava sem pre-carregamento, para comparar.
  def expected_for(conversation)
    fresh = Conversation.find(conversation.id)
    {
      last_message: fresh.messages.where(account_id: account.id).last&.id,
      last_non_activity_message: fresh.messages.where(account_id: account.id).non_activity_messages.first&.id,
      unread_count: fresh.unread_incoming_messages.count
    }
  end

  it 'traz o mesmo que as consultas por conversa' do
    conversations = [
      conversation_with(:incoming, :outgoing, :activity),
      conversation_with(:incoming, :incoming),
      conversation_with(:outgoing),
      conversation_with(:incoming, seen_at: nil),
      create(:conversation, account: account, inbox: inbox)
    ]
    expected = conversations.to_h { |c| [c.id, expected_for(c)] }

    loaded = Conversation.where(id: conversations.map(&:id)).to_a
    described_class.new(loaded).perform

    loaded.each do |conversation|
      preload = conversation.list_preload
      expect(
        last_message: preload[:last_message]&.id,
        last_non_activity_message: preload[:last_non_activity_message]&.id,
        unread_count: preload[:unread_count]
      ).to eq(expected[conversation.id])
      expect(conversation.unread_incoming_count).to eq(expected[conversation.id][:unread_count])
    end
  end

  it 'limita as nao lidas a 10, como antes' do
    twelve_incoming = Array.new(12, :incoming)
    conversation = conversation_with(*twelve_incoming)
    loaded = Conversation.where(id: conversation.id).to_a

    described_class.new(loaded).perform

    expect(loaded.first.list_preload[:unread_count]).to eq(10)
  end

  it 'a mensagem pre-carregada ja aponta para a conversa e gera o mesmo payload' do
    conversation = conversation_with(:incoming)
    loaded = Conversation.where(id: conversation.id).to_a
    described_class.new(loaded).perform
    message = loaded.first.list_preload[:last_message]

    expect(message.association(:conversation).loaded?).to be(true)
    expect(message.push_event_data.except(:conversation))
      .to eq(Message.find(message.id).push_event_data.except(:conversation))
  end

  it 'lista vazia nao consulta nada' do
    expect(described_class.new([]).perform).to eq([])
  end
end
