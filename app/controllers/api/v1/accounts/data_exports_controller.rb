# Exportacao de dados para Excel (Configuracoes > Dados > Exportar). O arquivo e'
# montado em segundo plano (DataExports::GenerateJob); a tela acompanha pela
# listagem e baixa quando fica pronto. So administrador.
class Api::V1::Accounts::DataExportsController < Api::V1::Accounts::BaseController
  RECENT_LIMIT = 30
  XLSX_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'.freeze

  before_action :set_data_export, only: [:download]
  before_action :check_authorization

  def index
    @data_exports = policy_scope(Current.account.data_exports).from_data_page.recent.limit(RECENT_LIMIT).with_attached_file
  end

  def create
    @data_export = Current.account.data_exports.create!(create_params.merge(user: Current.user))
    DataExports::GenerateJob.perform_later(@data_export.id)
    render :show, status: :created
  end

  def download
    return render json: { error: I18n.t('errors.data_export.expired') }, status: :gone unless @data_export.downloadable?

    send_data @data_export.file.download, filename: @data_export.filename, type: XLSX_TYPE
  end

  private

  def set_data_export
    @data_export = Current.account.data_exports.from_data_page.find(params[:id])
  end

  def check_authorization
    authorize(@data_export || DataExport)
  end

  def create_params
    {
      kind: params.require(:kind).to_s,
      filters: params.fetch(:filters, {}).permit(*DataExport::FILTERS_BY_KIND.values.flatten.uniq).to_h
    }
  end
end
