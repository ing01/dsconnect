# Gera e grava a ficha de um atendimento. Sem IA disponivel nao grava nada: o relatorio
# segue com o que tira das proprias mensagens.
#
# `post_note`: no repasse, a ficha vai tambem como nota interna para quem assumir.
# `force`: gera de novo mesmo sem mensagem nova (botao "Atualizar").
# O `*` engole os argumentos de jobs enfileirados pela versao anterior.
class AiAttendanceReport::SummarizeJob < ApplicationJob
  queue_as :low

  def perform(conversation, *, post_note: false, force: false)
    messages = AiAttendanceReport::Record.messages(conversation)
    return if messages.empty?

    record = AiAttendanceReport::Record.read(conversation)
    record = generate(conversation, messages) if force || !AiAttendanceReport::Record.current?(record, messages.last.id)
    add_note(conversation, messages, record) if record && post_note
  end

  private

  def generate(conversation, messages)
    data = AiAttendanceReport::SummaryService.new(account: conversation.account, messages: messages).perform
    AiAttendanceReport::Record.write(conversation, messages.last.id, data) if data
  end

  def add_note(conversation, messages, record)
    bot = messages.reverse.find { |message| message.sender_type == 'AgentBot' }&.sender
    return if bot.blank? || record['pedido'].blank?

    I18n.with_locale(conversation.account.locale) do
      conversation.messages.create!(
        account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :outgoing,
        private: true, sender: bot,
        content: AiAttendanceReport::Record.note_text(record, AiAttendanceReport::Record.handoff(conversation, messages)),
        content_attributes: { attendant_agent: { event: 'record' } }
      )
    end
  end
end
