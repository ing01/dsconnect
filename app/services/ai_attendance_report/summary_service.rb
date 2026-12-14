# Pede a IA da conta o que o cliente pediu e como o atendimento terminou. Usa a mesma
# integracao das outras tarefas de IA (chave da conta em Integracoes > OpenAI).
class AiAttendanceReport::SummaryService < Captain::BaseTaskService
  SCHEMA = {
    type: 'object',
    properties: { pedido: { type: 'string' }, resolucao: { type: 'string' } },
    required: %w[pedido resolucao],
    additionalProperties: false
  }.freeze
  MESSAGES = 60
  MESSAGE_LIMIT = 600

  PROMPT = <<~TEXT.freeze
    Você resume um atendimento de suporte para o gestor da equipe. A conversa vem com uma
    fala por linha. Responda em português, sem inventar nada que não esteja nela.
    - "pedido": em uma frase curta, o que o cliente precisava. Se ele só cumprimentou,
      agradeceu ou se despediu, devolva texto vazio.
    - "resolucao": em até duas frases, o que foi orientado ou feito e como terminou
      (resolvido, repassado ao suporte, sem retorno do cliente). Se não houve pedido,
      devolva texto vazio.
  TEXT

  pattr_initialize [:account!, :messages!]

  # { pedido:, resolucao: } ou nil (IA desligada, sem chave ou com erro).
  def perform
    return if transcript.blank?

    response = make_api_call(messages: prompt_messages, model: configured_chat_model, schema: SCHEMA)
    parse(response[:message]) unless response[:error]
  end

  private

  def use_account_openai_hook?
    true
  end

  def event_name
    'ai_attendance_summary'
  end

  def prompt_messages
    [{ role: 'system', content: PROMPT }, { role: 'user', content: transcript }]
  end

  def transcript
    @transcript ||= messages.last(MESSAGES).filter_map { |message| line(message) }.join("\n")
  end

  def line(message)
    text = AiAttendanceReport::Entry.text_of(message).squish
    return if text.blank?

    "#{speaker(message)}: #{text.truncate(MESSAGE_LIMIT)}"
  end

  def speaker(message)
    return 'Cliente' if message.incoming?
    return 'Nota interna' if message.private?

    message.sender_type == 'AgentBot' ? 'IA' : 'Atendente'
  end

  def parse(message)
    data = (message.is_a?(String) ? JSON.parse(message) : message).with_indifferent_access
    { pedido: data[:pedido].to_s.strip, resolucao: data[:resolucao].to_s.strip }
  rescue JSON::ParserError, TypeError, NoMethodError
    nil
  end
end
