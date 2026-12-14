# Relatorio "Atendimentos da IA": uma linha por conversa em que o Agente de atendimento
# escreveu no periodo (resposta ao cliente ou nota de repasse), com o desfecho.
#
# Somente leitura. Sai das mensagens ja gravadas, entao vale tambem para o historico.
# A tela, o Excel e o PDF leem daqui.
class AiAttendanceReport::Builder
  MAX_ROWS = 5_000
  BATCH_SIZE = 200
  # Exportar as conversas completas custa bem mais: o teto e' menor.
  MAX_TRANSCRIPTS = 500

  class TooManyRows < StandardError; end
  class TooManyTranscripts < StandardError; end

  # chave da linha => rotulo da coluna (a ordem e a da planilha).
  COLUMNS = [
    [:display_id, 'Conversa'], [:started_at, 'Início'], [:duration, 'Duração'], [:contact, 'Cliente'],
    [:company, 'Empresa'], [:inbox, 'Caixa de entrada'], [:outcome_label, 'Situação'], [:theme, 'Tema'],
    [:headline, 'Assunto'], [:subject, 'Motivo do contato'], [:details, 'Detalhes informados'],
    [:done, 'O que foi feito'], [:situation, 'Como está'], [:resolution, 'Resolução'], [:pending, 'Pendências'],
    [:overview, 'Resumo'], [:handoff_reason, 'Motivo do repasse'], [:queue, 'Fila'], [:assignee, 'Atendente'],
    [:not_understood_label, 'Não entendeu'], [:signal, 'Por que não entendeu'],
    [:customer_messages, 'Mensagens do cliente'], [:replies, 'Respostas da IA'], [:priority, 'Prioridade'],
    [:ticket, 'Chamado'], [:status, 'Status da conversa']
  ].freeze

  OUTCOMES = {
    resolved: 'Resolvida pela IA', handed_off: 'Passada ao suporte',
    taken_over: 'Assumida pela equipe', with_ai: 'Com a IA agora', no_request: 'Sem solicitação'
  }.freeze

  # Quantos resumos pedir a cada abertura do relatorio.
  SUMMARIES_PER_VIEW = 200

  STATUSES = { 'open' => 'Aberta', 'pending' => 'Pendente', 'snoozed' => 'Adiada', 'resolved' => 'Resolvida' }.freeze
  PRIORITIES = { 'low' => 'Baixa', 'medium' => 'Média', 'high' => 'Alta', 'urgent' => 'Urgente' }.freeze

  pattr_initialize [:account!, :params!]

  # As linhas do filtro escolhido (`outcome`: um desfecho ou "not_understood").
  def rows
    wanted = params[:outcome].to_s
    return all_rows if wanted.blank?
    return all_rows.select { |row| row[:not_understood] } if wanted == 'not_understood'

    all_rows.select { |row| row[:outcome].to_s == wanted }
  end

  # As conversas completas das linhas do filtro, na mesma ordem.
  def transcripts
    ids = rows.pluck(:id)
    raise TooManyTranscripts if ids.size > MAX_TRANSCRIPTS

    found = account.conversations.where(id: ids).includes(:contact).index_by(&:id)
    ids.filter_map { |id| found[id] && AiAttendanceReport::Transcript.new(conversation: found[id]).perform }
  end

  # Os totais sao sempre do periodo inteiro: nao mudam ao filtrar por desfecho.
  def summary
    counts = all_rows.pluck(:outcome).tally
    OUTCOMES.keys.index_with { |key| counts.fetch(key, 0) }.merge(
      total: all_rows.size, not_understood: all_rows.count { |row| row[:not_understood] }
    )
  end

  # Os motivos de repasse mais repetidos: [[motivo, quantidade], ...].
  def handoff_reasons(limit = 8)
    all_rows.select { |row| row[:outcome] == :handed_off }
            .map { |row| row[:handoff_reason].presence || 'Motivo não informado' }
            .tally.sort_by { |reason, count| [-count, reason] }.first(limit)
  end

  def period_label
    from = parse_date(params[:from])
    to = parse_date(params[:to])
    return 'Todo o período' if from.blank? && to.blank?

    "#{from&.strftime('%d/%m/%Y') || 'início'} a #{to&.strftime('%d/%m/%Y') || 'hoje'}"
  end

  # Os assuntos que mais aparecem: [[tema, quantidade], ...].
  def themes
    all_rows.filter_map { |row| row[:theme] }.tally.sort_by { |theme, count| [-count, theme] }
  end

  # Pede a IA o resumo das conversas que ainda nao tem. Devolve quantas faltam.
  def request_summaries
    missing = all_rows.reject { |row| row[:summarized] }
    missing.first(SUMMARIES_PER_VIEW).each { |row| enqueue_summary(row) }
    missing.size
  end

  def local_time(time)
    time&.in_time_zone(zone)&.strftime('%d/%m/%Y %H:%M')
  end

  def zone
    @zone ||= ReportTimezone.for(account)
  end

  private

  def enqueue_summary(row)
    # Abrir o relatorio de novo nao repete o pedido que ainda esta na fila.
    key = "ai_report_summary:#{row[:id]}:#{row[:last_message_id]}"
    return unless Rails.cache.write(key, true, unless_exist: true, expires_in: 10.minutes)

    conversation = account.conversations.find(row[:id])
    AiAttendanceReport::SummarizeJob.perform_later(conversation)
  end

  def all_rows
    @all_rows ||= build_rows
  end

  def build_rows
    started = started_by_conversation
    raise TooManyRows if started.size > MAX_ROWS

    started.keys.each_slice(BATCH_SIZE).flat_map { |ids| rows_for(ids, started) }
           .sort_by { |row| -row[:sort_at].to_i }
  end

  # { conversa => quando o bot escreveu pela primeira vez no periodo }
  def started_by_conversation
    bots = AgentBot.attendant.where(account_id: [account.id, nil]).select(:id)
    scope = Message.where(account_id: account.id, sender_type: 'AgentBot', sender_id: bots)
    scope = scope.where(created_at: period) if period
    scope = scope.where(inbox_id: params[:inbox_id]) if params[:inbox_id].present?
    scope.reorder(nil).group(:conversation_id).minimum(:created_at)
  end

  def rows_for(ids, started)
    conversations = account.conversations.where(id: ids).includes(:assignee, :inbox, :queue, :tickets, contact: :company)
    messages = messages_for(ids, started)
    conversations.map do |conversation|
      started_at = started[conversation.id]
      # Um pouco antes da primeira resposta: a mensagem do cliente que a provocou.
      own = messages.fetch(conversation.id, []).select { |message| message.created_at >= started_at - 1.hour }
      row_for(AiAttendanceReport::Entry.new(conversation: conversation, messages: own, started_at: started_at))
    end
  end

  def messages_for(ids, started)
    Message.where(conversation_id: ids, message_type: %i[incoming outgoing])
           .where('messages.created_at >= ?', started.values_at(*ids).min - 1.hour)
           .includes(:attachments)
           .reorder(:created_at, :id)
           .group_by(&:conversation_id)
  end

  # A ficha antiga (chegou mensagem depois) continua valendo ate' a nova ficar pronta.
  def row_for(entry)
    record = AiAttendanceReport::Record.read(entry.conversation)
    conversation_fields(entry.conversation)
      .merge(story_fields(entry, record), record_fields(record), outcome_fields(entry, record), doubt_fields(entry))
  end

  # O que o cliente pediu e como terminou: a ficha da IA e, enquanto ela nao existe, o
  # que da para tirar das mensagens.
  def story_fields(entry, record)
    request = record ? record['pedido'].presence : entry.subject
    resolution = record ? record['resolucao'].presence : entry.main_reply&.truncate(500)
    {
      started_at: local_time(entry.started_at), sort_at: entry.started_at, duration: duration_label(entry.duration_minutes),
      subject: request, resolution: resolution,
      summarized: AiAttendanceReport::Record.current?(record, entry.last_message_id), last_message_id: entry.last_message_id,
      handoff_reason: entry.handoff_reason, queue: entry.queue_name,
      customer_messages: entry.customer_messages, replies: entry.replies.size
    }
  end

  def record_fields(record)
    data = record.to_h
    steps = Array(data['feito'])
    {
      theme: data['tema'].presence, headline: data['assunto'].presence, details: data['detalhes'].presence,
      steps: steps, done: steps.map { |step| "• #{step}" }.join("\n").presence,
      situation: data['situacao'].presence, pending: data['pendencias'].presence, overview: data['resumo'].presence
    }
  end

  def duration_label(minutes)
    return if minutes.nil?
    return "#{minutes} min" if minutes < 60
    return "#{minutes / 60} h #{minutes % 60} min" if minutes < 24 * 60

    "#{minutes / (24 * 60)} d #{(minutes % (24 * 60)) / 60} h"
  end

  # "Resolvida" sem pedido nenhum (so' oi/obrigada) nao e' resolucao.
  def outcome_fields(entry, record)
    request = record ? record['pedido'].presence : entry.subject
    outcome = entry.outcome == :resolved && request.blank? ? :no_request : entry.outcome
    { outcome: outcome, outcome_label: OUTCOMES.fetch(outcome) }
  end

  def doubt_fields(entry)
    {
      not_understood: entry.not_understood?, not_understood_label: entry.not_understood? ? 'Sim' : 'Não', signal: entry.signal
    }
  end

  def conversation_fields(conversation)
    {
      id: conversation.id, display_id: conversation.display_id,
      contact: conversation.contact&.name, company: conversation.contact&.company&.name,
      inbox: conversation.inbox&.name, assignee: conversation.assignee&.name,
      priority: PRIORITIES[conversation.priority], ticket: ticket_label(conversation),
      status: STATUSES[conversation.status]
    }
  end

  def ticket_label(conversation)
    ticket = conversation.tickets.max_by(&:created_at)
    "##{ticket.display_id} #{ticket.title}" if ticket
  end

  def period
    from = parse_date(params[:from])&.beginning_of_day
    to = parse_date(params[:to])&.end_of_day
    return if from.blank? && to.blank?

    (from || Time.zone.at(0))..(to || Time.zone.now)
  end

  def parse_date(value)
    return if value.blank?

    zone.parse(value.to_s)
  rescue ArgumentError
    nil
  end
end
