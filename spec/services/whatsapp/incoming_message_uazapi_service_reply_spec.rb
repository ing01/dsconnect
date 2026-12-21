require 'rails_helper'

# Citacao ("Responder") nos dois sentidos e aviso de numero desconectado (UAZAPI).
describe Whatsapp::IncomingMessageUazapiService do
  after do
    Redis::Alfred.scan_each(match: 'MESSAGE_SOURCE_KEY::*') { |key| Redis::Alfred.delete(key) }
    channel.reauthorized!
  end

  let(:channel) do
    allow_any_instance_of(Whatsapp::Providers::WhatsappUazapiService).to receive(:setup_webhook!) # rubocop:disable RSpec/AnyInstance
    create(:channel_whatsapp, provider: 'uazapi', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'token' => 'segredo', 'base_url' => 'https://uaz.test' })
  end

  def deliver(payload)
    described_class.new(inbox: channel.inbox, params: { token: 'segredo' }.merge(payload).with_indifferent_access).perform
  end

  def incoming(id, extra = {})
    deliver(EventType: 'messages',
            message: { messageid: id, chatid: '5511911112222@s.whatsapp.net', fromMe: false, isGroup: false,
                       messageType: 'Conversation', text: 'oi' }.merge(extra))
  end

  def connection_event(status)
    deliver(EventType: 'connection', instance: { status: status })
  end

  it 'liga a resposta do cliente a mensagem citada' do
    incoming('AAA')
    incoming('BBB', quoted: 'AAA')

    first, second = channel.inbox.messages.order(:id).to_a
    expect(second.content_attributes['in_reply_to']).to eq(first.id)
  end

  it 'le a citacao pelo contextInfo quando quoted vem vazio' do
    incoming('AAA')
    incoming('BBB', quoted: '', content: { contextInfo: { stanzaID: 'AAA' } })

    expect(channel.inbox.messages.order(:id).last.content_attributes['in_reply_to_external_id']).to eq('AAA')
  end

  it 'envia a citacao quando o atendente responde uma mensagem' do
    incoming('AAA')
    conversation = channel.inbox.conversations.last
    reply = create(:message, conversation: conversation, account: channel.account, inbox: channel.inbox,
                             message_type: :outgoing, content_attributes: { in_reply_to_external_id: 'AAA' })
    request = stub_request(:post, 'https://uaz.test/send/text')
              .with(body: hash_including('replyid' => 'AAA'))
              .to_return(status: 200, body: { messageid: 'CCC' }.to_json, headers: { 'Content-Type' => 'application/json' })

    channel.provider_service.send_message('5511911112222', reply)

    expect(request).to have_been_requested
  end

  it 'marca a caixa quando desconecta, avisa uma vez so e desmarca quando volta' do
    expect(channel).to receive(:send_channel_reauthorization_email).once
    allow(channel.inbox).to receive(:channel).and_return(channel)

    2.times { connection_event('disconnected') }
    expect(channel.reauthorization_required?).to be(true)

    connection_event('connecting')
    expect(channel.reauthorization_required?).to be(true)

    connection_event('connected')
    expect(channel.reauthorization_required?).to be(false)
  end

  it 'mensagem chegando so desmarca se o status confirmar a conexao' do
    connection_event('disconnected')
    stub_request(:get, 'https://uaz.test/instance/status')
      .to_return(status: 200, body: { instance: { status: 'connected' } }.to_json,
                 headers: { 'Content-Type' => 'application/json' })

    incoming('DDD')

    expect(channel.reauthorization_required?).to be(false)
  end

  it 'ignora evento de conexao com token errado' do
    deliver(EventType: 'connection', token: 'outro', instance: { status: 'disconnected' })

    expect(channel.reauthorization_required?).to be(false)
  end

  it 'manda aos administradores o e-mail de desconexao da UAZAPI, em portugues' do
    create(:user, account: channel.account, role: :administrator)
    Current.account = channel.account
    allow_any_instance_of(AdministratorNotifications::ChannelNotificationsMailer).to receive(:smtp_config_set_or_development?).and_return(true) # rubocop:disable RSpec/AnyInstance, Layout/LineLength
    mail = AdministratorNotifications::ChannelNotificationsMailer.with(account: channel.account).whatsapp_web_disconnect(channel.inbox)

    expect(mail.subject).to eq("O WhatsApp da caixa #{channel.inbox.name} desconectou")
    expect(mail.body.encoded).to include('QR code')
    expect { channel.send_channel_reauthorization_email(:whatsapp_disconnect) }
      .to have_enqueued_mail(AdministratorNotifications::ChannelNotificationsMailer, :whatsapp_web_disconnect)
  end
end
