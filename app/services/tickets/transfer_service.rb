# Moves a ticket to another Mesa/Estagio while optionally reassigning status,
# priority and owner, in one transaction.
#
# The four tracked columns would otherwise each log their own TicketActivity
# (see Ticket::TRACKED_ATTRIBUTE_ACTIVITY_TYPES), scattering one operation
# across four disconnected entries. `skip_change_activities` suppresses those
# and a single `transferred` activity carries every before/after pair in `meta`,
# so the operation reads as one event and stays fully auditable.
class Tickets::TransferService
  # Kept in the order the form asks for them, which is also the order they must
  # be validated in: the Estagio and the Responsavel both depend on the Mesa.
  AUDITED_FIELDS = %w[team_id ticket_column_id ticket_category_id status priority assignee_id].freeze

  pattr_initialize [:ticket!, :user!, :attributes!]

  def perform
    ticket.transaction do
      before = snapshot
      # Reabrir vem ANTES (so' um ticket aberto aceita as outras mudancas); encerrar,
      # cancelar e resolver vem DEPOIS: fechar leva o ticket para o Finalizado da Mesa, e
      # isso tem que acontecer na Mesa/Estagio ja escolhidos aqui, e nao brigar com eles.
      apply_status_transition(reopening: true)
      apply_attributes
      apply_status_transition(reopening: false)
      log_activity(before, snapshot)
    end
    ticket
  end

  private

  def snapshot
    ticket.reload.slice(*AUDITED_FIELDS)
  end

  # Status has no generic setter: resolve!/close!/reopen!/cancel! are what write
  # `resolved_at`/`closed_at`/`cancelled_at` and their own activity, so a
  # transfer routes through them rather than assigning the column directly.
  def apply_status_transition(reopening:)
    target = attributes[:status].presence
    return if target.blank? || target.to_s == ticket.status
    return unless reopening == %w[resolved closed cancelled].exclude?(target.to_s)

    case target.to_s
    when 'resolved' then ticket.resolve!(user)
    when 'closed' then ticket.close!(user, resolution: attributes[:resolution], module_version: attributes[:module_version])
    when 'cancelled' then cancel_ticket
    else ticket.reopen!(user)
    end
  end

  def cancel_ticket
    ticket.cancel!(user, reason: attributes[:cancel_reason].to_s.strip)
  end

  def apply_attributes
    column = target_column
    ticket.skip_change_activities = true
    assign_scalars
    # Quem era responsavel por um nivel que a Mesa nova nao tem vira seguidor, em vez de
    # travar a transferencia (ver Ticket#hand_over_unsupported_assignees).
    ticket.hand_over_unsupported_assignees(column.team)
    ticket.save! if ticket.changed?
    # `move_to!` keeps `team_id` in lockstep with the Estagio and re-indexes both
    # columns; assigning `ticket_column_id` directly would leave the Mesa stale.
    ticket.move_to!(ticket_column: column, position: position_in(column)) if column != ticket.ticket_column
    assign_category
  ensure
    ticket.skip_change_activities = false
  end

  def assign_scalars
    ticket.assign_attributes(assignee_id: assignee_id) if attributes.key?(:assignee_id)
    ticket.assign_attributes(priority: attributes[:priority]) if attributes[:priority].present?
    ticket.assign_attributes(module_version: attributes[:module_version]) if attributes[:module_version].present?
  end

  # Categoria escolhida/confirmada junto com Mesa e Estagio na tela de
  # fechamento (TicketCloseDialog) - pedido da Ingrid, 2026-11-16. Gravada DEPOIS da
  # mudanca de Mesa: a Categoria e' da Mesa, e antes dela a nova seria recusada.
  def assign_category
    return unless attributes.key?(:ticket_category_id)

    ticket.assign_attributes(ticket_category_id: attributes[:ticket_category_id])
    ticket.save! if ticket.changed?
  end

  def target_column
    return ticket.ticket_column if attributes[:ticket_column_id].blank?

    ticket.account.ticket_columns.find(attributes[:ticket_column_id])
  end

  # An unassigned transfer is a real intent ("send it to the Mesa, nobody yet"),
  # so a blank value clears the owner instead of being ignored.
  def assignee_id
    attributes[:assignee_id].presence
  end

  def position_in(column)
    Tickets::ColumnPosition.new(ticket: ticket, column: column).by_display_id
  end

  def log_activity(before, after)
    changes = AUDITED_FIELDS.index_with { |field| [before[field], after[field]] }
                            .reject { |_field, (from, to)| from == to }
    return if changes.empty?

    ticket.ticket_activities.create!(
      account_id: ticket.account_id, user: user, activity_type: :transferred,
      previous_value: before['team_id']&.to_s, new_value: after['team_id']&.to_s,
      meta: { changes: changes }
    )
  end
end
