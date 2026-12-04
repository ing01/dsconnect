# Banco de GIFs do Chat Interno (Giphy). Qualquer pessoa da conta pode buscar;
# a chave fica no servidor.
class Api::V1::Accounts::ChatGifsController < Api::V1::Accounts::BaseController
  def index
    return render json: { configured: false, payload: [], next_offset: nil } unless ChatGifs::GiphyClient.configured?

    result = ChatGifs::GiphyClient.new.search(query: params[:q], offset: params[:offset])
    render json: { configured: true, payload: result[:items], next_offset: result[:next_offset] }
  rescue ChatGifs::GiphyClient::Error => e
    Rails.logger.warn("[ChatGifs] #{e.message}")
    render json: { error: I18n.t('errors.chat_gif.unavailable') }, status: :bad_gateway
  end
end
