# Apagar uma conversa remove, em segundo plano, o vinculo dela com os tickets - e
# sem deixar nenhum rastro neles: o ticket passava a mostrar "Manual" como origem
# e ninguem sabia que ele tinha nascido de um chat, nem qual. Este rastro e'
# gravado ANTES da exclusao, quando a conversa e a caixa de entrada ainda existem.
module ConversationTicketDeletionTrail
  extend ActiveSupport::Concern

  included do
    before_destroy :log_deletion_on_tickets, prepend: true
  end

  private

  def log_deletion_on_tickets
    ticket_conversations.includes(:ticket).find_each do |link|
      link.ticket&.log_activity!(
        :conversation_deleted,
        new_value: "##{display_id}",
        details: { 'Conversa' => "##{display_id}", 'Caixa de entrada' => inbox&.name }.compact
      )
    end
  rescue StandardError => e
    # O rastro e' um complemento: nunca pode impedir a exclusao da conversa.
    ChatwootExceptionTracker.new(e, account: account).capture_exception
  end
end
