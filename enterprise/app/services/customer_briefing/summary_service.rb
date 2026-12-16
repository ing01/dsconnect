# Entrega o resumo da IA para a conversa: o guardado, se nada mudou, ou um novo.
#
# A IA pode passar dos 15 s em que o servidor corta a requisicao, entao quem a chama e' o
# CustomerBriefing::SummaryJob: a tela recebe `pending` e volta a perguntar (`waiting`).
class CustomerBriefing::SummaryService
  # Mudar o prompt ou o formato da resposta pede um numero novo aqui, para os
  # textos guardados serem refeitos.
  PROMPT_VERSION = 1
  RETENTION = 30.days
  # Erros que ja chegam com uma frase pensada para quem le (IA desligada, sem
  # chave, sem credito). Os demais sao mensagens tecnicas do provedor.
  EXPLAINED_ERROR_CODES = [401, 403, 429].freeze
  PENDING = 'pending'.freeze
  # Quanto tempo vale o "gerando" (se o job se perder, da' para pedir de novo) e o resultado.
  PENDING_TTL = 3.minutes
  RESULT_TTL = 2.minutes

  pattr_initialize [:conversation!, :user!, { company_id: nil, force: false, waiting: false }]

  def perform
    return { summary: nil, empty: true } if material.blank?

    state = Redis::Alfred.get(state_key)
    return { pending: true } if state == PENDING

    finished = consume(state)
    return finished if finished

    saved = saved_summary
    return payload(saved, cached: true) if saved && !force

    enqueue
  end

  # Chamado pelo job: fala com a IA e deixa o resultado para a proxima consulta.
  def generate
    return Redis::Alfred.delete(state_key) if material.blank?

    result = Captain::CustomerBriefingService.new(account: account, material: material).perform
    finish(result[:error] ? { error: error_message(result) } : { id: save(result[:message]).id })
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: account).capture_exception
    finish(error: I18n.t('captain.customer_briefing.failed'))
  end

  private

  delegate :account, :contact, to: :conversation

  def sources
    @sources ||= CustomerBriefing::Sources.new(conversation: conversation, user: user, company_id: company_id)
  end

  def material
    @material ||= CustomerBriefing::MaterialBuilder.new(sources: sources).perform
  end

  def state_key
    @state_key ||= "CUSTOMER_BRIEFING::#{conversation.id}:#{user.id}:#{sources.company&.id}"
  end

  def enqueue
    # `nx`: quem pedir enquanto gera so' espera, sem enfileirar outro.
    claimed = Redis::Alfred.set(state_key, PENDING, nx: true, ex: PENDING_TTL.to_i)
    CustomerBriefing::SummaryJob.perform_later(conversation, user, company_id) if claimed
    { pending: true }
  end

  def finish(state)
    Redis::Alfred.setex(state_key, state.to_json, RESULT_TTL.to_i)
  end

  # O resultado do job so' vale para a tela que ficou esperando por ele; um pedido novo o
  # descarta e segue o caminho normal.
  def consume(state)
    return if state.blank?

    Redis::Alfred.delete(state_key)
    return unless waiting

    result = JSON.parse(state)
    return { error: result['error'] } if result['error']

    record = CustomerBriefingSummary.find_by(account_id: account.id, id: result['id'])
    payload(record, cached: false) if record
  end

  def fingerprint
    @fingerprint ||= Digest::SHA256.hexdigest([PROMPT_VERSION, contact.id, sources.company&.id, material].join("\n"))
  end

  def saved_summary
    CustomerBriefingSummary.find_by(account_id: account.id, fingerprint: fingerprint)
  end

  def save(content)
    record = saved_summary || CustomerBriefingSummary.new(account: account, fingerprint: fingerprint)
    record.update!(contact: contact, company: sources.company, content: content, updated_at: Time.current)
    discard_old
    record
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    # Duas pessoas abriram ao mesmo tempo: vale o que foi guardado primeiro.
    saved_summary || raise
  end

  def discard_old
    CustomerBriefingSummary.where(contact_id: contact.id, updated_at: ...RETENTION.ago).delete_all
  end

  def payload(record, cached:)
    { summary: record.content, generated_at: record.updated_at.to_i, cached: cached }
  end

  def error_message(result)
    return result[:error] if EXPLAINED_ERROR_CODES.include?(result[:error_code])

    Rails.logger.warn "[CustomerBriefing] account=#{account.id} #{result[:error]}"
    I18n.t('captain.customer_briefing.failed')
  end
end
