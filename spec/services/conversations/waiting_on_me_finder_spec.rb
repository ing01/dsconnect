require 'rails_helper'

RSpec.describe Conversations::WaitingOnMeFinder do
  subject(:result) { described_class.new(account: account, user: agent).perform }

  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }

  before { create(:inbox_member, user: agent, inbox: inbox) }

  def conversation_for(assignee: agent, status: :open)
    # A fabrica marca a conversa como vista "agora"; aqui ela foi vista antes das mensagens.
    create(:conversation, account: account, inbox: inbox, assignee: assignee, status: status,
                          agent_last_seen_at: 10.minutes.ago)
  end

  def message_in(conversation, type, at:, private: false)
    create(:message, account: account, inbox: inbox, conversation: conversation,
                     message_type: type, private: private, created_at: at)
  end

  it 'traz a conversa minha em que o cliente escreveu por ultimo' do
    conversation = conversation_for
    message_in(conversation, :incoming, at: 2.minutes.ago)

    expect(result).to contain_exactly(a_hash_including(id: conversation.display_id))
    expect(result.first[:last_message_at]).to be_within(2).of(2.minutes.ago.to_i)
  end

  it 'nao traz quando a equipe ja respondeu' do
    conversation = conversation_for
    message_in(conversation, :incoming, at: 3.minutes.ago)
    message_in(conversation, :outgoing, at: 1.minute.ago)

    expect(result).to be_empty
  end

  it 'nota privada depois do cliente nao conta como resposta' do
    conversation = conversation_for
    message_in(conversation, :incoming, at: 3.minutes.ago)
    message_in(conversation, :outgoing, at: 1.minute.ago, private: true)

    expect(result.pluck(:id)).to eq([conversation.display_id])
  end

  it 'ignora atividade ao decidir qual foi a ultima mensagem' do
    conversation = conversation_for
    message_in(conversation, :incoming, at: 3.minutes.ago)
    message_in(conversation, :activity, at: 1.minute.ago)

    expect(result.pluck(:id)).to eq([conversation.display_id])
  end

  it 'nao traz quando a conversa ja foi vista depois da mensagem' do
    conversation = conversation_for
    message_in(conversation, :incoming, at: 3.minutes.ago)
    conversation.update!(agent_last_seen_at: 1.minute.ago, assignee_last_seen_at: 1.minute.ago)

    expect(result).to be_empty
  end

  it 'nao traz conversa de outra pessoa nem conversa resolvida' do
    other = create(:user, account: account, role: :agent)
    message_in(conversation_for(assignee: other), :incoming, at: 2.minutes.ago)
    resolved = conversation_for
    message_in(resolved, :incoming, at: 2.minutes.ago)
    resolved.update!(status: :resolved)

    expect(result).to be_empty
  end
end
