class Api::V1::Accounts::AgentBotsController < Api::V1::Accounts::BaseController
  before_action :check_authorization
  before_action :agent_bot, except: [:index, :create]

  def index
    @agent_bots = AgentBot.accessible_to(Current.account)
  end

  def show; end

  def create
    @agent_bot = Current.account.agent_bots.create!(permitted_params.except(:avatar_url))
    process_avatar_from_url
  end

  def update
    attributes = permitted_params.except(:avatar_url)
    # O token nunca volta para a tela: em branco na edicao = manter o atual.
    attributes = attributes.except(:auth_token) if attributes[:auth_token].blank?
    @agent_bot.update!(attributes)
    process_avatar_from_url
  end

  def avatar
    @agent_bot.avatar.purge if @agent_bot.avatar.attached?
    @agent_bot
  end

  def destroy
    @agent_bot.destroy!
    head :ok
  end

  def reset_access_token
    @agent_bot.access_token.regenerate_token
    @agent_bot.reload
  end

  def reset_secret
    @agent_bot.reset_secret!
  end

  # Testar o Agente de atendimento pela tela: so' conversa com o agente, nada e' gravado.
  # Roda em segundo plano (o agente pode passar dos 15 s do rack-timeout); a tela busca
  # o resultado em #playground_result com o request_id devolvido aqui.
  def playground
    return render_not_attendant unless @agent_bot.attendant?
    return render_invalid_playground_image if params[:image].present? && !playground_image_valid?

    request_id = SecureRandom.uuid
    key = playground_result_key(request_id)
    AttendantAgent::PlaygroundJob.write_result(key, { status: 'pending' })
    AttendantAgent::PlaygroundJob.perform_later(key, @agent_bot.id, Current.user.id, playground_attributes)
    render json: { request_id: request_id }, status: :accepted
  end

  def playground_result
    result = AttendantAgent::PlaygroundJob.read_result(playground_result_key(params.require(:request_id)))
    return head :not_found if result.nil?

    render json: result
  end

  def playground_reset
    return render_not_attendant unless @agent_bot.attendant?

    playground_service.reset
    head :ok
  rescue AttendantAgent::Client::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def agent_bot
    @agent_bot = AgentBot.accessible_to(Current.account).find(params[:id]) if params[:action] == 'show'
    @agent_bot ||= Current.account.agent_bots.find(params[:id])
  end

  def permitted_params
    params.permit(:name, :description, :outgoing_url, :avatar, :avatar_url, :bot_type, :conversation_flow_id, :auth_token,
                  bot_config: {})
  end

  def playground_service
    AttendantAgent::Playground.new(bot: @agent_bot, user: Current.user, session_id: params.require(:session_id))
  end

  def playground_attributes
    company = Current.account.companies.find_by(id: params[:company_id]) if params[:company_id].present?
    {
      'session_id' => params.require(:session_id).to_s, 'company_id' => company&.id,
      'text' => params[:text].to_s, 'history' => playground_history, 'image_blob_id' => upload_playground_image&.signed_id
    }
  end

  # Imagem do teste: guardada so' para o agente baixar (o job apaga depois). Mesmas
  # regras do atendimento de verdade (ver AttendantAgent::Images).
  def playground_image_valid?
    image = params[:image]
    image.respond_to?(:content_type) && AttendantAgent::Images::CONTENT_TYPES.include?(image.content_type) &&
      image.size <= AttendantAgent::Images::MAX_BYTES
  end

  def upload_playground_image
    image = params[:image]
    return if image.blank?

    ActiveStorage::Blob.create_and_upload!(io: image, filename: image.original_filename, content_type: image.content_type)
  end

  def render_invalid_playground_image
    render json: { error: I18n.t('conversations.attendant_agent.playground_invalid_image') }, status: :unprocessable_entity
  end

  def playground_result_key(request_id)
    AttendantAgent::PlaygroundJob.result_key(@agent_bot.id, Current.user.id, request_id.to_s.first(64))
  end

  def playground_history
    Array(params[:history]).select { |item| item.respond_to?(:permit) }.map { |item| item.permit(:role, :text).to_h }
  end

  def render_not_attendant
    render json: { error: I18n.t('conversations.attendant_agent.playground_not_attendant') }, status: :unprocessable_entity
  end

  def process_avatar_from_url
    ::Avatar::AvatarFromUrlJob.perform_later(@agent_bot, params[:avatar_url]) if params[:avatar_url].present?
  end
end
