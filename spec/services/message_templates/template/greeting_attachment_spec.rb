require 'rails_helper'

# Anexo na Mensagem de Saudacao (pedido da Ingrid, 2026-12-01): a caixa manda
# texto + video para todo cliente novo, sem precisar de Automacao.
describe MessageTemplates::Template::Greeting do
  let(:conversation) { create(:conversation) }
  let(:inbox) { conversation.inbox }

  def attach(name, content_type)
    inbox.greeting_attachment.attach(
      io: Rails.root.join('spec/assets', name).open, filename: name, content_type: content_type
    )
  end

  def greet
    described_class.new(conversation: conversation).perform
    conversation.messages.order(:id).to_a
  end

  it 'manda o texto como legenda do video, numa mensagem so' do
    inbox.update!(greeting_message: 'Fale com a gente no outro numero')
    attach('sample.mp4', 'video/mp4')

    messages = greet

    expect(messages.size).to eq(1)
    expect(messages.first.content).to eq('Fale com a gente no outro numero')
    expect(messages.first.attachments.first.file_type).to eq('video')
  end

  it 'manda so o video quando a saudacao nao tem texto' do
    attach('sample.mp4', 'video/mp4')

    messages = greet

    expect(messages.size).to eq(1)
    expect(messages.first.content).to be_nil
    expect(messages.first.attachments.size).to eq(1)
  end

  # Audio nao leva legenda no WhatsApp: o texto sumiria.
  it 'separa texto e audio em duas mensagens, texto primeiro' do
    inbox.update!(greeting_message: 'Ola!')
    attach('sample.mp3', 'audio/mpeg')

    first, second = greet

    expect(first.content).to eq('Ola!')
    expect(first.attachments).to be_empty
    expect(second.attachments.first.file_type).to eq('audio')
  end

  it 'separa quando o texto passa do limite de legenda' do
    inbox.update!(greeting_message: 'a' * 1100)
    attach('sample.mp4', 'video/mp4')

    expect(greet.size).to eq(2)
  end

  it 'mantem o arquivo da caixa quando a mensagem enviada e apagada' do
    attach('sample.mp4', 'video/mp4')
    greet.first.destroy!
    perform_enqueued_jobs

    expect(inbox.reload.greeting_attachment).to be_attached
    expect { inbox.greeting_attachment.download }.not_to raise_error
  end

  describe 'disparo pela primeira mensagem do cliente' do
    it 'envia a saudacao so com anexo, sem texto' do
      inbox.update!(greeting_enabled: true, greeting_message: nil)
      attach('sample.mp4', 'video/mp4')

      create(:message, conversation: conversation, message_type: :incoming, inbox: inbox, account: conversation.account)

      expect(conversation.messages.template.first&.attachments&.size).to eq(1)
    end
  end
end
