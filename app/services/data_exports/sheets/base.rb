# O que as planilhas da exportacao tem em comum: o recorte por periodo, as datas no
# fuso da conta e a montagem de uma aba a partir de uma consulta, em lotes.
class DataExports::Sheets::Base
  pattr_initialize [:account!, :filters!]

  # Cada planilha devolve suas abas (um array de DataExports::Sheet).
  def sheets
    raise NotImplementedError
  end

  private

  def timezone
    account.reporting_timezone.presence || 'UTC'
  end

  def zone
    ActiveSupport::TimeZone[timezone] || Time.zone
  end

  def local_time(value)
    return if value.blank?

    value.in_time_zone(zone).strftime('%d/%m/%Y %H:%M')
  end

  def date(value)
    value&.strftime('%d/%m/%Y')
  end

  def yes_no(value)
    value ? 'Sim' : 'Não'
  end

  def money(value)
    value&.to_f
  end

  # O periodo vale sobre a data de criacao, de 00:00 do primeiro dia ate 23:59 do
  # ultimo, no fuso da conta.
  def period(scope, column = :created_at)
    from = day(filters['created_from'])&.beginning_of_day
    to = day(filters['created_to'])&.end_of_day
    scope = scope.where(column => from..) if from
    scope = scope.where(column => ..to) if to
    scope
  end

  def day(value)
    zone.parse(value) if value.present?
  end

  # Uma aba a partir de uma consulta. O bloco recebe um LOTE de registros e devolve
  # as linhas dele - assim cada planilha pode carregar de uma vez o que precisa do
  # lote inteiro (contagens, vinculos) em vez de uma consulta por linha.
  def sheet(name:, headers:, scope:, includes: [], batch_size: 500, &rows_for)
    DataExports::Sheet.new(
      name: name, headers: headers, count: scope.count,
      producer: lambda do |&emit|
        # `includes()` sem argumento levanta ArgumentError: aba sem associacao (ex.: Mesas)
        # usa a consulta como veio.
        (includes.any? ? scope.includes(*includes) : scope).find_in_batches(batch_size: batch_size) do |batch|
          rows_for.call(batch).each { |row| emit.call(row) }
        end
      end
    )
  end
end
