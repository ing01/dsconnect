class Api::V1::Accounts::Conversations::MessagesController < Api::V1::Accounts::Conversations::BaseController
  include WhatsappMessageActions

  before_action :ensure_api_inbox, only: :update
  before_action :ensure_conversation_not_resolved, only: :create
  before_action :ensure_reply_assignment, only: :create
  before_action :ensure_agent_online, only: :create

  def index
    @messages = message_finder.perform
  end

  def create
    user = Current.user || @resource
    mb = Messages::MessageBuilder.new(user, @conversation, params)
    @message = mb.perform
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  def update
    Messages::StatusUpdateService.new(message, permitted_params[:status], permitted_params[:external_error]).perform
    @message = message
  end

  def destroy
    return delete_on_whatsapp if sent_through_uazapi?

    ActiveRecord::Base.transaction do
      message.update!(content: I18n.t('conversations.messages.deleted'), content_type: :text, content_attributes: { deleted: true })
      message.attachments.destroy_all
    end
  end

  def retry
    return if message.blank?

    ::SendReplyJob.perform_later(message.id) if claim_message_retry
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  def translate
    return head :ok if already_translated_content_available?

    translated_content = Integrations::GoogleTranslate::ProcessorService.new(
      message: message,
      target_language: permitted_params[:target_language]
    ).perform

    if translated_content.present?
      translations = {}
      translations[permitted_params[:target_language]] = translated_content
      translations = message.translations.merge!(translations) if message.translations.present?
      message.update!(translations: translations)
    end

    render json: { content: translated_content }
  rescue Google::Cloud::Error => e
    # `details` carries the clean human message; `message` includes gRPC debug noise
    render_could_not_create_error(e.details.presence || e.message)
  end

  private

  # Traduzir e' ajuda de leitura: quem so' visualiza tambem pode.
  def read_only_request?
    super || action_name == 'translate'
  end

  def message
    @message ||= @conversation.messages.find(permitted_params[:id])
  end

  def message_finder
    @message_finder ||= MessageFinder.new(@conversation, params)
  end

  def claim_message_retry
    message.with_lock do
      next false unless message.failed?

      Messages::StatusUpdateService.new(message, 'sent').perform
      previous_source_id = message.source_id
      retry_attributes = { content_attributes: {} }
      retry_attributes[:source_id] = nil unless @conversation.inbox.api? || @conversation.inbox.web_widget?
      message.update!(retry_attributes)
      if retry_attributes.key?(:source_id) && previous_source_id.present?
        Rails.logger.info "Cleared older source ID #{previous_source_id} for message #{message.id}"
      end
      true
    end
  end

  def permitted_params
    params.permit(:id, :target_language, :status, :external_error)
  end

  def already_translated_content_available?
    message.translations.present? && message.translations[permitted_params[:target_language]].present?
  end

  # Conversa resolvida nao aceita NENHUMA mensagem ate' reabrir - nem publica
  # nem nota privada (pedido explicito: nao enviar nada em nenhuma hipotese).
  # Mesma restricao de `Current.user.blank?` da checagem de atribuicao:
  # automacao/API/bot nao passam por aqui como "Current.user", entao ficam de
  # fora de proposito.
  def ensure_conversation_not_resolved
    return if Current.user.blank?
    return unless @conversation.resolved?

    render json: { error: I18n.t('errors.conversation.must_reopen_to_reply') }, status: :forbidden
  end

  # So' quem a conversa esta atribuida (ou administrador) pode mandar
  # mensagem PUBLICA pro cliente - nota privada e' interna entre atendentes,
  # continua liberada pra qualquer um. So' vale para um agente de verdade
  # mandando pela tela (Current.user) - automacao/API/bot nao passam por
  # aqui como "Current.user", entao ficam de fora de proposito.
  def ensure_reply_assignment
    return if Current.user.blank?
    return if reply_private?
    return if Current.account_user&.administrator?

    if @conversation.assignee_id.blank?
      # Responder NAO pode ser um atalho pra pegar uma conversa da fila fora
      # de ordem - so' o "Pegar proximo da fila" (Queues#claim_next) atribui.
      return render_reply_requires_claim if @conversation.queue_id.present?

      @conversation.update!(assignee_id: Current.user.id)
    elsif @conversation.assignee_id != Current.user.id
      render json: { error: I18n.t('errors.conversation.must_be_assigned_to_reply') }, status: :forbidden
    end
  end

  def render_reply_requires_claim
    render json: { error: I18n.t('errors.queues.reply_requires_claim') }, status: :forbidden
  end

  # So' quem esta' ONLINE pode mandar mensagem PUBLICA pro cliente - nota
  # privada continua liberada (e' interna, o cliente nunca ve). Administrador
  # fica de fora da trava de proposito (pedido da Ingrid, 2026-11-14), mesma
  # excecao que `ensure_reply_assignment` ja da'. So' vale pra um agente de
  # verdade mandando pela tela (Current.user) - automacao/API/bot ficam de
  # fora, mesmo criterio das checagens acima.
  def ensure_agent_online
    return if Current.user.blank?
    return if reply_private?
    return if Current.account_user&.administrator?
    return if Current.account_user&.availability_status == 'online'

    render json: { error: I18n.t('errors.conversation.must_be_online_to_reply') }, status: :forbidden
  end

  def reply_private?
    ActiveModel::Type::Boolean.new.cast(params[:private])
  end

  # API inbox check
  def ensure_api_inbox
    # Only API inboxes can update messages
    render json: { error: 'Message status update is only allowed for API inboxes' }, status: :forbidden unless @conversation.inbox.api?
  end
end
