# Clientes (Empresas): o cadastro e a cobranca. As credenciais de acesso guardadas
# no cadastro (senhas de banco, AnyDesk, RDP) NAO saem - nao ha coluna delas aqui.
class DataExports::Sheets::Companies < DataExports::Sheets::Base
  HEADERS = ['Código', 'Nome', 'Razão social', 'CNPJ', 'IE', 'IM', 'Domínio', 'Situação', 'Categoria', 'Nicho', 'Subnicho',
             'Especialista', 'Módulos do sistema', 'Tipo de cobrança', 'Valor da cobrança', 'Taxa de implantação',
             'Início no sistema', 'Tipo de contrato', 'Fila padrão', 'Nível de classificação', 'Bloqueada', 'CEP', 'Rua',
             'Número', 'Complemento', 'Bairro', 'Cidade', 'UF', 'Qtde de contatos', 'Criada em', 'Última atividade'].freeze
  STATUSES = { 'active' => 'Ativo', 'inactive' => 'Inativo' }.freeze
  BILLING = { 'monthly' => 'Mensal', 'annual' => 'Anual' }.freeze
  INCLUDES = [:company_category, :company_niche, :company_sub_niche, :specialist, :contract, :default_queue, :system_modules].freeze

  def sheets
    scope = period(Company.where(account_id: account.id))
    scope = scope.where(status: filters['status']) if filters['status'].present?

    [sheet(name: 'Clientes', headers: HEADERS, scope: scope, includes: INCLUDES) { |batch| batch.map { |company| row(company) } }]
  end

  private

  def row(company)
    [company.codigo, company.name, company.legal_name, company.cnpj, company.ie, company.im, company.domain,
     STATUSES[company.status.to_s], company.company_category&.name, company.company_niche&.name,
     company.company_sub_niche&.name, company.specialist&.name, company.system_modules.map(&:name).join('; ').presence,
     BILLING[company.billing_type.to_s], money(company.billing_amount), money(company.implementation_fee),
     date(company.system_started_on), company.contract&.contract_type, company.default_queue&.name,
     company.classification_level, yes_no(company.blocked), company.address_zip_code, company.address_street,
     company.address_number, company.address_complement, company.address_neighborhood, company.address_city,
     company.address_state, company.contacts_count, local_time(company.created_at), local_time(company.last_activity_at)]
  end
end
