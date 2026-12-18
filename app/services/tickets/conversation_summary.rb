# O "Resumir conversa" do ticket. A IA pode passar dos 15 s em que o servidor corta a
# requisicao, entao quem fala com ela e' o Tickets::ConversationSummaryJob: a tela recebe
# `pending` e volta a perguntar (`waiting`).
class Tickets::ConversationSummary
  PENDING = 'pending'.freeze
  # Quanto tempo vale o "gerando" (se o job se perder, da' para pedir de novo) e o resultado.
  PENDING_TTL = 3.minutes
  RESULT_TTL = 2.minutes

  pattr_initialize [:ticket!, :user!, { waiting: false }]

  def perform
    state = Redis::Alfred.get(state_key)
    return { pending: true } if state == PENDING

    consume(state) || enqueue
  end

  # Chamado pelo job: fala com a IA e deixa o resultado para a proxima consulta.
  def generate
    result = I18n.with_locale(ticket.account.locale) do
      Captain::TicketSummaryService.new(account: ticket.account, ticket: ticket).perform
    end
    finish(result[:error] ? { error: result[:error] } : result.slice(:message, :title))
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: ticket.account).capture_exception
    finish(error: I18n.t('errors.ticket_summary.failed'))
  end

  private

  def state_key
    "TICKET_SUMMARY::#{ticket.id}:#{user.id}"
  end

  def enqueue
    # `nx`: quem pedir enquanto gera so' espera, sem enfileirar outro.
    claimed = Redis::Alfred.set(state_key, PENDING, nx: true, ex: PENDING_TTL.to_i)
    Tickets::ConversationSummaryJob.perform_later(ticket, user) if claimed
    { pending: true }
  end

  def finish(state)
    Redis::Alfred.setex(state_key, state.to_json, RESULT_TTL.to_i)
  end

  # O resultado so' vale para a tela que ficou esperando; um pedido novo o descarta.
  def consume(state)
    return if state.blank?

    Redis::Alfred.delete(state_key)
    JSON.parse(state).symbolize_keys if waiting
  end
end
