# O aviso "!" de conversas esperando a minha resposta (ver Conversations::WaitingOnMeFinder).
# So' devolve as conversas atribuidas a quem pergunta, entao nao ha o que filtrar por permissao.
class Api::V1::Accounts::Conversations::WaitingOnMeController < Api::V1::Accounts::BaseController
  def index
    render json: { payload: ::Conversations::WaitingOnMeFinder.new(account: Current.account, user: Current.user).perform }
  end
end
