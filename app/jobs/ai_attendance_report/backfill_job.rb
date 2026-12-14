# Gera as fichas que faltam no relatorio, UMA POR VEZ: cada job faz uma e enfileira o
# resto, ocupando no maximo um trabalhador por conta. Com um job por conversa, o relatorio
# enchia todos os trabalhadores e parava transcricao, atribuicao em massa e o resto.
class AiAttendanceReport::BackfillJob < ApplicationJob
  queue_as :deferred

  # Se a cadeia morrer no meio (deploy, reinicio), a trava cai sozinha depois disto.
  LOCK_SECONDS = 10 * 60
  # IA fora do ar ou no limite de uso: para em vez de insistir nas outras.
  MAX_FAILURES = 3

  def self.lock_key(account_id)
    "ai_attendance_backfill:#{account_id}"
  end

  # So' uma cadeia por conta: abrir o relatorio de novo nao empilha pedidos.
  def self.start(account, ids)
    return if ids.empty?
    return unless ::Redis::Alfred.set(lock_key(account.id), 1, nx: true, ex: LOCK_SECONDS)

    perform_later(account.id, ids)
  end

  def perform(account_id, ids, failures = 0)
    conversation = Conversation.find_by(account_id: account_id, id: ids.first)
    failures = generated?(conversation) ? 0 : failures + 1 if conversation
    rest = ids.drop(1)
    return ::Redis::Alfred.delete(self.class.lock_key(account_id)) if rest.empty? || failures >= MAX_FAILURES

    ::Redis::Alfred.setex(self.class.lock_key(account_id), 1, LOCK_SECONDS)
    self.class.perform_later(account_id, rest, failures)
  end

  private

  def generated?(conversation)
    AiAttendanceReport::SummarizeJob.perform_now(conversation)
    messages = AiAttendanceReport::Record.messages(conversation)
    messages.empty? || AiAttendanceReport::Record.current?(AiAttendanceReport::Record.read(conversation), messages.last.id)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
    false
  end
end
