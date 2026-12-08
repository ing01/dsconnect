# Diz ao app do cliente (Android/iOS) se existe versao nova e se a instalada ainda
# serve. Tudo vem da configuracao da instalacao (Super Admin), sem precisar de
# deploy a cada versao publicada nas lojas:
#
#   MOBILE_APP_LATEST_VERSION   a versao mais nova publicada (ex.: 1.0.140)
#   MOBILE_APP_MIN_VERSION      a mais antiga que ainda funciona; abaixo dela o app
#                               e obrigado a atualizar
#   MOBILE_APP_ANDROID_STORE_URL / MOBILE_APP_IOS_STORE_URL   para onde mandar
#
# Sem versao configurada nao ha aviso nenhum.
class Client::AppVersionCheck
  DEFAULT_ANDROID_URL = 'https://play.google.com/store/apps/details?id=com.duesoft.dsconnect_mobile'.freeze

  def initialize(platform:, version:)
    @platform = platform.to_s.downcase
    @installed = parse(version)
  end

  def perform
    {
      update_available: update_available?,
      update_required: update_required?,
      latest_version: latest.to_s.presence,
      min_version: minimum.to_s.presence,
      store_url: store_url
    }
  end

  private

  def update_available?
    newer_than_installed?(latest)
  end

  def update_required?
    newer_than_installed?(minimum)
  end

  # Versao ilegivel (ou app que nao informou a sua) nunca gera aviso: melhor deixar
  # passar do que travar quem nao tem como atualizar.
  def newer_than_installed?(target)
    return false if @installed.nil? || target.nil?

    target > @installed
  end

  def latest
    @latest ||= parse(GlobalConfigService.load('MOBILE_APP_LATEST_VERSION', ''))
  end

  def minimum
    @minimum ||= parse(GlobalConfigService.load('MOBILE_APP_MIN_VERSION', ''))
  end

  def store_url
    if @platform == 'ios'
      GlobalConfigService.load('MOBILE_APP_IOS_STORE_URL', '').presence
    else
      GlobalConfigService.load('MOBILE_APP_ANDROID_STORE_URL', DEFAULT_ANDROID_URL).presence || DEFAULT_ANDROID_URL
    end
  end

  def parse(value)
    text = value.to_s.strip.split('+').first
    return nil if text.blank?

    Gem::Version.new(text)
  rescue ArgumentError
    nil
  end
end
