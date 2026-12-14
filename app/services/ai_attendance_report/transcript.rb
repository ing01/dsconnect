# A conversa inteira, para ler dentro do relatorio "Atendimentos da IA": mensagens do
# cliente, da IA e da equipe, notas internas e atividades, na ordem. Acima do limite
# ficam as mais recentes.
class AiAttendanceReport::Transcript
  LIMIT = 500

  ROLES = { 'customer' => 'Cliente', 'ai' => 'IA', 'agent' => 'Equipe', 'auto' => 'Automática', 'activity' => 'Sistema' }.freeze

  # Quem falou, para os arquivos: "IA - Duda", "Cliente - Maria (nota interna)".
  def self.author(message)
    name = [ROLES.fetch(message[:role]), message[:sender].presence].compact.join(' - ')
    message[:private] ? "#{name} (nota interna)" : name
  end

  # O texto da mensagem seguido dos anexos: nome ou tipo e, no audio, a transcricao.
  def self.body(message)
    files = message[:attachments].map do |attachment|
      label = "[Anexo: #{attachment[:name].presence || attachment[:type]}]"
      [label, attachment[:transcript].presence].compact.join(' ')
    end
    [message[:content].presence, *files].compact.join("\n")
  end

  pattr_initialize [:conversation!]

  def perform
    messages = conversation.messages.where(message_type: %i[incoming outgoing activity template])
                           .includes(:sender, attachments: { file_attachment: :blob })
                           .reorder(created_at: :desc, id: :desc).limit(LIMIT).to_a.reverse
    {
      display_id: conversation.display_id,
      contact: conversation.contact&.name,
      messages: messages.map { |message| entry(message) }
    }
  end

  private

  def entry(message)
    {
      id: message.id, role: role_of(message), private: message.private?,
      sender: message.sender.try(:name), content: message.content.to_s,
      created_at: local_time(message.created_at),
      attachments: message.attachments.map { |attachment| attachment_data(attachment) }
    }
  end

  def role_of(message)
    return 'activity' if message.activity?
    return 'customer' if message.incoming?
    return 'ai' if message.sender_type == 'AgentBot'
    # Saudacao, fora do expediente, coleta de e-mail...
    return 'auto' if message.template?

    'agent'
  end

  def attachment_data(attachment)
    {
      type: attachment.file_type,
      url: attachment.file.attached? ? attachment.file_url : attachment.external_url,
      name: (attachment.file.filename.to_s if attachment.file.attached?),
      transcript: (AttendantAgent::Audios.saved_transcript(attachment) if attachment.audio?)
    }
  end

  def local_time(time)
    zone = ActiveSupport::TimeZone[conversation.account.reporting_timezone.presence || 'UTC'] || Time.zone
    time.in_time_zone(zone).strftime('%d/%m/%Y %H:%M')
  end
end
