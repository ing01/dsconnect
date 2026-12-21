# Busca a foto de perfil dos contatos que ja existiam nas caixas UAZAPI, um de cada vez e
# com intervalo, para nao sobrecarregar a UAZAPI. Pode rodar de novo: quem foi consultado
# na ultima semana e' pulado. Ver lib/tasks/whatsapp_avatars.rake.
class Whatsapp::UazapiAvatarBackfill
  pattr_initialize [:interval!, :limit, :output!]

  def perform
    Channel::Whatsapp.where(provider: 'uazapi').find_each { |channel| backfill(channel) }
  end

  private

  def backfill(channel)
    name = channel.inbox&.name
    return if name.blank?
    # Desconectado, toda consulta falharia e os contatos ficariam marcados por uma semana.
    return output.puts("#{name}: numero desconectado, pulando.") unless channel.provider_service.connected?

    pending = pending_contacts(channel)
    output.puts("#{name}: #{pending.size} contato(s) para consultar.")
    saved = pending.each_with_index.count { |contact, index| fetch(contact, channel, index, pending.size) }
    output.puts("#{name}: #{saved} foto(s) salva(s).")
  end

  # Quem conversou ha menos tempo vem primeiro.
  def pending_contacts(channel)
    scope = channel.account.contacts.where(id: channel.inbox.contact_inboxes.select(:contact_id))
                   .order(Arel.sql('last_activity_at DESC NULLS LAST'))
    contacts = scope.to_a.select { |contact| job.due?(contact) }
    limit ? contacts.first(limit) : contacts
  end

  # Devolve true quando uma foto nova ficou salva.
  def fetch(contact, channel, index, total)
    sleep(interval) if index.positive?
    previous = contact.avatar.blob&.id
    job.mark(contact, 'whatsapp_avatar_checked_at' => Time.current.iso8601)
    job.perform_now(contact, channel)
    progress(index + 1, total)
    contact.reload.avatar.attached? && contact.avatar.blob.id != previous
  rescue StandardError => e
    output.puts("  contato #{contact.id}: #{e.class}: #{e.message}")
    false
  end

  def progress(done, total)
    output.puts("  #{done}/#{total} consultados") if (done % 25).zero?
  end

  def job
    Channels::Whatsapp::UazapiAvatarJob
  end
end
