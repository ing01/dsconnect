# Tickets: a planilha completa que ja existe na Busca detalhada (todas as colunas
# do ticket) e, numa segunda aba, os apontamentos de horas - uma linha por
# apontamento, que e' o que se filtra e soma depois.
class DataExports::Sheets::Tickets < DataExports::Sheets::Base
  TIME_HEADERS = ['Ticket', 'Título', 'Empresa', 'Data', 'Atendente', 'Nível', 'Categoria', 'Horas', 'Observação',
                  'Registrado em'].freeze

  def sheets
    [tickets_sheet, time_entries_sheet]
  end

  private

  def tickets
    @tickets ||= begin
      scope = period(account.tickets)
      scope = scope.where(status: filters['status']) if filters['status'].present?
      scope = scope.where(team_id: filters['team_id']) if filters['team_id'].present?
      scope
    end
  end

  def tickets_sheet
    full_sheet = Tickets::Export::FullSheet.new(account: account)

    # Lotes pequenos: cada ticket traz muitos registros ligados (comentarios, anexos...).
    sheet(name: 'Tickets', headers: Tickets::Export::FullSheet.headers, scope: tickets,
          includes: Tickets::Export::FullSheet::INCLUDES, batch_size: 200) do |batch|
      batch.map { |ticket| full_sheet.row(ticket) }
    end
  end

  def time_entries_sheet
    entries = TicketTimeEntry.where(ticket_id: tickets.select(:id))

    sheet(name: 'Apontamentos', headers: TIME_HEADERS, scope: entries, includes: [:user, { ticket: :company }]) do |batch|
      batch.map { |entry| time_entry_row(entry) }
    end
  end

  def time_entry_row(entry)
    ticket = entry.ticket
    [ticket.display_id, ticket.title, ticket.company&.name, date(entry.worked_on), entry.user&.name, entry.level,
     entry.category, entry.hours.to_f, entry.note, local_time(entry.created_at)]
  end
end
