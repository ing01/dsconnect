require 'rails_helper'

# Anexo enviado pelo WhatsApp oficial (Meta): o arquivo sobe em POST /media. A Meta respondia
# "(#100) The parameter file is required" quando a parte `file` chegava sem nome e sem tipo.
describe Whatsapp::Providers::WhatsappCloudService do
  subject(:service) { described_class.new(whatsapp_channel: whatsapp_channel) }

  let(:whatsapp_channel) do
    create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
  end
  let(:conversation) { create(:conversation, inbox: whatsapp_channel.inbox) }
  let(:message) do
    create(:message, conversation: conversation, message_type: :outgoing, content: 'nota', inbox: whatsapp_channel.inbox)
  end
  let(:data) { "%PDF-1.4\n\xFF\xFE\x00binario\r\n".b }
  let(:blob) do
    instance_double(ActiveStorage::Blob, download: data, filename: ActiveStorage::Filename.new('Nota fiscal ç.pdf'),
                                         byte_size: data.bytesize)
  end
  let(:file) { double(blob: blob, content_type: 'application/pdf') } # rubocop:disable RSpec/VerifiedDoubles
  let(:attachment) { double(file: file) } # rubocop:disable RSpec/VerifiedDoubles
  let(:media_url) { 'https://graph.facebook.com/v24.0/123456789/media' }
  let(:json_headers) { { 'Content-Type' => 'application/json' } }

  describe 'corpo do envio do arquivo' do
    it 'leva o nome e o tipo do proprio anexo, e os bytes sem alterar' do
      body, boundary = service.send(:media_multipart_body, data, 'Nota fiscal ç.pdf', 'application/pdf')

      expect(boundary).to be_present
      expect(body).to include("name=\"file\"; filename=\"Nota fiscal c.pdf\"\r\nContent-Type: application/pdf\r\n\r\n".b)
      expect(body).to include(data)
      expect(body).to include("name=\"messaging_product\"\r\n\r\nwhatsapp".b)
      expect(body).to include("name=\"type\"\r\n\r\napplication/pdf".b)
      expect(body).to end_with("--#{boundary}--\r\n".b)
    end

    it 'um nome com aspas ou quebra de linha nao quebra o envio' do
      body, = service.send(:media_multipart_body, data, "a\"b\r\nc.pdf", 'application/pdf')

      expect(body).to include('filename="a_b__c.pdf"'.b)
    end

    it 'sem nome usa um padrao' do
      body, = service.send(:media_multipart_body, data, '', 'application/pdf')

      expect(body).to include('filename="arquivo"'.b)
    end
  end

  describe 'tipo do arquivo' do
    it 'usa o declarado' do
      expect(service.send(:media_content_type, blob, attachment)).to eq('application/pdf')
    end

    it 'sem tipo util, cai no da extensao do nome' do
      generic = double(file: double(content_type: 'application/octet-stream')) # rubocop:disable RSpec/VerifiedDoubles
      jpg = instance_double(ActiveStorage::Blob, filename: ActiveStorage::Filename.new('foto.jpg'))

      expect(service.send(:media_content_type, jpg, generic)).to eq('image/jpeg')
    end
  end

  describe '#upload_media' do
    it 'envia como multipart com o mesmo boundary do corpo e devolve o id' do
      stub = stub_request(:post, media_url)
             .with do |request|
               boundary = request.headers['Content-Type'].to_s[%r{\Amultipart/form-data; boundary=(.+)\z}, 1]
               boundary.present? && request.body.to_s.b.include?("--#{boundary}")
             end
             .to_return(status: 200, body: { id: 'media_9' }.to_json, headers: json_headers)

      expect(service.send(:upload_media, attachment, message)).to eq('media_9')
      expect(stub).to have_been_requested
    end

    it 'recusado pela Meta: registra o que foi enviado, marca a mensagem como falha e nao devolve id' do
      stub_request(:post, media_url)
        .to_return(status: 400, body: { error: { message: '(#100) The parameter file is required.' } }.to_json,
                   headers: json_headers)
      allow(Rails.logger).to receive(:warn)

      expect(service.send(:upload_media, attachment, message)).to be_nil
      expect(message.reload.status).to eq('failed')
      expect(message.external_error).to include('file is required')
      expect(Rails.logger).to have_received(:warn).with(%r{upload de midia recusado.*file is required.*tipo=application/pdf})
    end
  end
end
