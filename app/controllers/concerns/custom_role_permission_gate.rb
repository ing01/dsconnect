# Faz o servidor cumprir o que o Perfil de acesso esconde na tela.
#
# So' limita quem TEM perfil de acesso: agente comum, administrador, robo e integracao (sem
# `account_user`) continuam como antes. A recusa e' a mesma de qualquer politica do sistema.
module CustomRolePermissionGate
  extend ActiveSupport::Concern

  private

  def custom_role_lacks?(permission)
    account_user = Current.account_user
    return false if account_user.blank? || account_user.administrator?

    role = account_user.try(:custom_role)
    role.present? && role.permissions.exclude?(permission)
  end

  def require_custom_role_permission!(permission)
    raise Pundit::NotAuthorizedError if custom_role_lacks?(permission)
  end

  # "Apenas visualizar": responder e agir so' onde outra permissao de conversa cobre
  # (ver Enterprise::ConversationPolicy#act?).
  def require_actable_conversations!(conversations)
    return if Current.account_user.try(:custom_role).blank?

    conversations.each { |conversation| authorize(conversation, :act?) }
  end
end
