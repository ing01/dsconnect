# Pessoas da equipe marcadas num comentario interno ou numa mensagem ao cliente
# do ticket: recebem um aviso, sejam ou nao responsaveis ou seguidoras. A
# marcacao e' interna - nunca vai no e-mail nem na Area do Cliente.
module TicketMentions
  extend ActiveSupport::Concern

  included do
    # O aviso aponta para o registro; apagado o registro, o aviso vai junto.
    has_many :mention_notifications, -> { where(notification_type: :ticket_mention) },
             class_name: 'Notification', as: :secondary_actor,
             inverse_of: :secondary_actor, dependent: :destroy_async

    before_validation :keep_mentionable_users, on: :create
  end

  def notify_mentions
    Tickets::MentionNotificationJob.perform_later(self) if mentioned_user_ids.present?
  end

  private

  # So' gente da conta, e nunca quem escreveu.
  def keep_mentionable_users
    return if mentioned_user_ids.blank? || ticket.blank?

    self.mentioned_user_ids = ticket.account.users.where(id: mentioned_user_ids).where.not(id: user_id).ids.sort
  end
end
