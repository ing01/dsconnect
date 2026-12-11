module Enterprise::Whatsapp::Providers::BaseService
  attr_reader :last_error

  def process_response(response, message)
    @last_error = nil
    super
  end

  def handle_error(response, message)
    @last_error = parsed_error(response)
    super
  end

  private

  # O erro da Meta vem como objeto ({ code, error_user_msg, ... }); provedores nao
  # oficiais (ex.: UAZAPI) mandam so' um texto ({ "error": "..." }). Antes, o texto
  # quebrava aqui (NoMethodError em String#dig): o envio morria sem marcar a mensagem
  # como falha e sem guardar o motivo.
  def parsed_error(response)
    parsed_response = response.parsed_response
    error = parsed_response.is_a?(Hash) ? parsed_response['error'] || {} : {}
    return { message: error.to_s }.compact_blank.presence unless error.is_a?(Hash)

    {
      code: error['code'],
      title: error['error_user_title'].presence || error['title'],
      message: error['error_user_msg'].presence || error.dig('error_data', 'details').presence || error['message'].presence
    }.compact_blank.presence
  end
end
