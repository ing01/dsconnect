# Renova de madrugada o cache do contador de nao lidas, antes que ele expire.
#
# O cache vale 24h (READY_TTL). Quando vence, a PRIMEIRA pessoa que abre o sistema
# remonta o cache lendo todas as conversas abertas da conta - e espera isso (ate
# 30s) com a tela parada. Renovando aqui, de madrugada e com pouca gente usando,
# o cache nunca chega a vencer no horario de trabalho.
#
# So renova conta que ja usa o cache (alguma das marcas de "pronto" existe): conta
# parada continua sendo montada sob demanda. Se outro processo ja esta montando,
# deixa quieto - a montagem dele ja vale.
class Conversations::UnreadCounts::WarmCacheJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.find_each do |account|
      next unless account.feature_enabled?('conversation_unread_counts')

      warm(account)
    rescue StandardError => e
      # Uma conta com problema nao pode impedir a renovacao das demais.
      Rails.logger.error("[UnreadCounts::WarmCacheJob] conta #{account.id}: #{e.class} #{e.message}")
    end
  end

  private

  def warm(account)
    builder = ::Conversations::UnreadCounts::Builder.new(account)
    lock_manager = Redis::LockManager.new

    if store.base_ready?(account.id)
      with_build_lock(lock_manager, base_lock_key(account)) { builder.build_base! }
    end

    return unless store.assignment_ready?(account.id)

    with_build_lock(lock_manager, assignment_lock_key(account)) { builder.build_assignment! }
  end

  def with_build_lock(lock_manager, key, &)
    lock_manager.with_lock(key, ::Conversations::UnreadCounts::Counter::BUILD_LOCK_TTL, &)
  end

  def base_lock_key(account)
    format(Redis::Alfred::UNREAD_CONVERSATIONS_BASE_BUILD_LOCK, account_id: account.id)
  end

  def assignment_lock_key(account)
    format(Redis::Alfred::UNREAD_CONVERSATIONS_ASSIGNMENT_BUILD_LOCK, account_id: account.id)
  end

  def store
    ::Conversations::UnreadCounts::Store
  end
end
