# Chamada HTTP ao Agente de atendimento. O endereco base e' o `outgoing_url` do bot;
# a credencial e' o token fixo (`Authorization: Bearer`), entregue pela equipe do agente.
class AttendantAgent::Client
  class Error < StandardError; end

  MESSAGES_PATH = '/v1/dsconnect/messages'.freeze

  def initialize(bot)
    @bot = bot
  end

  def send_message(payload)
    post(MESSAGES_PATH, payload)
  end

  def reset_chat(chat_id)
    post("#{chat_path(chat_id)}/reset", {})
  end

  # O agente baixa a imagem pelo link e a guarda no contexto do chat. Nao responde ao
  # cliente: quem responde e' a proxima chamada de /messages do mesmo chat.
  def send_image(chat_id, url)
    post("#{chat_path(chat_id)}/images", { url: url })
  end

  private

  def chat_path(chat_id)
    "/v1/dsconnect/chats/#{ERB::Util.url_encode(chat_id.to_s)}"
  end

  def post(path, body)
    uri = URI.parse("#{base_url}#{path}")
    raise Error, 'endereco do agente invalido' unless uri.is_a?(URI::HTTP) && uri.host.present?

    parse(http_for(uri).request(build_request(uri, body)))
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError, URI::InvalidURIError => e
    raise Error, "sem resposta do agente (#{e.class})"
  end

  # O endereco do bot e' a base (ex.: http://dsconnect-atendimento:3340). Se vier com o
  # caminho do webhook colado, ele e' tirado, para nao duplicar.
  def base_url
    @bot.outgoing_url.to_s.strip.chomp('/').delete_suffix(MESSAGES_PATH).chomp('/')
  end

  def http_for(uri)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = uri.scheme == 'https'
    http.open_timeout = [@bot.attendant_timeout, 10].min
    http.read_timeout = @bot.attendant_timeout
    http
  end

  def build_request(uri, body)
    request = Net::HTTP::Post.new(uri.request_uri)
    request['Content-Type'] = 'application/json'
    request['Accept'] = 'application/json'
    request['Authorization'] = "Bearer #{@bot.auth_token}" if @bot.auth_token.present?
    request.body = body.to_json
    request
  end

  def parse(response)
    unless response.code.to_i.between?(200, 299)
      # O corpo diz o motivo (ex.: 400 "payload invalido" com os campos), e vai para a nota.
      raise Error, "o agente respondeu HTTP #{response.code} #{response.body.to_s.squish.truncate(300)}".strip
    end
    return {} if response.body.blank?

    parsed = JSON.parse(response.body)
    parsed.is_a?(Hash) ? parsed : {}
  rescue JSON::ParserError
    raise Error, 'resposta do agente ilegivel'
  end
end
