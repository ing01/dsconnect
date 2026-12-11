# Audios do cliente viram texto para o Agente de atendimento, que nao ouve audio.
#
# A transcricao normal (Messages::AudioTranscriptionJob) roda em segundo plano, na fila
# `low`, e quase sempre termina DEPOIS de o agente responder. Aqui ela e' feita na hora,
# pelo mesmo servico: se o job ja' transcreveu, reaproveita; se nao, transcreve e salva
# no anexo (a tela passa a mostrar a transcricao tambem).
#
# Audio que nao der para transcrever (sem chave de IA, arquivo grande, erro) fica de fora
# e cai no aviso de anexo nao lido (ver PayloadBuilder).
class AttendantAgent::Audios
  pattr_initialize [:message!]

  # { anexo => texto transcrito }, so' dos que deram certo.
  def perform
    message.attachments.select(&:audio?).each_with_object({}) do |attachment, transcripts|
      text = transcript_for(attachment)
      transcripts[attachment] = text if text.present?
    end
  end

  def self.saved_transcript(attachment)
    attachment.meta.is_a?(Hash) ? attachment.meta['transcribed_text'].to_s.strip.presence : nil
  end

  private

  def transcript_for(attachment)
    self.class.saved_transcript(attachment) || transcribe(attachment)
  end

  def transcribe(attachment)
    return unless attachment.file.attached?

    result = Messages::AudioTranscriptionService.new(attachment).perform
    result[:transcriptions].to_s.strip.presence if result.is_a?(Hash)
  rescue StandardError => e
    Rails.logger.warn("[AttendantAgent] audio #{attachment.id} da conversa #{message.conversation_id}: #{e.class}: #{e.message}")
    nil
  end
end
