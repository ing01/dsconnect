require 'net/http'
require 'json'

# Busca de GIFs do Chat Interno no Giphy. A chave fica so' no servidor: a tela
# nunca a ve, ela pede aqui e recebe a lista pronta.
class ChatGifs::GiphyClient
  class Error < StandardError; end

  BASE = 'https://api.giphy.com/v1/gifs'.freeze
  PER_PAGE = 24
  TIMEOUT = 5
  # So' esses enderecos viram imagem na tela; o resto continua link comum.
  MEDIA_HOST = /\Ahttps:\/\/(?:media\d*|i)\.giphy\.com\//

  def self.api_key
    GlobalConfigService.load('GIPHY_API_KEY', '').to_s.strip
  end

  def self.configured?
    api_key.present?
  end

  def self.media_url?(url)
    MEDIA_HOST.match?(url.to_s)
  end

  # Retorna { items: [...], next_offset: Integer|nil }
  def search(query:, offset: 0)
    path = query.to_s.strip.present? ? 'search' : 'trending'
    params = { api_key: self.class.api_key, limit: PER_PAGE, offset: offset.to_i, rating: 'pg-13', lang: 'pt' }
    params[:q] = query.to_s.strip[0, 50] if path == 'search'
    body = get(path, params)
    items = Array(body['data']).filter_map { |gif| present(gif) }
    pagination = body['pagination'] || {}
    next_offset = pagination['offset'].to_i + pagination['count'].to_i
    { items: items, next_offset: next_offset < pagination['total_count'].to_i ? next_offset : nil }
  end

  private

  def present(gif)
    images = gif['images'] || {}
    full = images['fixed_height'] || images['original']
    preview = images['fixed_height_small'] || full
    return unless full && full['url'] && self.class.media_url?(full['url'])

    {
      id: gif['id'], title: gif['title'].to_s,
      url: full['url'].split('?').first, preview_url: preview['url'].to_s.split('?').first,
      width: full['width'].to_i, height: full['height'].to_i
    }
  end

  def get(path, params)
    uri = URI("#{BASE}/#{path}")
    uri.query = URI.encode_www_form(params)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.get(uri.request_uri)
    end
    raise Error, "giphy #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, JSON::ParserError, OpenSSL::SSL::SSLError => e
    raise Error, e.message
  end
end
