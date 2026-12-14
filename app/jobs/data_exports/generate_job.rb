# Monta o arquivo de uma exportacao em segundo plano (Configuracoes > Dados >
# Exportar). So' mexe em pedido ainda pendente: repetir o job nao gera de novo.
class DataExports::GenerateJob < ApplicationJob
  queue_as :low

  def perform(data_export_id)
    data_export = DataExport.find_by(id: data_export_id)
    return unless data_export&.pending?

    generator = data_export.kind == DataExport::AI_REPORT_KIND ? AiAttendanceReport::ExportGenerator : DataExports::Generator
    generator.new(data_export).perform
  end
end
