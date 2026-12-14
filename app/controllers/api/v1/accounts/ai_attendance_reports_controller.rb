# Atendimentos da IA: o que o Agente de atendimento resolveu, repassou ou nao entendeu.
# A tela lista; `export` entrega o mesmo conteudo em Excel ou PDF (`format_type=pdf`).
# Somente leitura.
class Api::V1::Accounts::AiAttendanceReportsController < Api::V1::Accounts::BaseController
  PER_PAGE = 25

  before_action :check_authorization
  rescue_from AiAttendanceReport::Builder::TooManyRows, with: :render_too_many_rows
  rescue_from AiAttendanceReport::Builder::TooManyTranscripts, with: :render_too_many_transcripts

  def index
    rows = builder.rows
    render json: {
      payload: rows.slice((page - 1) * PER_PAGE, PER_PAGE).to_a.map { |row| row.except(:sort_at) },
      summary: builder.summary,
      meta: { count: rows.size, page: page, per_page: PER_PAGE }
    }
  end

  # A conversa inteira (`id` = numero da conversa). So' as que a IA atendeu: o acesso
  # pelo relatorio nao vale para as demais.
  def show
    conversation = Current.account.conversations.find_by!(display_id: params[:id])
    return head :not_found unless conversation.messages.exists?(sender_type: 'AgentBot', sender_id: AgentBot.attendant.select(:id))

    render json: AiAttendanceReport::Transcript.new(conversation: conversation).perform
  end

  def export
    params[:format_type].to_s == 'pdf' ? export_pdf : export_xlsx
  end

  private

  def export_pdf
    send_data(
      AiAttendanceReport::PdfBuilder.new(builder: builder, generated_by: Current.user.name, include_messages: include_messages?).render,
      filename: filename('pdf'), type: 'application/pdf'
    )
  end

  def export_xlsx
    send_data(
      AiAttendanceReport::XlsxBuilder.new(builder: builder, include_messages: include_messages?).render,
      filename: filename('xlsx'), type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
    )
  end

  # `include_messages=true`: o arquivo leva as conversas completas.
  def include_messages?
    ActiveModel::Type::Boolean.new.cast(params[:include_messages]).present?
  end

  def filename(extension)
    "atendimentos-ia-#{ReportTimezone.stamp(Current.account)}.#{extension}"
  end

  def check_authorization
    authorize :report, :view?
  end

  def builder
    @builder ||= AiAttendanceReport::Builder.new(
      account: Current.account, params: params.permit(:from, :to, :inbox_id, :outcome)
    )
  end

  def page
    [params[:page].to_i, 1].max
  end

  def render_too_many_transcripts
    render json: { error: I18n.t('errors.ai_attendance_report.too_many_transcripts', limit: AiAttendanceReport::Builder::MAX_TRANSCRIPTS) },
           status: :unprocessable_entity
  end

  def render_too_many_rows
    render json: { error: I18n.t('errors.ai_attendance_report.too_many_rows', limit: AiAttendanceReport::Builder::MAX_ROWS) },
           status: :unprocessable_entity
  end
end
