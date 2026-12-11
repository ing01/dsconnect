require 'rails_helper'

# Envio de texto pela UAZAPI: quando ela recusa, a mensagem tem que ficar marcada como
# falha, com o motivo. A UAZAPI manda o erro como TEXTO ({ "error": "..." }); isso
# derrubava o envio (NoMethodError) e deixava a mensagem "enviada" sem nunca ter saido.
describe Whatsapp::Providers::WhatsappUazapiService do
  let(:channel) do
    allow_any_instance_of(described_class).to receive(:setup_webhook!) # rubocop:disable RSpec/AnyInstance
    create(:channel_whatsapp, provider: 'uazapi', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'token' => 'segredo', 'base_url' => 'https://uaz.test',
                                                 'typing_delay_min_seconds' => '0', 'typing_delay_max_seconds' => '0' })
  end
  let(:conversation) { create(:conversation, inbox: channel.inbox, account: channel.account) }
  let(:message) do
    create(:message, conversation: conversation, inbox: channel.inbox, account: channel.account, message_type: :outgoing,
                     content: 'Oi')
  end
  let(:send_url) { 'https://uaz.test/send/text' }

  it 'devolve o id da mensagem quando a UAZAPI aceita' do
    stub_request(:post, send_url).to_return(status: 200, body: { messageid: 'ABC123' }.to_json,
                                            headers: { 'Content-Type' => 'application/json' })

    expect(channel.send_message('5511999990000', message)).to eq('ABC123')
  end

  it 'marca a mensagem como falha, com o motivo, quando o erro vem como texto' do
    stub_request(:post, send_url).to_return(status: 500, body: { error: 'WhatsApp disconnected' }.to_json,
                                            headers: { 'Content-Type' => 'application/json' })

    expect(channel.send_message('5511999990000', message)).to be_nil

    expect(message.reload).to be_failed
    expect(message.external_error).to eq('WhatsApp disconnected')
  end

  it 'marca como falha tambem quando a resposta de erro nao e JSON e nao tem frase de status' do
    stub_request(:post, send_url).to_return(status: [502, ''], body: 'Bad Gateway', headers: { 'Content-Type' => 'text/plain' })

    expect(channel.send_message('5511999990000', message)).to be_nil

    expect(message.reload).to be_failed
    expect(message.external_error).to eq('HTTP 502')
  end

  describe 'numero com e sem o 9 (celular antigo no WhatsApp)' do
    let(:not_on_whatsapp) do
      { status: 500, body: { error: 'the number 5567934216677@s.whatsapp.net is not on WhatsApp' }.to_json,
        headers: { 'Content-Type' => 'application/json' } }
    end

    def stub_send(number, response)
      stub_request(:post, send_url).with { |request| JSON.parse(request.body)['number'] == number }.to_return(response)
    end

    it 'tenta o numero sem o 9, entrega e passa a usar esse no contato' do
      conversation.contact_inbox.update!(source_id: '5567934216677')
      stub_send('5567934216677', not_on_whatsapp)
      sent = stub_send('556734216677', status: 200, body: { messageid: 'OK1' }.to_json,
                                       headers: { 'Content-Type' => 'application/json' })

      expect(channel.send_message('5567934216677', message)).to eq('OK1')

      expect(sent).to have_been_requested
      expect(conversation.contact_inbox.reload.source_id).to eq('556734216677')
      expect(conversation.contact.reload.phone_number).not_to eq('+556734216677')
    end

    it 'tenta o numero com o 9 quando o guardado nao tem' do
      stub_send('556734216677', not_on_whatsapp)
      stub_send('5567934216677', status: 200, body: { messageid: 'OK2' }.to_json, headers: { 'Content-Type' => 'application/json' })

      expect(channel.send_message('556734216677', message)).to eq('OK2')
    end

    it 'sem alternativa que funcione, marca a mensagem como falha com o motivo' do
      stub_send('5567934216677', not_on_whatsapp)
      stub_send('556734216677', not_on_whatsapp)

      expect(channel.send_message('5567934216677', message)).to be_nil

      expect(message.reload).to be_failed
      expect(message.external_error).to include('not on WhatsApp')
    end

    it 'nao tenta outro numero quando o erro e de outra coisa' do
      stub = stub_request(:post, send_url).to_return(status: 500, body: { error: 'WhatsApp disconnected' }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })

      channel.send_message('5567934216677', message)

      expect(stub).to have_been_requested.once
    end
  end
end
