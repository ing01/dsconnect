# O arquivo dos "Atendimentos da IA", com ou sem as conversas completas. E' montado em
# segundo plano (DataExports::GenerateJob): com muitas conversas passa do tempo limite de
# uma requisicao. Qualquer falha vira "falhou" no pedido, com a mensagem que a tela mostra.
class AiAttendanceReport::ExportGenerator
  TYPES = { 'pdf' => 'application/pdf', 'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' }.freeze

  pattr_initialize :data_export

  def perform
    I18n.with_locale(data_export.account.locale.presence || I18n.default_locale) { generate }
  end

  private

  def generate
    data_export.update!(status: :processing, started_at: Time.current, error_message: nil)
    attach(render)
    data_export.mark_completed!(row_count: builder.rows.size)
  rescue AiAttendanceReport::Builder::TooManyRows
    fail_with('too_many_rows', AiAttendanceReport::Builder::MAX_ROWS)
  rescue AiAttendanceReport::Builder::TooManyTranscripts
    fail_with('too_many_transcripts', AiAttendanceReport::Builder::MAX_TRANSCRIPTS)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: data_export.account).capture_exception
    data_export.mark_failed!(I18n.t('errors.data_export.failed'))
  end

  def fail_with(key, limit)
    data_export.mark_failed!(I18n.t("errors.ai_attendance_report.#{key}", limit: limit))
  end

  def builder
    @builder ||= AiAttendanceReport::Builder.new(account: data_export.account, params: data_export.filters.with_indifferent_access)
  end

  def render
    return AiAttendanceReport::XlsxBuilder.new(builder: builder, include_messages: include_messages?).render if file_format == 'xlsx'

    AiAttendanceReport::PdfBuilder.new(
      builder: builder, generated_by: data_export.requested_by_name, include_messages: include_messages?
    ).render
  end

  def include_messages?
    ActiveModel::Type::Boolean.new.cast(data_export.filters['include_messages']) == true
  end

  def file_format
    data_export.filters['file_format']
  end

  def attach(content)
    data_export.file.attach(io: StringIO.new(content), filename: data_export.filename, content_type: TYPES.fetch(data_export.extension))
  end
end
