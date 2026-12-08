# Pergunta do app do cliente ao abrir: "existe versao nova?". Fica fora da base
# autenticada de proposito - o app precisa saber ANTES do login (e uma versao
# antiga demais pode nem conseguir entrar). Nao devolve nada sobre contas ou
# contatos: so numeros de versao e o endereco da loja.
class Api::V1::Client::AppVersionsController < ApplicationController
  include RequestExceptionHandler

  respond_to :json
  around_action :handle_with_exception

  def show
    render json: ::Client::AppVersionCheck.new(platform: params[:platform], version: params[:version]).perform
  end
end
