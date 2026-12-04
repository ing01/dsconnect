# Solicitantes (contatos). Nada de senha, token ou dado de acesso: so' o cadastro e
# se a pessoa tem acesso a Area do Cliente.
class DataExports::Sheets::Contacts < DataExports::Sheets::Base
  HEADERS = ['ID', 'Nome', 'E-mail', 'Telefone', 'Empresa principal', 'Todas as empresas', 'Tipo', 'Bloqueado',
             'Acesso à Área do Cliente', 'Último acesso à Área do Cliente', 'Local', 'País', 'Identificador', 'Criado em',
             'Última atividade'].freeze
  TYPES = { 'visitor' => 'Visitante', 'lead' => 'Lead', 'customer' => 'Cliente' }.freeze

  def sheets
    scope = period(Contact.where(account_id: account.id))

    [sheet(name: 'Solicitantes', headers: HEADERS, scope: scope, includes: [:company, :companies]) do |batch|
      batch.map { |contact| row(contact) }
    end]
  end

  private

  def row(contact)
    [contact.id, contact.name, contact.email, contact.phone_number, contact.company&.name,
     contact.companies.map(&:name).join('; ').presence, TYPES[contact.contact_type.to_s], yes_no(contact.blocked),
     yes_no(contact.client_access_enabled), local_time(contact.client_last_sign_in_at), contact.location,
     contact.country_code, contact.identifier, local_time(contact.created_at), local_time(contact.last_activity_at)]
  end
end
