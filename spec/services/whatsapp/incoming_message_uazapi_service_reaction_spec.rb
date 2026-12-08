require 'rails_helper'

# Reacao do cliente (UAZAPI): antes virava o aviso amarelo "mensagem nao
# suportada"; agora marca o emoji na mensagem reagida.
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
  let!(:target) { create(:message, account: channel.account, inbox: channel.inbox, message_type: :outgoing, source_id: '3EB0ALVO') }

  def react(emoji, extra = {})
    message = {
      messageid: "3EB0#{SecureRandom.hex(6)}", chatid: '5511911112222@s.whatsapp.net', sender_pn: '5511911112222@s.whatsapp.net',
      fromMe: false, isGroup: false, messageType: 'ReactionMessage', reaction: '3EB0ALVO', text: emoji
    }.merge(extra)
    params = { EventType: 'messages', token: 'segredo', message: message }.with_indifferent_access
    described_class.new(inbox: channel.inbox, params: params).perform
    target.reload.content_attributes['reactions']
  end

  it 'marca o emoji na mensagem reagida, sem criar mensagem nem conversa' do
    expect { react('👍') }.not_to(change { [Message.count, Conversation.count] })
    expect(target.reload.content_attributes['reactions'].pluck('emoji')).to eq(['👍'])
  end

  it 'troca e remove a reacao do mesmo contato' do
    react('👍')
    expect(react('❤️').pluck('emoji')).to eq(['❤️'])
    expect(react('')).to eq([])
  end

  it 'le o emoji e o alvo de content em JSON, com id prefixado pelo numero' do
    content = { key: { ID: '3EB0ALVO' }, text: '🙏' }.to_json

    expect(react('', reaction: '5511900000000:3EB0ALVO', content: content).pluck('emoji')).to eq(['🙏'])
  end

  it 'reacao a mensagem desconhecida e ignorada' do
    expect { react('👍', reaction: 'NAOEXISTE') }.not_to change(Message, :count)
    expect(target.reload.content_attributes['reactions']).to be_nil
  end
end
