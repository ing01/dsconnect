# Diario: apaga o ARQUIVO das exportacoes vencidas (o registro fica, e' a
# auditoria) e marca como falha a exportacao que ficou "processando" porque o
# processo caiu no meio.
class DataExports::CleanupJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    DataExport.expired.with_attached_file.find_each do |data_export|
      data_export.file.purge if data_export.file.attached?
    end
    DataExport.stalled.find_each do |data_export|
      data_export.mark_failed!(I18n.t('errors.data_export.failed'))
    end
  end
end
