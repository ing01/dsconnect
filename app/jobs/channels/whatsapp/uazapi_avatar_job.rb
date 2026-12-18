# Copia a foto de perfil do WhatsApp (UAZAPI) para o contato. O link da UAZAPI e'
# temporario, entao a imagem fica guardada aqui. Consulta no maximo uma vez por semana
# e nao troca foto que nao veio do WhatsApp (enviada pela equipe, por exemplo).
class Channels::Whatsapp::UazapiAvatarJob < ApplicationJob
  queue_as :low

  CHECK_EVERY = 7.days

  def self.schedule(contact, channel)
    return unless due?(contact)

    # Marca antes de enfileirar: uma rajada de mensagens nao vira uma rajada de consultas.
    mark(contact, 'whatsapp_avatar_checked_at' => Time.current.iso8601)
    perform_later(contact, channel)
  end

  def self.due?(contact)
    return false if contact.phone_number.blank? || own_photo?(contact)

    checked_at = contact.additional_attributes.to_h['whatsapp_avatar_checked_at']
    checked_at.blank? || Time.zone.parse(checked_at) < CHECK_EVERY.ago
  end

  def self.own_photo?(contact)
    contact.avatar.attached? && contact.avatar.blob.id != contact.additional_attributes.to_h['whatsapp_avatar_blob_id']
  end

  def self.mark(contact, values)
    attributes = contact.additional_attributes.to_h.merge(values)
    contact.update_columns(additional_attributes: attributes) # rubocop:disable Rails/SkipsModelValidations
  end

  def perform(contact, channel)
    return if self.class.own_photo?(contact)

    url = channel.provider_service.profile_picture_url(contact.phone_number.delete('^0-9'))
    return if url.blank?

    previous = contact.avatar.blob&.id
    Avatar::AvatarFromUrlJob.perform_now(contact, url)
    contact.reload
    return unless contact.avatar.attached? && contact.avatar.blob.id != previous

    self.class.mark(contact, 'whatsapp_avatar_blob_id' => contact.avatar.blob.id)
  end
end
