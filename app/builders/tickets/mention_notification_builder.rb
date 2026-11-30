# Um aviso para cada pessoa marcada num comentario interno ou numa mensagem ao
# cliente (ver TicketMentions). `record` e' o TicketComment ou a
# TicketCustomerCommunication.
class Tickets::MentionNotificationBuilder
  pattr_initialize [:record!]

  def perform
    recipients.each { |user| notify(user) }
  end

  private

  def ticket
    record.ticket
  end

  # Confere a conta de novo: entre marcar e avisar a pessoa pode ter saido dela.
  def recipients
    ticket.account.users.where(id: record.mentioned_user_ids)
  end

  def notify(user)
    user.notifications.create!(
      notification_type: 'ticket_mention',
      account: ticket.account,
      primary_actor: ticket,
      secondary_actor: record,
      # Diz a tela em qual lado da aba Comunicacao o texto esta.
      meta: { channel: record.is_a?(TicketComment) ? 'internal' : 'customer' }
    )
  end
end
