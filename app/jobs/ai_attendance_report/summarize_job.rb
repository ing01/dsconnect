# Gera e grava o resumo de uma conversa do relatorio "Atendimentos da IA". Sem IA
# disponivel nao grava nada: o relatorio segue com o que tira das proprias mensagens.
class AiAttendanceReport::SummarizeJob < ApplicationJob
  queue_as :low

  def perform(conversation, since, message_id)
    return if AiAttendanceReport::SummaryStore.read(conversation, message_id)

    messages = conversation.messages.where(message_type: %i[incoming outgoing])
                           .where('messages.created_at >= ?', since).where('messages.id <= ?', message_id)
                           .includes(:attachments).reorder(:created_at, :id).to_a
    summary = AiAttendanceReport::SummaryService.new(account: conversation.account, messages: messages).perform
    AiAttendanceReport::SummaryStore.write(conversation, message_id, summary) if summary
  end
end
