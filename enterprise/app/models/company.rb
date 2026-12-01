# == Schema Information
#
# Table name: companies
#
#  additional_attributes :jsonb
#  custom_attributes     :jsonb
#  last_activity_at      :datetime
#  id             :bigint           not null, primary key
#  contacts_count :integer
#  description    :text
#  domain         :string
#  name           :string           not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  account_id     :bigint           not null
#
# Indexes
#
#  index_companies_on_account_and_domain   (account_id,domain) UNIQUE WHERE (domain IS NOT NULL)
#  index_companies_on_account_id           (account_id)
#  index_companies_on_name_and_account_id  (name,account_id)
#
class Company < ApplicationRecord
  include Avatarable

  ACTIVITY_ROLLUP_INTERVAL = 5.minutes
  BILLING_TYPES = %w[monthly annual].freeze
  # Ativo / Inativo - todo cliente comeca Ativo (default da coluna).
  STATUSES = %w[active inactive].freeze

  validates :account_id, presence: true
  validates :name, presence: true, length: { maximum: Limits::COMPANY_NAME_LENGTH_LIMIT }
  validates :domain, allow_blank: true, format: {
    with: /\A[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?)+\z/,
    message: I18n.t('errors.companies.domain.invalid')
  }
  validates :domain, uniqueness: { scope: :account_id }, if: -> { domain.present? }
  validates :description, length: { maximum: Limits::COMPANY_DESCRIPTION_LENGTH_LIMIT }
  validates :custom_attributes, jsonb_attributes_length: true
  validates :cnpj, uniqueness: { scope: :account_id }, if: -> { cnpj.present? }
  validate :validate_cnpj_checksum, if: -> { cnpj.present? }
  validates :codigo, uniqueness: { scope: :account_id }, if: -> { codigo.present? }
  validates :billing_type, inclusion: { in: BILLING_TYPES }, allow_blank: true
  validates :status, inclusion: { in: STATUSES }
  validates :billing_amount, :implementation_fee, numericality: { greater_than_or_equal_to: 0 }, allow_blank: true

  # A antiga Prioridade (Baixa/Media/Alta, calculada pela mensalidade) foi
  # removida a pedido da Ingrid (2026-11-23): a coluna `client_level` continua
  # no banco, sem uso, ate a nova classificacao por cobranca.
  #
  # Nivel: classificacao manual de 1 a 5 (pedido da Ingrid, 2026-11-09). Nula/em
  # branco significa "ainda nao classificada".
  validates :classification_level, numericality: {
    only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 5
  }, allow_nil: true
  before_validation :sync_billing_from_contract, if: :will_save_change_to_contract_id?

  # Same gate as `Contact#blocked` - the WhatsApp triage flow refuses to
  # proceed for a blocked Empresa (`AutomationRules::Flow::BlockGateService`).

  belongs_to :account
  belongs_to :company_category, optional: true
  # Segunda lista de opcoes com criacao livre, separada de `company_category`
  # (pedido da Ingrid, 2026-11-09 - "Nicho" nao e' a mesma coisa que "Categoria").
  belongs_to :company_niche, optional: true
  # Subnicho - segunda classificacao, INDEPENDENTE do Nicho acima (nao e' um
  # filho obrigatorio dele; pedido da Ingrid, 2026-11-17).
  belongs_to :company_sub_niche, optional: true
  # Agente responsavel pela Empresa - so' uma marcacao informativa, nao muda
  # quem pode ver/editar a Empresa nem os tickets dela.
  belongs_to :specialist, class_name: 'User', optional: true
  belongs_to :contract, optional: true
  # Fila padrao (pedido da Ingrid, 2026-12-01): o cliente desta Empresa cai
  # direto nesta Fila, qualquer que seja a caixa de entrada - ver
  # Conversation#routing_default_queue. Toda Empresa nova comeca na Fila
  # "Suporte" da conta (`assign_support_queue`).
  belongs_to :default_queue, class_name: 'ServiceQueue', optional: true
  # `contacts` (via the FK) is the Empresa's primary/first contacts - kept for
  # counter_cache/ticket compatibility. `company_contacts` is the full
  # membership list, since a Contact can now work at more than one Empresa.
  has_many :contacts, dependent: :nullify
  has_many :company_contacts, dependent: :destroy
  has_many :member_contacts, through: :company_contacts, source: :contact
  # Tickets point at the Empresa directly. `nullify` rather than `destroy`:
  # removing a company must never take support history with it.
  has_many :tickets, dependent: :nullify
  # Same reasoning as tickets: deleting an Empresa must not erase the SAC
  # history it produced.
  has_many :manifestations, dependent: :nullify
  # Same reasoning: the monthly satisfaction survey history must survive the
  # Empresa being deleted.
  has_many :monthly_satisfaction_surveys, dependent: :nullify
  has_many :company_credentials, dependent: :destroy
  has_many :company_system_modules, dependent: :destroy
  has_many :system_modules, through: :company_system_modules
  # `nullify` - excluir um Projeto nao pode apagar a Empresa nem seu
  # historico de cobranca, so o vinculo com aquele Projeto especifico.
  has_many :projects, dependent: :nullify
  before_validation :prepare_jsonb_attributes
  before_validation :normalize_cnpj
  before_validation :normalize_codigo
  before_validation :assign_support_queue, on: :create
  validate :default_queue_belongs_to_account
  after_create_commit :fetch_favicon, if: -> { domain.present? }
  after_update_commit :enqueue_contact_company_name_sync, if: :saved_change_to_name?

  scope :ordered_by_name, -> { order(:name) }
  scope :search_by_name_or_domain, lambda { |query|
    where('name ILIKE :search OR domain ILIKE :search OR codigo ILIKE :search', search: "%#{query.strip}%")
  }

  scope :order_on_contacts_count, lambda { |direction|
    order(
      Arel::Nodes::SqlLiteral.new(
        sanitize_sql_for_order("\"companies\".\"contacts_count\" #{direction} NULLS LAST")
      )
    )
  }
  scope :order_on_last_activity_at, lambda { |direction|
    order(
      Arel::Nodes::SqlLiteral.new(
        sanitize_sql_for_order("\"companies\".\"last_activity_at\" #{direction} NULLS LAST")
      )
    )
  }

  def record_activity_at!(activity_at)
    return if last_activity_at.present? && last_activity_at > activity_at - ACTIVITY_ROLLUP_INTERVAL

    update!(last_activity_at: activity_at)
  end

  private

  DEFAULT_QUEUE_NAME = 'suporte'.freeze

  # So' na criacao, e so' quando ninguem escolheu: limpar o campo depois e' uma
  # escolha e fica valendo.
  def assign_support_queue
    return if default_queue_id.present? || account.blank?

    self.default_queue = account.queues.where('LOWER(TRIM(name)) = ?', DEFAULT_QUEUE_NAME)
                                .order(active: :desc, id: :asc).first
  end

  def default_queue_belongs_to_account
    return if default_queue.blank? || default_queue.account_id == account_id

    errors.add(:default_queue, 'must belong to the same account')
  end

  CNPJ_FIRST_DIGIT_WEIGHTS = [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2].freeze
  CNPJ_SECOND_DIGIT_WEIGHTS = [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2].freeze
  CPF_FIRST_DIGIT_WEIGHTS = [10, 9, 8, 7, 6, 5, 4, 3, 2].freeze
  CPF_SECOND_DIGIT_WEIGHTS = [11, 10, 9, 8, 7, 6, 5, 4, 3, 2].freeze

  # `cnpj` holds either document: clientes PJ trazem CNPJ (14 digitos), mas a
  # importacao por planilha e a triagem do WhatsApp tambem aceitam CPF (11
  # digitos) para cliente pessoa fisica. Publico e de classe porque a checagem
  # vale fora do cadastro: a triagem das automacoes precisa recusar um
  # documento invalido antes de procurar a empresa, e duas implementacoes da
  # mesma conta acabariam divergindo.
  def self.valid_cnpj?(value)
    digits = value.to_s.gsub(/\D/, '')
    return false if digits.chars.uniq.length == 1

    case digits.length
    when 11 then valid_cpf_digits?(digits)
    when 14 then valid_cnpj_digits?(digits)
    else false
    end
  end

  def self.valid_cnpj_digits?(digits)
    numbers = digits.chars.map(&:to_i)
    first = mod11_check_digit(numbers[0..11], CNPJ_FIRST_DIGIT_WEIGHTS)
    second = mod11_check_digit(numbers[0..11] + [first], CNPJ_SECOND_DIGIT_WEIGHTS)

    numbers[12] == first && numbers[13] == second
  end

  def self.valid_cpf_digits?(digits)
    numbers = digits.chars.map(&:to_i)
    first = mod11_check_digit(numbers[0..8], CPF_FIRST_DIGIT_WEIGHTS)
    second = mod11_check_digit(numbers[0..8] + [first], CPF_SECOND_DIGIT_WEIGHTS)

    numbers[9] == first && numbers[10] == second
  end

  def self.mod11_check_digit(digits, weights)
    remainder = digits.each_with_index.sum { |digit, index| digit * weights[index] } % 11
    remainder < 2 ? 0 : 11 - remainder
  end

  def prepare_jsonb_attributes
    self.additional_attributes = {} unless additional_attributes.is_a?(Hash)
    self.custom_attributes = {} unless custom_attributes.is_a?(Hash)
  end

  def normalize_cnpj
    self.cnpj = cnpj.gsub(/\D/, '') if cnpj.present?
    self.cnpj = nil if cnpj.blank?
  end

  def normalize_codigo
    self.codigo = codigo.strip if codigo.present?
    self.codigo = nil if codigo.blank?
  end

  # So dispara no MOMENTO em que o vinculo com o contrato muda (selecionar ou
  # trocar) - depois disso `billing_type`/`billing_amount` viram colunas
  # normais, editaveis a mao (botao de "editar" no frontend) sem nunca mais
  # serem sobrescritas so por o Contrato em si mudar de valor depois.
  #
  # Empresa participante recebe o valor TOTAL do contrato, nunca dividido
  # entre as participantes - decisao confirmada com a Ingrid (contrato
  # inteiro justifica aquele nivel de atendimento pra qualquer uma delas).
  def sync_billing_from_contract
    if contract.blank?
      self.billing_type = nil
      self.billing_amount = nil
      return
    end

    self.billing_type = contract.contract_type
    self.billing_amount = contract.computed_total_value
  end

  def validate_cnpj_checksum
    errors.add(:cnpj, :invalid) unless self.class.valid_cnpj?(cnpj)
  end

  def fetch_favicon
    Avatar::AvatarFromFaviconJob.set(wait: 5.seconds).perform_later(self)
  end

  def enqueue_contact_company_name_sync
    Companies::SyncContactNamesJob.perform_later(company_id: id)
  end
end
