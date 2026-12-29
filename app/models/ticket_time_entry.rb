class TicketTimeEntry < ApplicationRecord
  # `ligacao` e' o tempo de um atendimento por telefone (Suporte). So' vale em ticket marcado
  # como ligacao e fica de fora das horas dos projetos (PROJECT_CATEGORIES).
  CALL_CATEGORY = 'ligacao'.freeze
  PROJECT_CATEGORIES = %w[implantacao desenvolvimento dev_geral].freeze
  CATEGORIES = [*PROJECT_CATEGORIES, CALL_CATEGORY].freeze

  belongs_to :account
  belongs_to :ticket
  belongs_to :user

  validates :category, inclusion: { in: CATEGORIES }
  validate :call_category_needs_phone_call_ticket, if: -> { category_changed? && category == CALL_CATEGORY }
  # Nulo e valido: Mesa sem niveis aponta como sempre apontou.
  validates :level, inclusion: { in: AssigneeLeveled::ALL_LEVELS }, allow_nil: true
  validates :hours, presence: true, numericality: { greater_than: 0 }
  validates :worked_on, presence: true

  before_validation :set_defaults, on: :create

  after_create_commit { log_activity(:time_entry_added) }
  after_destroy_commit { log_activity(:time_entry_removed) unless destroyed_by_association }

  scope :ordered, -> { order(worked_on: :desc, id: :desc) }
  scope :for_level, ->(level) { where(level: level) }

  # Quem decide se a categoria de ligacao vale e' o ticket: so' o marcado como atendimento por
  # telefone aceita apontar ligacao. Conferido so' ao criar ou trocar a categoria: se a marca sair
  # depois, o que ja foi lancado continua valendo.
  def self.call_category_allowed?(ticket)
    ticket&.phone_call? || false
  end

  private

  def call_category_needs_phone_call_ticket
    return if self.class.call_category_allowed?(ticket)

    errors.add(:base, I18n.t('errors.ticket_time_entry.call_needs_phone_call'))
  end

  def log_activity(type)
    ticket.log_activity!(
      type, user: Current.user || user, new_value: "#{hours}h",
      details: {
        'Categoria' => category, 'Horas' => hours.to_s, 'Data' => worked_on&.strftime('%d/%m/%Y'),
        'Apontado por' => user&.name, 'Nível' => level&.to_s, 'Observação' => note.presence
      }.compact
    )
  end

  def set_defaults
    self.worked_on ||= Time.zone.today
    self.user ||= Current.user
    self.level ||= inferred_level
  end

  # Em que nivel quem apontou estava neste ticket. Gravado no momento do
  # apontamento: se o responsavel mudar depois, o que ja foi lancado continua
  # pertencendo ao nivel em que foi feito.
  def inferred_level
    return unless ticket&.assignee_levels_enabled?

    ticket.level_of(user_id)
  end
end
