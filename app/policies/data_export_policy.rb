# Exportar dados tira informacao da conta (inclusive pessoal): so administrador.
class DataExportPolicy < ApplicationPolicy
  def index?
    @account_user.administrator?
  end

  def create?
    @account_user.administrator?
  end

  def download?
    @account_user.administrator? && record.account_id == account.id
  end

  class Scope < Scope
    def resolve
      return scope.where(account_id: account.id) if account_user.administrator?

      scope.none
    end
  end
end
