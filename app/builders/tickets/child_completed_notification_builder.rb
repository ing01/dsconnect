# Quando um ticket FILHO e concluido, deixa o ticket PAI saber:
#   - uma nota no Historico do pai ("Ticket filho #123 foi concluido"), que fica
#     como registro mesmo que ninguem veja o aviso na hora;
#   - uma notificacao para o RESPONSAVEL do pai, que abre o pai ao clicar;
#   - o selo "filho concluido" no cartao do pai, no Kanban.
#
# Alem disso, leva ao pai o que o desenvolvimento registrou ao concluir:
#   - o modulo e a versao (`module_version`), gravados tambem no pai;
#   - a Documentacao do filho, como comentario INTERNO no pai, para constar la o que foi
#     feito. Sem Documentacao preenchida, nao ha comentario.
#
# Pai ja encerrado ou cancelado nao precisa de aviso: ninguem esta esperando
# o filho.
class Tickets::ChildCompletedNotificationBuilder
  pattr_initialize [:ticket!]

  def perform
    parent = ticket.parent
    return if parent.blank? || parent.closed? || parent.cancelled?

    mark_parent(parent)
    copy_module_version(parent)
    record_note(parent)
    post_documentation(parent)
    notify_assignee(parent)
  end

  private

  # O selo do cartao do Kanban: quem acompanha o quadro ve na hora que o filho
  # terminou. Fica ate o analista dar o visto (ver TicketsController#acknowledge_child_completed).
  def mark_parent(parent)
    parent.update!(child_completed_at: Time.current, child_completed_display_id: ticket.display_id)
  end

  def copy_module_version(parent)
    return if ticket.module_version.blank?

    parent.update!(module_version: ticket.module_version)
  end

  def record_note(parent)
    note = "Ticket filho ##{ticket.display_id} (#{ticket.title}) foi concluído."
    note += " Módulo e versão: #{ticket.module_version}." if ticket.module_version.present?
    parent.ticket_activities.create!(
      account_id: parent.account_id, user: nil, activity_type: :automation_note, new_value: note
    )
  end

  # Quem concluiu o filho assina o comentario; uma conclusao por automacao nao tem
  # pessoa, e ai vale o responsavel do filho e, sem ele, o do pai.
  def post_documentation(parent)
    documentation = ticket.custom_attributes&.dig('documentacao').to_s.strip
    author = completed_by || parent.assignee
    return if documentation.blank? || author.blank?

    TicketComment.create!(ticket: parent, account_id: parent.account_id, user: author, content: documentation_comment(documentation))
  end

  def completed_by
    ticket.ticket_activities.where(activity_type: %i[closed column_changed]).where.not(user_id: nil)
          .order(:id).last&.user || ticket.assignee
  end

  def documentation_comment(documentation)
    lines = ["Ticket filho ##{ticket.display_id} (#{ticket.title}) concluído."]
    lines << "Módulo e versão: #{ticket.module_version}" if ticket.module_version.present?
    "#{lines.join("\n")}\n\nDocumentação:\n#{documentation}"
  end

  def notify_assignee(parent)
    assignee = parent.assignee
    return if assignee.blank?

    assignee.notifications.create!(
      notification_type: 'ticket_child_completed',
      account: parent.account,
      primary_actor: parent,
      secondary_actor: ticket
    )
  end
end
