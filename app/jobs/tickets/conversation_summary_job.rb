# Gera o resumo do ticket fora da requisicao (ver Tickets::ConversationSummary).
# Alguem esta' esperando na tela, por isso nao vai para as filas de baixa prioridade.
class Tickets::ConversationSummaryJob < ApplicationJob
  queue_as :medium

  def perform(ticket, user)
    Tickets::ConversationSummary.new(ticket: ticket, user: user).generate
  end
end
