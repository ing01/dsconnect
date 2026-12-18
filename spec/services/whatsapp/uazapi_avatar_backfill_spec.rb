require 'rails_helper'

describe Whatsapp::UazapiAvatarBackfill do
  let(:channel) do
    allow_any_instance_of(Whatsapp::Providers::WhatsappUazapiService).to receive(:setup_webhook!) # rubocop:disable RSpec/AnyInstance
    create(:channel_whatsapp, provider: 'uazapi', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'token' => 'segredo', 'base_url' => 'https://uaz.test' })
  end
  let(:output) { StringIO.new }
  let!(:contact) do
    create(:contact, account: channel.account, phone_number: '+5511911112222').tap do |record|
      create(:contact_inbox, contact: record, inbox: channel.inbox, source_id: '5511911112222')
    end
  end

  def run
    described_class.new(interval: 0, limit: nil, output: output).perform
  end

  def stub_status(status)
    stub_request(:get, 'https://uaz.test/instance/status')
      .to_return(status: 200, body: { instance: { status: status } }.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  it 'consulta cada contato uma vez, mesmo rodando de novo' do
    stub_status('connected')
    avatar = stub_request(:post, 'https://uaz.test/chat/avatar')
             .to_return(status: 200, body: { url: '' }.to_json, headers: { 'Content-Type' => 'application/json' })

    2.times { run }

    expect(avatar).to have_been_requested.once
    expect(contact.reload.additional_attributes['whatsapp_avatar_checked_at']).to be_present
  end

  it 'nao marca ninguem quando o numero esta desconectado' do
    stub_status('disconnected')

    run

    expect(contact.reload.additional_attributes['whatsapp_avatar_checked_at']).to be_blank
    expect(output.string).to include('desconectado')
  end
end
