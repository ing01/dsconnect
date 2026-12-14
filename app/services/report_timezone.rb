# O fuso em que relatorios e exportacoes mostram data e hora: o da conta e, sem ele, o de
# Brasilia (UTC mostraria 3 horas a mais).
module ReportTimezone
  DEFAULT = 'America/Sao_Paulo'.freeze

  module_function

  def name_for(account)
    account.reporting_timezone.presence || DEFAULT
  end

  def for(account)
    ActiveSupport::TimeZone[name_for(account)] || ActiveSupport::TimeZone[DEFAULT]
  end

  # O "20261214-1039" dos nomes de arquivo.
  def stamp(account, time = Time.current)
    time.in_time_zone(self.for(account)).strftime('%Y%m%d-%H%M')
  end
end
