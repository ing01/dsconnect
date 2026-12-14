# Ficha do atendimento de uma conversa, para o painel da lateral. Quem enxerga a conversa
# enxerga a ficha. Gerar demora alguns segundos: `create` pede e a tela consulta `show`.
class Api::V1::Accounts::Conversations::AttendanceRecordsController < Api::V1::Accounts::Conversations::BaseController
  def show
    render json: AiAttendanceReport::Record.payload(@conversation)
  end

  def create
    AiAttendanceReport::SummarizeJob.set(queue: :default).perform_later(@conversation, force: true)
    head :accepted
  end
end
