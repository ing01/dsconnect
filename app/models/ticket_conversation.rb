class TicketConversation < ApplicationRecord
  belongs_to :account
  belongs_to :ticket
  belongs_to :conversation

  validates :ticket_id, uniqueness: { scope: :conversation_id }
  validate :conversation_belongs_to_same_account

  before_validation :ensure_account_id

  after_create_commit :dispatch_conversation_updated_event
  after_destroy_commit :dispatch_conversation_updated_event
  after_create_commit { log_activity(:conversation_linked) }
  # Chamado aberto a partir de uma conversa que ja tem atendente.
  after_create_commit :fill_ticket_assignee
  after_destroy_commit { log_activity(:conversation_unlinked) unless destroyed_by_association }

  private

  # A conversa (ou o ticket) pode já ter sido apagada quando o vínculo é removido
  # em segundo plano (destroy_async ao excluir uma caixa de entrada).
  def log_activity(type)
    return if ticket.nil? || conversation.nil?

    ticket.log_activity!(
      type, new_value: "##{conversation.display_id}",
      details: { 'Conversa' => "##{conversation.display_id}", 'Caixa de entrada' => conversation.inbox&.name }.compact
    )
  end

  def fill_ticket_assignee
    ticket.fill_assignee_from_conversation!(conversation.assignee)
  rescue StandardError => e
    # O vinculo ja foi gravado: o responsavel e' um complemento, nunca derruba a acao.
    ChatwootExceptionTracker.new(e, account: account).capture_exception
  end

  def ensure_account_id
    self.account_id ||= ticket&.account_id
  end

  def conversation_belongs_to_same_account
    return if ticket.blank? || conversation.blank?

    errors.add(:conversation, :invalid) if conversation.account_id != ticket.account_id
  end

  def dispatch_conversation_updated_event
    conversation&.dispatch_conversation_updated_event
  end
end
