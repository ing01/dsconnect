class Api::V1::Accounts::Conversations::BaseController < Api::V1::Accounts::BaseController
  include CustomRolePermissionGate

  before_action :conversation
  before_action :ensure_conversation_actable

  private

  # Tudo que nao e' leitura mexe na conversa. Quem faz POST so' para ler sobrescreve.
  def read_only_request?
    request.get? || request.head?
  end

  def ensure_conversation_actable
    return if read_only_request?

    require_actable_conversations!([@conversation])
  end

  def conversation
    @conversation ||= Current.account.conversations.find_by!(display_id: params[:conversation_id])
    authorize @conversation, :show?
  end
end
