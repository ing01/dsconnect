# Uma conversa atendida pela IA: como terminou, por que foi repassada e se houve sinal de
# que a IA nao entendeu o cliente. `messages` sao as da conversa (entrada e saida), em
# ordem, a partir de um pouco antes da primeira mensagem do bot (`started_at`).
class AiAttendanceReport::Entry
  # Frases com que a IA admite que nao entendeu (ou nao conseguiu ler o que veio). Servem
  # principalmente para o historico: o agente nem sempre manda `meta.understood`.
  CONFUSION = /
    n[aã]o\s(entendi|compreendi)|
    n[aã]o\s(consegui|consigo)\s(entender|compreender|identificar|ouvir|ver|abrir|visualizar)|
    pode(ria)?\s(me\s)?reformular
  /ix

  GUARDRAILS = {
    'erro_interno' => 'A IA teve um erro ao processar a mensagem',
    'recusa_do_modelo' => 'A IA se recusou a responder',
    'limite_de_ferramentas' => 'A IA não conseguiu concluir a resposta',
    'prompt_injection' => 'Mensagem recusada por tentar alterar as instruções da IA'
  }.freeze

  # O começo dos textos da nota de repasse, nos idiomas em que a conta pode ter gravado.
  def self.note_prefixes(key, placeholder)
    %i[pt_BR en].filter_map do |locale|
      options = { locale: locale, default: nil }.merge(placeholder => '%')
      text = I18n.t("conversations.attendant_agent.#{key}", **options)
      text.to_s.split('%').first.presence
    end
  end

  # O texto da mensagem; no audio, a transcricao; so' com arquivo, o tipo dele.
  def self.text_of(message)
    transcripts = message.attachments.select(&:audio?).filter_map { |attachment| AttendantAgent::Audios.saved_transcript(attachment) }
    text = [message.content.to_s.strip.presence, *transcripts].compact.join(' ')
    return text if text.present? || message.attachments.empty?

    "[Anexo: #{message.attachments.first.file_type}]"
  end

  rattr_initialize [:conversation!, :messages!, :started_at!]

  def outcome
    @outcome ||=
      if handoff_note then :handed_off
      elsif human_reply? then :taken_over
      else
        outcome_without_human
      end
  end

  def not_understood?
    signal.present?
  end

  # Por que esta conversa esta marcada como "nao entendeu".
  def signal
    return @signal if defined?(@signal)

    @signal = flagged_signal || phrase_signal
  end

  def handoff_reason
    return unless handoff_note

    signals_of(handoff_note)['reason'].presence || note_line('reason', :reason) || GUARDRAILS[signals_of(handoff_note)['guardrail']]
  end

  def queue_name
    return unless handoff_note

    signals_of(handoff_note)['queue'].presence || note_line('handoff', :queue)&.delete_suffix('.') || conversation.queue&.name
  end

  def replies
    @replies ||= messages.select { |message| from_bot?(message) && !message.private? }
  end

  # A resposta mais completa da IA: a ultima costuma ser so' "por nada".
  def main_reply
    replies.filter_map { |message| message.content.to_s.squish.presence }
           .reject { |text| AiAttendanceReport::SmallTalk.only?(text) }
           .max_by(&:length)
  end

  # O que o cliente queria: a primeira mensagem dele que nao seja so' cumprimento ou
  # agradecimento (de preferencia uma que ja' descreva algo).
  def subject
    texts = messages.select(&:incoming?).filter_map { |message| self.class.text_of(message).squish.presence }
    texts.reject! { |text| AiAttendanceReport::SmallTalk.only?(text) }
    texts.find { |text| text.length > 15 } || texts.first
  end

  # Ate' onde a ficha gravada vale. A nota da propria ficha nao conta.
  def last_message_id
    messages.reject { |message| AiAttendanceReport::Record.note?(message) }.map(&:id).max
  end

  def customer_messages
    messages.count(&:incoming?)
  end

  # Do comeco ate' a ultima mensagem, em minutos.
  def duration_minutes
    last = messages.map(&:created_at).max
    minutes = last ? ((last - started_at) / 60).round : 0
    minutes if minutes.positive?
  end

  private

  # Ninguem da equipe falou: vale a situacao da conversa. Aberta sem estar com o agente e'
  # porque alguem a puxou.
  def outcome_without_human
    return :resolved if conversation.resolved?

    AttendantAgent::Holding.holding?(conversation) ? :with_ai : :taken_over
  end

  def from_bot?(message)
    message.sender_type == 'AgentBot'
  end

  def human_reply?
    messages.any? do |message|
      message.outgoing? && !message.private? && message.created_at >= started_at &&
        (message.sender_type == 'User' || message.content_attributes['external_echo'].present?) &&
        message.content_attributes['automation_rule_id'].blank?
    end
  end

  def handoff_note
    return @handoff_note if defined?(@handoff_note)

    @handoff_note = messages.reverse.find do |message|
      next false unless from_bot?(message) && message.private?

      signals_of(message)['event'] == 'handoff' || message.content.to_s.start_with?(*self.class.note_prefixes('handoff', :queue))
    end
  end

  def signals_of(message)
    message.content_attributes['attendant_agent'].to_h.stringify_keys
  end

  # Linha da nota antiga (sem os campos): o texto depois do rotulo.
  def note_line(key, placeholder)
    prefixes = self.class.note_prefixes(key, placeholder)
    line = handoff_note.content.to_s.lines.map(&:strip).find { |text| text.start_with?(*prefixes.map(&:strip)) }
    return unless line

    prefixes.reduce(line) { |text, prefix| text.delete_prefix(prefix) }.strip.presence
  end

  def flagged_signal
    signals = messages.select { |message| from_bot?(message) }.map { |message| signals_of(message) }
    guardrail_signal(signals) || failure_signal(signals) || admitted_signal(signals)
  end

  def guardrail_signal(signals)
    signals.filter_map { |data| GUARDRAILS[data['guardrail']] }.last
  end

  def failure_signal(signals)
    'O agente de atendimento não respondeu' if signals.any? { |data| data['failed'] } || old_failure?
  end

  def admitted_signal(signals)
    'A própria IA avisou que não entendeu' if signals.any? { |data| data['understood'] == false }
  end

  def old_failure?
    reason = handoff_reason.to_s
    self.class.note_prefixes('failed', :error).any? { |prefix| reason.start_with?(prefix) }
  end

  def phrase_signal
    reply = replies.find { |message| message.content.to_s.match?(CONFUSION) }
    return "Na resposta: #{reply.content.squish.truncate(160)}" if reply

    "No motivo do repasse: #{handoff_reason.truncate(160)}" if handoff_reason.to_s.match?(CONFUSION)
  end
end
