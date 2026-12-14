# Pede a IA da conta a ficha do atendimento (ver AiAttendanceReport::Record). Usa a mesma
# integracao das outras tarefas de IA (chave da conta em Integracoes > OpenAI).
class AiAttendanceReport::SummaryService < Captain::BaseTaskService
  # Lista fechada, para os assuntos poderem ser somados no relatorio.
  THEMES = [
    'Nota fiscal', 'Financeiro', 'Estoque', 'Vendas e PDV', 'Compras', 'Cadastros', 'Relatórios',
    'Acesso e senha', 'Instalação e sistema', 'Integrações', 'Comercial', 'Outros'
  ].freeze

  SCHEMA = {
    type: 'object',
    properties: {
      assunto: { type: 'string' }, tema: { type: 'string', enum: THEMES }, pedido: { type: 'string' },
      detalhes: { type: 'string' }, feito: { type: 'array', items: { type: 'string' } },
      situacao: { type: 'string' }, resolucao: { type: 'string' }, pendencias: { type: 'string' },
      resumo: { type: 'string' }
    },
    required: %w[assunto tema pedido detalhes feito situacao resolucao pendencias resumo],
    additionalProperties: false
  }.freeze
  MESSAGE_LIMIT = 1_000

  PROMPT = <<~TEXT.freeze
    Você preenche a ficha de um atendimento de suporte, lida pelo gestor e por quem vai
    continuar o atendimento. A conversa vem com uma fala por linha, com data e hora. Se
    houver atendimentos de dias diferentes sobre assuntos diferentes, a ficha é do mais
    recente. Escreva em português, com o máximo de detalhe útil, e nunca invente: use só
    o que está na conversa. Cite os textos de erro, códigos, números de nota, telas,
    módulos, valores e datas que aparecerem. Nunca copie senhas nem tokens.
    - "assunto": título curto, até 8 palavras.
    - "tema": o assunto mais próximo da lista.
    - "pedido": o motivo do contato, o que o cliente precisava.
    - "detalhes": o contexto que o cliente informou: onde acontece, mensagem de erro,
      desde quando, o que ele já tinha tentado.
    - "feito": o que foi feito até agora, um passo por item, na ordem, dizendo quem fez
      (IA, atendente ou cliente) e o resultado.
    - "situacao": como o atendimento está agora.
    - "resolucao": como o problema foi resolvido. Vazio se ainda não foi ou se não dá
      para saber.
    - "pendencias": o que falta fazer e quem precisa fazer. Vazio se nada ficou pendente.
    - "resumo": um parágrafo de 3 a 6 frases contando o atendimento do começo ao fim.
    Se o cliente só cumprimentou, agradeceu ou se despediu, devolva "pedido" e os demais
    textos vazios e "feito" sem itens.
  TEXT

  pattr_initialize [:account!, :messages!]

  # Os campos da ficha ou nil (IA desligada, sem chave ou com erro).
  def perform
    return if transcript.blank?

    response = make_api_call(messages: prompt_messages, model: configured_chat_model, schema: SCHEMA)
    parse(response[:message]) unless response[:error]
  end

  private

  def use_account_openai_hook?
    true
  end

  # O padrao (5 minutos e 3 novas tentativas) prendia um trabalhador por quase meia hora.
  # A ficha nao e' urgente: falhou, fica para a proxima.
  def llm_options
    { request_timeout: 60, max_retries: 0 }
  end

  def event_name
    'ai_attendance_summary'
  end

  def prompt_messages
    [{ role: 'system', content: PROMPT }, { role: 'user', content: transcript }]
  end

  def transcript
    @transcript ||= messages.filter_map { |message| line(message) }.join("\n")
  end

  def line(message)
    text = AiAttendanceReport::Entry.text_of(message).squish
    return if text.blank?

    time = message.created_at.in_time_zone(ReportTimezone.for(account)).strftime('%d/%m %H:%M')
    "[#{time}] #{speaker(message)}: #{text.truncate(MESSAGE_LIMIT)}"
  end

  def speaker(message)
    return 'Cliente' if message.incoming?
    return 'Nota interna' if message.private?

    message.sender_type == 'AgentBot' ? 'IA' : 'Atendente'
  end

  def parse(message)
    data = (message.is_a?(String) ? JSON.parse(message) : message).with_indifferent_access
    AiAttendanceReport::Record::TEXT_FIELDS.index_with { |field| data[field].to_s.strip }.symbolize_keys.merge(
      tema: (data[:tema] if THEMES.include?(data[:tema])),
      feito: Array(data[:feito]).filter_map { |step| step.to_s.strip.presence }
    )
  rescue JSON::ParserError, TypeError, NoMethodError
    nil
  end
end
