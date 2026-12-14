# A ficha do atendimento, gravada na conversa (`conversations.attendance_record`): o
# motivo do contato, o que foi feito, como esta e como terminou. Quem escreve e' a IA
# (SummaryService); o repasse (fila e motivo) sai da nota que o agente deixou.
module AiAttendanceReport::Record
  # Campos de texto, na ordem em que aparecem. `feito` e' uma lista, `tema` um assunto.
  TEXT_FIELDS = %w[assunto pedido detalhes situacao resolucao pendencias resumo].freeze
  MESSAGES = 150

  module_function

  # As mensagens de que a ficha e' feita. A nota da propria ficha nao conta: senao ela
  # ficaria desatualizada assim que fosse escrita.
  def messages(conversation)
    conversation.messages.where(message_type: %i[incoming outgoing])
                .includes(:attachments)
                .reorder(id: :desc).limit(MESSAGES).to_a.reverse
                .reject { |message| note?(message) }
  end

  def note?(message)
    message.private? && message.content_attributes.to_h.dig('attendant_agent', 'event') == 'record'
  end

  def read(conversation)
    conversation.attendance_record.presence
  end

  # A ficha vale ate' chegar mensagem nova.
  def current?(record, message_id)
    record.present? && record['message_id'].to_i >= message_id.to_i
  end

  # Sem callbacks: gravar a ficha nao e' uma atualizacao da conversa (nao deve reabrir,
  # notificar nem mexer na data de atividade).
  def write(conversation, message_id, data)
    record = data.stringify_keys.merge('message_id' => message_id, 'generated_at' => Time.current.iso8601)
    conversation.update_columns(attendance_record: record) # rubocop:disable Rails/SkipsModelValidations
    record
  end

  # Fila e motivo do ultimo repasse ({} se a IA nao passou adiante).
  def handoff(conversation, messages)
    entry = AiAttendanceReport::Entry.new(conversation: conversation, messages: messages, started_at: messages.first&.created_at)
    { queue: entry.queue_name, reason: entry.handoff_reason }.compact
  end

  # O que a tela mostra: a ficha, o repasse e se chegou mensagem depois dela.
  def payload(conversation)
    messages = messages(conversation)
    record = read(conversation)
    {
      record: record&.except('message_id'),
      handoff: handoff(conversation, messages).presence,
      outdated: record.present? && !current?(record, messages.last&.id)
    }
  end

  # O texto da nota interna deixada no repasse, para quem assumir a conversa.
  def note_text(record, handoff)
    lines = [I18n.t('conversations.attendant_agent.record.title')]
    lines += %w[pedido detalhes].filter_map { |field| note_line(field, record[field]) }
    steps = Array(record['feito'])
    lines << "#{I18n.t('conversations.attendant_agent.record.feito')}:\n#{steps.map { |step| "- #{step}" }.join("\n")}" if steps.any?
    lines += %w[situacao resolucao pendencias].filter_map { |field| note_line(field, record[field]) }
    lines << note_line('repasse', [handoff[:queue], handoff[:reason]].compact.join(' - '))
    lines.compact.join("\n")
  end

  def note_line(field, value)
    "#{I18n.t("conversations.attendant_agent.record.#{field}")}: #{value}" if value.present?
  end
end
