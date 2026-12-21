require 'rails_helper'

describe Channels::Whatsapp::UazapiAvatarJob do
  let(:contact) { create(:contact, phone_number: '+5511911112222') }
  let(:provider) { instance_double(Whatsapp::Providers::WhatsappUazapiService, profile_picture_url: 'https://pps.test/foto.png') }
  let(:channel) { instance_double(Channel::Whatsapp, provider_service: provider) }
  let(:picture) { Rails.root.join('spec/assets/avatar.png') }

  before do
    stub_request(:get, 'https://pps.test/foto.png').to_return(status: 200, body: File.binread(picture), headers: { 'Content-Type' => 'image/png' })
    allow(Resolv).to receive(:getaddresses).and_call_original
    allow(Resolv).to receive(:getaddresses).with('pps.test').and_return(['93.184.216.34'])
  end

  it 'guarda a foto do WhatsApp no contato' do
    described_class.new.perform(contact, channel)

    expect(contact.reload.avatar).to be_attached
    expect(contact.additional_attributes['whatsapp_avatar_blob_id']).to eq(contact.avatar.blob.id)
    expect(described_class.own_photo?(contact)).to be(false)
  end

  it 'nao troca a foto enviada pela equipe' do
    contact.avatar.attach(io: File.open(picture), filename: 'minha.png', content_type: 'image/png')

    described_class.new.perform(contact, channel)

    expect(provider).not_to have_received(:profile_picture_url)
    expect(contact.reload.avatar.filename.to_s).to eq('minha.png')
  end

  it 'consulta no maximo uma vez por semana' do
    allow(described_class).to receive(:perform_later)

    2.times { described_class.schedule(contact, channel) }

    expect(described_class).to have_received(:perform_later).once
  end
end
