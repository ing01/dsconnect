# Em segundo plano: quem escreveu nao espera os avisos serem gravados.
class Tickets::MentionNotificationJob < ApplicationJob
  queue_as :low

  # Comentario apagado antes de o job rodar: nao ha o que avisar.
  discard_on ActiveJob::DeserializationError

  def perform(record)
    Tickets::MentionNotificationBuilder.new(record: record).perform
  end
end
