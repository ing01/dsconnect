require 'rails_helper'

# Mensagens do celular, edicoes e exclusoes (UAZAPI).
describe Whatsapp::IncomingMessageUazapiService do
  after do
    Redis::Alfred.scan_each(match: 'MESSAGE_SOURCE_KEY::*') { |key| Redis::Alfred.delete(key) }
  end

  let(:channel) do
    allow_any_instance_of(Whatsapp::Providers::WhatsappUazapiService).to receive(:setup_webhook!) # rubocop:disable RSpec/AnyInstance
    create(:channel_whatsapp, provider: 'uazapi', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'token' => 'segredo', 'base_url' => 'https://uaz.test' })
  end
  let(:messages) { channel.inbox.messages.where(message_type: %i[incoming outgoing]).order(:id) }

  def deliver(payload)
    described_class.new(inbox: channel.inbox, params: { token: 'segredo' }.merge(payload).with_indifferent_access).perform
  end

  def message(id, extra = {})
    deliver(EventType: 'messages',
            message: { messageid: id, chatid: '5511911112222@s.whatsapp.net', sender_pn: '5511911112222@s.whatsapp.net',
                       fromMe: false, isGroup: false, messageType: 'Conversation', text: 'oi' }.merge(extra))
  end

  def from_phone(id, extra = {})
    message(id, { fromMe: true, sender_pn: '5511000000000@s.whatsapp.net', text: 'respondi pelo celular' }.merge(extra))
  end

  it 'poe a mensagem do celular como nossa, na conversa do contato' do
    message('AAA')
    from_phone('BBB')

    reply = messages.last
    expect(reply).to be_outgoing
    expect(reply.content_attributes['external_echo']).to be(true)
    expect(reply.conversation_id).to eq(messages.first.conversation_id)
  end

  it 'tira a IA da conversa quando alguem responde pelo celular' do
    bot = create(:agent_bot, account: channel.account, bot_type: 'attendant')
    message('AAA')
    conversation = messages.first.conversation
    conversation.update!(status: :pending, assignee_agent_bot: bot, assignee: nil)

    from_phone('BBB')

    expect(conversation.reload).to be_open
    expect(conversation.assignee_agent_bot_id).to be_nil
  end

  it 'guarda o texto antigo quando a mensagem e editada' do
    message('AAA', text: 'preco 10')
    message('AAA2', text: 'preco 12', edited: 'AAA')

    expect(messages.count).to eq(1)
    expect(messages.first.content).to eq('preco 12')
    expect(messages.first.content_attributes['edit_history'].first['content']).to eq('preco 10')
  end

  it 'marca, sem sumir, a mensagem apagada no WhatsApp' do
    message('AAA')
    deliver(EventType: 'messages_update', type: 'DeletedMessage', state: 'Deleted', event: { MessageIDs: ['AAA'] })

    expect(messages.first.content).to eq('oi')
    expect(messages.first.content_attributes['deleted_on_whatsapp']).to be(true)
  end
end
