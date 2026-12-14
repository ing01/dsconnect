# Exportacao dos "Atendimentos da IA" com as conversas completas: cria o pedido, a tela
# acompanha e baixa quando fica pronto. Cada pessoa so' enxerga os proprios pedidos.
class Api::V1::Accounts::AiAttendanceExportsController < Api::V1::Accounts::BaseController
  before_action :check_authorization
  before_action :set_export, only: [:show, :download]

  def show
    render json: payload(@export)
  end

  def create
    export = exports.create!(
      user: Current.user,
      filters: params.permit(:from, :to, :inbox_id, :outcome, :file_format, :include_messages).to_h
    )
    DataExports::GenerateJob.set(queue: :medium).perform_later(export.id)
    render json: payload(export), status: :accepted
  end

  def download
    return render json: { error: I18n.t('errors.data_export.expired') }, status: :gone unless @export.downloadable?

    @export.file.blob.open { |file| send_data file.read, filename: @export.filename, type: @export.file.content_type }
  end

  private

  def check_authorization
    authorize :report, :view?
  end

  def exports
    Current.account.data_exports.where(kind: DataExport::AI_REPORT_KIND)
  end

  def set_export
    @export = exports.where(user: Current.user).find(params[:id])
  end

  def payload(export)
    { id: export.id, status: export.status, error_message: export.error_message }
  end
end
