# Guarda em Current por onde a requisicao chegou, para o historico registrar.
# A limpeza fica por conta do Current.reset do RequestExceptionHandler.
module RequestOriginTracking
  extend ActiveSupport::Concern

  included do
    before_action :track_request_origin
  end

  private

  def track_request_origin
    Current.request_origin = RequestOrigin.build(request, via: request_via)
  end

  def request_via
    return 'integration_key' if is_a?(TicketApiKeyAuth)

    authenticate_by_access_token? ? 'access_token' : 'session'
  end
end
