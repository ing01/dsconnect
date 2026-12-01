require 'rails_helper'

# Cartao de contato enviado pelo cliente (UAZAPI): antes virava o aviso amarelo
# "mensagem nao suportada" e o nome e o numero se perdiam.
describe Whatsapp::IncomingMessageUazapiService do
  after do
    Redis::Alfred.scan_each(match: 'MESSAGE_SOURCE_KEY::*') { |key| Redis::Alfred.delete(key) }
  end

  let(:channel) do
    # Criar a caixa registra o webhook na UAZAPI: sem rede nos testes.
    allow_any_instance_of(Whatsapp::Providers::WhatsappUazapiService).to receive(:setup_webhook!) # rubocop:disable RSpec/AnyInstance
    create(:channel_whatsapp, provider: 'uazapi', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'token' => 'segredo', 'api_key' => 'x' })
  end
  let(:vcard) do
    "BEGIN:VCARD\nVERSION:3.0\nN:Souza;Carlos;;;\nFN:Carlos Souza\n" \
      "TEL;type=CELL;waid=5511988887777:+55 11 98888-7777\nEND:VCARD"
  end
  let(:content) { { displayName: 'Carlos Souza', vcard: vcard } }
  let(:message_type) { 'ContactMessage' }

  def params_for(message_type:, content:)
    {
      EventType: 'messages',
      token: 'segredo',
      message: {
        messageid: "3EB0#{SecureRandom.hex(6)}", chatid: '5511911112222@s.whatsapp.net',
        sender_pn: '5511911112222@s.whatsapp.net', senderName: 'Cliente', fromMe: false, isGroup: false,
        messageType: message_type, content: content
      }
    }.with_indifferent_access
  end

  def perform(message_type:, content:)
    described_class.new(inbox: channel.inbox, params: params_for(message_type: message_type, content: content)).perform
    channel.inbox.messages.order(:id).to_a
  end

  it 'mostra o contato com nome e telefone, e nao o aviso de nao suportada' do
    message = perform(message_type: message_type, content: content).first

    expect(message.content).to eq('Carlos Souza')
    expect(message.content_attributes['is_unsupported']).to be_blank
    attachment = message.attachments.first
    expect(attachment.file_type).to eq('contact')
    expect(attachment.fallback_title).to eq('+5511988887777')
    expect(attachment.meta['firstName']).to eq('Carlos Souza')
  end

  it 'aceita o conteudo como texto JSON' do
    message = perform(message_type: message_type, content: content.to_json).first

    expect(message.attachments.first.fallback_title).to eq('+5511988887777')
  end

  it 'cria um cartao por telefone quando o contato tem mais de um' do
    two_phones = vcard.sub('END:VCARD', "TEL;type=WORK:(11) 3333-4444\nEND:VCARD")

    message = perform(message_type: message_type, content: { vcard: two_phones }).first

    expect(message.attachments.map(&:fallback_title)).to eq(['+5511988887777', '+551133334444'])
  end

  it 'cria uma mensagem por contato quando vem mais de um' do
    messages = perform(
      message_type: 'ContactsArrayMessage',
      content: { contacts: [content, { displayName: 'Ana', vcard: "BEGIN:VCARD\nFN:Ana\nTEL:+5521977776666\nEND:VCARD" }] }
    )

    expect(messages.map(&:content)).to eq(['Carlos Souza', 'Ana'])
    expect(messages.last.attachments.first.fallback_title).to eq('+5521977776666')
  end

  it 'sem o cartao, usa o nome mostrado e ainda cria o contato' do
    message = perform(message_type: message_type, content: { displayName: 'Carlos Souza' }).first

    expect(message.content).to eq('Carlos Souza')
    expect(message.attachments.first.fallback_title).to eq('Phone number is not available')
  end

  it 'conteudo que nao da para ler continua como aviso' do
    message = perform(message_type: message_type, content: 'texto solto').first

    expect(message.content_attributes['is_unsupported']).to be true
    expect(message.attachments).to be_empty
  end

  it 'outros tipos continuam como estavam' do
    message = perform(message_type: 'LocationMessage', content: {}).first

    expect(message.content_attributes['is_unsupported']).to be true
  end
end
