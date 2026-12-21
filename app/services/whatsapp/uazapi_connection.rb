# O numero da caixa UAZAPI caiu ou voltou. Caido, a caixa fica marcada como
# "precisa reconectar": faixa de aviso para todos, alerta no menu e e-mail aos
# administradores (uma vez por queda). A reconexao e' feita pelo QR code na UAZAPI.
class Whatsapp::UazapiConnection
  # `connecting` e' passageiro e nao muda nada.
  DOWN = %w[disconnected hibernated].freeze

  def initialize(channel)
    @channel = channel
  end

  attr_reader :channel

  def apply(status)
    if DOWN.include?(status.to_s)
      channel.prompt_reauthorization! unless channel.reauthorization_required?
    elsif status.to_s == 'connected'
      channel.reauthorized!
    end
  end

  def confirm
    return unless channel.reauthorization_required?

    channel.reauthorized! if channel.provider_service.connected?
  end
end
