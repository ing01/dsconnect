require 'rails_helper'

# Quem escreve com Shift+Enter no editor completo (como o da mensagem de saudacao
# da caixa de entrada) grava a quebra "dura" do markdown: barra invertida + quebra
# de linha. Nos canais de texto isso precisa chegar como quebra de linha.
RSpec.describe Messages::MarkdownRendererService do
  let(:hard_break_content) { "Ola!\\\nSeja bem-vindo.\\\n\\\nComo podemos ajudar?" }
  let(:trailing_spaces_content) { "Ola!  \nSeja bem-vindo." }

  %w[Channel::Whatsapp Channel::Telegram Channel::Sms Channel::Line].each do |channel_type|
    context "when channel is #{channel_type}" do
      it 'keeps the line breaks of a backslash hard break' do
        result = described_class.new(hard_break_content, channel_type).render
        expect(result).to include("Ola!\nSeja bem-vindo.")
        expect(result).not_to include('\\')
        expect(result.scan("\n").count).to be >= 3
      end

      it 'keeps the line break of a trailing-spaces hard break' do
        result = described_class.new(trailing_spaces_content, channel_type).render
        expect(result).to include("Ola!\nSeja bem-vindo.")
      end
    end
  end

  it 'does not touch code blocks' do
    content = "antes\n```\ncodigo\\\n```\ndepois"
    result = described_class.new(content, 'Channel::Whatsapp').render
    expect(result).to include('codigo\\')
  end
end
