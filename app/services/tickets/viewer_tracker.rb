# Quem esta' com o ticket aberto NESTE momento. Fica so' no Redis, nada vai para o banco: o navegador
# avisa a cada 30 segundos, e quem parar de avisar (fechou o navegador, caiu a rede) sai sozinho.
class Tickets::ViewerTracker
  # Um pouco mais que dois avisos, para um atraso isolado nao fazer a pessoa sumir e voltar.
  TTL = 70.seconds

  def initialize(account, ticket)
    @account = account
    @ticket = ticket
  end

  # Devolvem a lista atual; quem estiver com o ticket aberto so' e' avisado quando ela muda.
  def join(user)
    change { Redis::Alfred.zadd(key, Time.now.to_i, user.id) }
  end

  def leave(user)
    # Carimbo zerado conta como vencido: a limpeza abaixo ja tira.
    change { Redis::Alfred.zadd(key, 0, user.id) }
  end

  private

  def change
    before = viewer_ids
    yield
    Redis::Alfred.expire(key, TTL.to_i)
    after = viewer_ids
    viewers = present(after)
    broadcast(viewers) if before != after
    viewers
  end

  def viewer_ids
    Redis::Alfred.zremrangebyscore(key, '-inf', TTL.ago.to_i)
    Redis::Alfred.zrangebyscore(key, '-inf', '+inf').map(&:to_i).sort
  end

  def present(ids)
    @account.users.where(id: ids).order(:name).map do |user|
      { id: user.id, name: user.available_name, thumbnail: user.avatar_url }
    end
  end

  def broadcast(viewers)
    ActionCable.server.broadcast(
      "account_#{@account.id}",
      { event: 'ticket.viewers_changed', data: { account_id: @account.id, ticket_id: @ticket.id, viewers: viewers } }
    )
  end

  def key
    format(Redis::RedisKeys::TICKET_VIEWERS_KEY, account_id: @account.id, ticket_id: @ticket.id)
  end
end
