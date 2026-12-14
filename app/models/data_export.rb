# Um pedido de exportacao para Excel (Configuracoes > Dados > Exportar).
#
# Serve de auditoria tambem: a linha fica depois que o arquivo expira, dizendo quem
# exportou o que e quando.
class DataExport < ApplicationRecord
  # Relatorio "Atendimentos da IA" com as conversas completas. Usa a mesma fila de pedidos,
  # mas e' pedido e baixado pela tela do relatorio, nao por Dados > Exportar.
  AI_REPORT_KIND = 'ai_attendance'.freeze
  KINDS = ['companies', 'contacts', 'tickets', 'conversations', 'projects', 'team', AI_REPORT_KIND].freeze
  FILE_TTL = 7.days
  # Parado em "processando" por mais que isto = o processo caiu no meio.
  STALLED_AFTER = 1.hour

  # Filtros aceitos em cada exportacao; qualquer outro e' descartado.
  FILTERS_BY_KIND = {
    'companies' => %w[created_from created_to status],
    'contacts' => %w[created_from created_to],
    'tickets' => %w[created_from created_to status team_id],
    'conversations' => %w[created_from created_to status inbox_id],
    'projects' => %w[created_from created_to status],
    'team' => [],
    AI_REPORT_KIND => %w[from to inbox_id outcome file_format include_messages]
  }.freeze
  ID_FILTERS = %w[team_id inbox_id].freeze
  DATE_FILTERS = %w[created_from created_to].freeze

  belongs_to :account
  belongs_to :user, optional: true

  has_one_attached :file

  enum status: { pending: 0, processing: 1, completed: 2, failed: 3 }

  before_validation :sanitize_filters
  before_validation :snapshot_requester, on: :create

  validates :kind, inclusion: { in: KINDS }
  validate :filters_are_valid

  scope :recent, -> { order(id: :desc) }
  # Os pedidos de Dados > Exportar (sem os de relatorio).
  scope :from_data_page, -> { where.not(kind: AI_REPORT_KIND) }
  scope :expired, -> { completed.where('expires_at < ?', Time.current) }
  scope :stalled, -> { processing.where('started_at < ?', STALLED_AFTER.ago) }

  def self.status_values_for(kind)
    case kind
    when 'companies' then Company::STATUSES
    when 'tickets' then Ticket.statuses.keys
    when 'conversations' then Conversation.statuses.keys
    when 'projects' then Project.statuses.keys
    else []
    end
  end

  def downloadable?
    completed? && file.attached? && (expires_at.nil? || expires_at.future?)
  end

  def filename
    name = kind == AI_REPORT_KIND ? 'atendimentos-ia' : kind
    "#{name}-#{ReportTimezone.stamp(account, completed_at || created_at)}.#{extension}"
  end

  def extension
    filters['file_format'] == 'pdf' ? 'pdf' : 'xlsx'
  end

  def mark_completed!(row_count:)
    now = Time.current
    update!(status: :completed, row_count: row_count, completed_at: now, expires_at: now + FILE_TTL, error_message: nil)
  end

  def mark_failed!(message)
    update!(status: :failed, error_message: message, completed_at: Time.current)
  end

  private

  def sanitize_filters
    allowed = FILTERS_BY_KIND.fetch(kind.to_s, [])
    self.filters = filters.to_h.stringify_keys.slice(*allowed).transform_values { |value| value.to_s.strip }.compact_blank
  end

  def snapshot_requester
    self.requested_by_name ||= user&.name
  end

  def filters_are_valid
    validate_dates
    validate_status
    ID_FILTERS.each do |key|
      errors.add(:filters, "#{key} invalido") if filters[key].present? && filters[key] !~ /\A\d+\z/
    end
  end

  def validate_dates
    dates = DATE_FILTERS.index_with { |key| parse_date(filters[key]) }
    DATE_FILTERS.each do |key|
      errors.add(:filters, "#{key} invalida") if filters[key].present? && dates[key].nil?
    end
    return unless dates.values.all? && dates['created_from'] > dates['created_to']

    errors.add(:filters, 'o periodo termina antes de comecar')
  end

  def validate_status
    return if filters['status'].blank?
    return if self.class.status_values_for(kind).include?(filters['status'])

    errors.add(:filters, 'status invalido')
  end

  def parse_date(value)
    Date.iso8601(value) if value.present?
  rescue Date::Error
    nil
  end
end
