# Gera o "Resumo do cliente" fora da requisicao (ver CustomerBriefing::SummaryService).
# Alguem esta' esperando na tela, por isso nao vai para as filas de baixa prioridade.
class CustomerBriefing::SummaryJob < ApplicationJob
  queue_as :medium

  def perform(conversation, user, company_id = nil)
    CustomerBriefing::SummaryService.new(conversation: conversation, user: user, company_id: company_id).generate
  end
end
