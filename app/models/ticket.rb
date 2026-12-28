class Ticket < ApplicationRecord
  include Events::Types
  include TicketBroadcastable
  include TicketClosing
  include TicketBlocking
  include TicketFinalizable
  include TicketAssigneeLevels
  include TicketCustomer
  include TicketOpening
  include TicketRelatable
  include TicketParentNotifiable
  include TicketCategoryAttachments
  include TicketTriage
  include TicketSlaExtendable

  belongs_to :account
  belongs_to :ticket_column
  belongs_to :assignee, class_name: 'User', optional: true
  # Os responsaveis do Nivel 2 ao teto. `assignee` continua sendo o Nivel 1 -
  # vide AssigneeLeveled. Declarados em laco porque a quantidade que cada Mesa
  # usa e configuracao: o registro tem lugar para todos, e a Mesa diz quais valem.
  (AssigneeLeveled::MIN_LEVEL..AssigneeLeveled::MAX_LEVEL).each do |level|
    belongs_to AssigneeLeveled.assignee_association(level), class_name: 'User', optional: true
  end
  # The ticket's "Mesa de Servico". Mandatory and always kept consistent
  # with `ticket_column.team_id` (see `team_matches_ticket_column`) - a
  # ticket's Mesa is defined by which Mesa's Estagio it currently sits in.
  belongs_to :team
  belongs_to :project, optional: true
  belongs_to :project_task_template, optional: true
  # A Complexidade. Opcional no registro de proposito: todo ticket que ja existe
  # continua valido sem ela, e a exigencia aparece apenas no fechamento - ver
  # TicketClosing#missing_close_requirements.
  belongs_to :ticket_complexity, optional: true
  # Modulo de Desenvolvimento (Backlog + Sprints). `nil` = Backlog, ou uma
  # Mesa que nao usa o modulo (toda Mesa pode, em tese, ter um ticket
  # apontando pra um sprint - quem decide se isso aparece em alguma tela e'
  # o frontend, olhando `team.development_module_enabled`).
  belongs_to :sprint, optional: true

  has_many :ticket_conversations, dependent: :destroy, inverse_of: :ticket
  has_many :conversations, through: :ticket_conversations
  has_many :ticket_activities, dependent: :destroy
  has_many :ticket_comments, dependent: :destroy
  has_many :ticket_attachments, dependent: :destroy
  has_many :ticket_followers, dependent: :destroy
  has_many :followers, through: :ticket_followers, source: :user
  has_many :calendar_event_tickets, dependent: :destroy
  has_many :calendar_events, through: :calendar_event_tickets
  has_many :ticket_checklist_items, -> { order(:position, :id) }, dependent: :destroy, inverse_of: :ticket
  has_many :ticket_time_entries, -> { order(worked_on: :desc, id: :desc) }, dependent: :destroy, inverse_of: :ticket
  # Cronometros em andamento (ver TicketTimer): ainda nao sao horas lancadas.
  has_many :ticket_timers, dependent: :destroy, inverse_of: :ticket
  # Uma proposta pode valer para varios tickets; esta e' a lista das que
  # aparecem neste. `created_ticket_proposals` sao as que nasceram aqui - sem
  # elas, excluir o ticket falharia pela chave estrangeira de `ticket_id`.
  has_many :ticket_proposal_links, dependent: :destroy
  has_many :ticket_proposals, through: :ticket_proposal_links
  has_many :created_ticket_proposals, class_name: 'TicketProposal', dependent: :destroy, inverse_of: :ticket

  validates :title, presence: true
  # Texto longo do card do Jira (Modulo de Desenvolvimento) - guardado em
  # `custom_attributes`, mas com teto proprio em vez dos 1500 caracteres gerais.
  LONG_TEXT_CUSTOM_ATTRIBUTES = %w[observacoes_dev observacoes_teste documentacao instrucoes analise].freeze

  validates :custom_attributes, jsonb_attributes_length: { long_text_keys: LONG_TEXT_CUSTOM_ATTRIBUTES }

  # Modulos alterados no desenvolvimento, pra quem vai compilar saber o que
  # compilar (pedido da Ingrid, 2026-12-02). `compile_dll` marca que a
  # compilacao e' a da DLL, que e' diferente. So' faz sentido em Mesa com o
  # Modulo de Desenvolvimento, mas nao ha trava aqui (igual a `sprint_id`).
  COMPILE_MODULES_MAX = 30
  COMPILE_MODULE_NAME_MAX = 120
  before_validation :normalize_compile_modules
  validate :compile_modules_within_limits
  # Modulo e versao em que o desenvolvimento terminou (texto livre, OPCIONAL). Perguntado ao enviar o
  # ticket filho para o Finalizado; o pai recebe o mesmo valor (Tickets::ChildCompletedNotificationBuilder).
  MODULE_VERSION_MAX = 500
  before_validation { self.module_version = module_version.to_s.strip.presence }
  validates :module_version, length: { maximum: MODULE_VERSION_MAX }
  validate :ticket_column_belongs_to_account
  validate :team_matches_ticket_column

  # Sobrescreve o teto generico do ApplicationRecord (255 pra string, 20 mil
  # pra text - anti-DOS) so' pra estes dois campos: planilhas de importacao
  # reais (Movidesk) trazem historico de desenvolvimento e descricoes bem
  # mais longos que isso. Nenhuma das duas colunas tem limite no banco
  # (`t.string "jira_key"` sem `limit:`, `t.text "description"`) - so' a
  # validacao generica barrava.
  validates :jira_key, length: { maximum: ApplicationRecord::MAX_TEXT_COLUMN_LENGTH }
  validates :description, length: { maximum: 100_000 }
  # Observacao livre (qualquer Mesa). Em branco e' o mesmo que sem observacao: `nil`, para
  # que remover pela API ("" ou null) e esvaziar o editor da tela deem no mesmo.
  validates :observation, length: { maximum: 100_000 }
  before_validation { self.observation = nil if observation.blank? }

  enum priority: { low: 0, medium: 1, high: 2, urgent: 3 }
  # Lifecycle status. Intentionally independent from `ticket_column` (which
  # represents the Kanban workflow stage/queue a ticket is currently in) and
  # from the status of any linked Conversation - moving columns, resolving,
  # closing and reopening are all distinct, separately tracked transitions.
  # `cancelled` is a terminal state distinct from `closed`: a closed ticket was
  # dealt with, a cancelled one never will be. `close_reason` further qualifies
  # why a ticket left the open state (e.g. 'merged') without needing a global
  # status per reason.
  enum status: { open: 0, resolved: 1, closed: 2, cancelled: 3 }
  # So' usado pelo Modulo de Desenvolvimento - `nil` em qualquer ticket de uma
  # Mesa comum.
  # `story` (Historia) entrou depois, com o proximo numero: o valor fica GRAVADO
  # na coluna, entao `bug` e `task` continuam sendo 0 e 1.
  enum development_type: { bug: 0, task: 1, story: 2 }

  # What the Kanban shows. Everything except `open` is a terminal state: the
  # ticket was dealt with (resolved/closed) or never will be (cancelled), so it
  # leaves the operational board. It is still in the database and still reachable
  # through the "Busca detalhada", which deliberately does NOT apply this scope.
  scope :operational, -> { where(status: :open) }
  # O que o quadro Kanban desenha: os abertos e tambem os RESOLVIDOS e FECHADOS, no
  # Estagio em que estiverem - pedido da Ingrid, 2026-11-25, para dar pra ver no
  # quadro o que ja foi concluido. So' o cancelado continua fora.
  scope :on_board, -> { where.not(status: :cancelled) }
  # Abertos primeiro, na ordem do quadro; depois os resolvidos/fechados, o
  # concluido mais recente primeiro. Sem isso o limite por coluna
  # (TicketColumn::BOARD_TICKETS_LIMIT) cortaria justamente os ultimos
  # concluidos, que ganham a maior posicao.
  BOARD_ORDER_SQL = 'CASE WHEN tickets.status = 0 THEN 0 ELSE 1 END ASC, ' \
                    'COALESCE(tickets.closed_at, tickets.resolved_at) DESC NULLS LAST, ' \
                    'tickets.position ASC, tickets.id ASC'

  # Fila de suporte da triagem automatica: prioridade do ticket (urgente > alta
  # > media > baixa), com data de criacao como desempate. Independente do
  # `position`/Kanban manual, que continua existindo a parte - esta e uma
  # visualizacao ordenada adicional, nao substitui o board.
  scope :support_queue_order, lambda {
    order(Arel.sql(
      "CASE tickets.priority WHEN #{priorities[:urgent]} THEN 0 " \
      "WHEN #{priorities[:high]} THEN 1 WHEN #{priorities[:medium]} THEN 2 ELSE 3 END, " \
      'tickets.created_at ASC'
    ))
  }

  # Set while a composite operation (a transfer) writes several tracked columns
  # at once, so the operation logs one auditable activity instead of four
  # disconnected ones. See `Tickets::TransferService`.
  attr_accessor :skip_change_activities

  # Set by Tickets::ImportService: uma planilha de milhares de linhas disparava,
  # por linha, EventDispatcherJob + ActionCableBroadcastJob (broadcast em tempo
  # real pra toda sessao conectada) - multiplicado por dezenas de milhares de
  # linhas, isso sozinho derrubava o worker (Sidekiq) no meio da importacao.
  # Ticket historico importado nao precisa de nenhum dos dois: ninguem esta
  # olhando a tela esperando aquele ticket especifico aparecer ao vivo.
  attr_accessor :skip_realtime_dispatch

  # Where the ticket was opened from - 'manual', or the channel of the
  # Conversation it was opened from. Set by the caller before saving, because
  # the conversation is only linked after the ticket exists.
  attr_accessor :origin

  before_validation :set_default_position, on: :create
  # Runs as `before_create` (not `before_validation`) so the Postgres
  # advisory lock it takes is scoped to the same transaction as the INSERT
  # (Rails wraps `save!` in one automatically) - it's held until the row is
  # actually committed, closing the race window a `before_validation` lock
  # would leave between releasing the lock and persisting the row.
  before_create :set_display_id

  # Depois do `_commit`, e nao junto com ele: `attach_to!` grava
  # TicketChecklistItem (outra tabela), e um `after_create` comum ja roda
  # dentro da MESMA transacao do INSERT do ticket - sem isso, criar um ticket
  # fora da Mesa com checklist padrao (o caso comum) pagaria uma transacao a
  # mais por ticket so para o commit separado nao ganhar nada.
  after_create :attach_default_checklist
  after_create_commit :log_created_activity, :dispatch_ticket_created_event
  after_update_commit :log_changes_activity, :dispatch_ticket_updated_event
  # Sem isto o card apagado por outra pessoa fica no quadro de todo mundo ate
  # alguem recarregar a pagina.
  after_destroy_commit :dispatch_ticket_deleted_event

  # Maps a changed attribute (from `saved_changes`) to the TicketActivity
  # type it should log. Status transitions are logged separately by
  # resolve!/close!/reopen! (with a more specific activity type), so
  # `status` is intentionally excluded here.
  TRACKED_ATTRIBUTE_ACTIVITY_TYPES = {
    'title' => :title_changed,
    'company_id' => :company_changed,
    'contact_id' => :contact_changed,
    'ticket_category_id' => :category_changed,
    'ticket_column_id' => :column_changed,
    'priority' => :priority_changed,
    'assignee_id' => :assignee_changed,
    'team_id' => :team_changed,
    'due_date' => :due_date_changed,
    'scheduled_at' => :scheduled_at_changed,
    'description' => :description_changed,
    'observation' => :observation_changed,
    'phone_call' => :phone_call_changed,
    'resolution' => :resolution_changed,
    'ticket_complexity_id' => :complexity_changed,
    'assignee_2_id' => :assignee_level_changed,
    'assignee_3_id' => :assignee_level_changed,
    'assignee_4_id' => :assignee_level_changed,
    'assignee_5_id' => :assignee_level_changed
  }.freeze

  # Moves the ticket to another column and/or position, re-indexing the
  # affected column(s) so ticket positions stay contiguous after a
  # Kanban drag-and-drop. This is a workflow-stage change only; it never
  # touches `status`.
  def move_to!(ticket_column:, position:)
    # As exigencias do Estagio (responsavel, datas...) sao condicoes para
    # TRABALHAR o ticket; um finalizado so' esta sendo arrumado no quadro - mesma
    # logica de `move_to_finalized_column!`, que tambem nao as aplica.
    validate_target_column_rules!(ticket_column) unless finalized?
    transaction do
      previous_column = self.ticket_column
      hand_over_unsupported_assignees(ticket_column.team)
      # Keeps `team_id` (Mesa) in lockstep with the Estagio being moved
      # into, so a ticket can never end up pointing at a column from a
      # different Mesa than the one it's tagged with.
      update!(ticket_column: ticket_column, team: ticket_column.team, position: position)
      reindex_column!(previous_column) if previous_column != ticket_column
      reindex_column!(ticket_column)
    end
  end

  def resolve!(user = Current.user)
    return if resolved?

    ensure_checklist_completed!
    update!(status: :resolved, resolved_at: Time.zone.now)
    ticket_activities.create!(account_id: account_id, user: user, activity_type: :resolved)
    advance_project_stage_if_needed!
  end

  # `skip_requirements` is for administrative closes only - grouping a ticket
  # into another is not a finished attendance. See TicketClosing.
  #
  # `resolution` e' a Resolucao escrita por quem fecha. Entra ANTES da checagem,
  # para ela contar como cumprida, e so' e' gravada junto com o fechamento: se a
  # checagem recusar, o texto nao fica a meio caminho no ticket.
  def close!(user = Current.user, skip_requirements: false, resolution: nil, module_version: nil)
    return if closed?

    self.resolution = resolution.to_s.strip if resolution.present?
    self.module_version = module_version if module_version.present?
    ensure_checklist_completed! unless skip_requirements
    ensure_closeable!(skip_requirements: skip_requirements)

    # Encerrar um chamado que ainda esta na Triagem tambem o tira da fila:
    # ninguem vai aprovar algo ja resolvido, e deixa-lo la mantinha o contador
    # e a lista da Triagem apontando para um ticket que nao precisa de decisao.
    triage_attrs = pending_triage? ? { pending_triage: false, triaged_at: Time.zone.now, triaged_by: user } : {}
    update!(status: :closed, closed_at: Time.zone.now, **triage_attrs)
    ticket_activities.create!(account_id: account_id, user: user, activity_type: :closed)
    move_to_finalized_column!
    advance_project_stage_if_needed!
  end

  # Um item de checklist OBRIGATORIO pendente bloqueia a conclusao, a menos
  # que ja exista um Apontamento (calendar_event) vinculado ao ticket - o
  # mesmo criterio que TicketColumn#require_appointment? usa para a trava de
  # coluna. Itens nao obrigatorios sao so informativos e nunca bloqueiam.
  def ensure_checklist_completed!
    return if calendar_events.exists?
    return unless ticket_checklist_items.where(completed: false, required: true).exists?

    errors.add(:base, I18n.t('tickets.checklist.pending_items', default: 'Não é possível concluir esta tarefa. Existem itens pendentes no checklist.'))
    raise ActiveRecord::RecordInvalid.new(self)
  end

  def checklist_pending?
    ticket_checklist_items.where(completed: false, required: true).exists? && calendar_events.empty?
  end

  def advance_project_stage_if_needed!
    return if project.blank? || next_project_stage.blank?

    project.advance_stage!(next_project_stage)
  end

  def validate_target_column_rules!(target_column)
    if target_column.require_due_date? && due_date.blank?
      errors.add(:due_date, I18n.t('tickets.column_rules.require_due_date', default: 'Data de vencimento é obrigatória para esta coluna'))
    end
    if target_column.require_scheduled_at? && scheduled_at.blank?
      errors.add(:scheduled_at, I18n.t('tickets.column_rules.require_scheduled_at', default: 'Data de agendamento é obrigatória para esta coluna'))
    end
    if target_column.require_appointment? && calendar_events.empty?
      errors.add(:base, I18n.t('tickets.column_rules.require_appointment', default: 'Apontamento é obrigatório para esta coluna'))
    end
    if target_column.require_assignee? && assignee_id.blank?
      errors.add(:assignee, I18n.t('tickets.column_rules.require_assignee', default: 'Responsável é obrigatório para esta coluna'))
    end

    raise ActiveRecord::RecordInvalid.new(self) if errors.any?
  end

  def reopen!(user = Current.user)
    return if open?

    origin = column_before_finalized
    update!(status: :open, resolved_at: nil, closed_at: nil, cancelled_at: nil, close_reason: nil)
    ticket_activities.create!(account_id: account_id, user: user, activity_type: :reopened)
    restore_column!(origin)
  end

  # Encerrar ou cancelar leva o ticket para o Estagio Finalizado da Mesa (`kind: completed`).
  # E' uma SEGUNDA gravacao, depois da mudanca de status, de proposito: gravar as duas
  # coisas juntas faria o evento sair como `ticket.moved` e esconderia o `ticket.closed`
  # de quem escuta. O Estagio de onde ele saiu fica no Historico (`column_changed`), que e'
  # de onde a reabertura o busca. Regras do Estagio de destino (responsavel, data...) nao
  # barram: fechar nunca pode falhar por causa delas.
  def move_to_finalized_column!
    final = team&.ticket_columns&.find_by(kind: 'completed')
    return if final.blank? || final.id == ticket_column_id

    previous_column = ticket_column
    as_administrative_change do
      update!(ticket_column: final, position: (final.tickets.maximum(:position) || -1) + 1)
    end
    reindex_column!(previous_column)
  end

  # O Estagio em que o ticket estava antes de ir para o Finalizado, lido do Historico.
  # Nil quando ele nao esta num Finalizado, ou quando nao ha registro do Estagio anterior
  # (ticket antigo): nesse caso fica onde esta.
  def column_before_finalized
    return unless ticket_column&.kind == 'completed'

    entry = ticket_activities.column_changed.where(new_value: ticket_column_id.to_s).order(:id).last
    origin = team.ticket_columns.find_by(id: entry&.previous_value)
    origin unless origin.blank? || origin.kind == 'completed'
  end

  def restore_column!(origin)
    return if origin.blank?

    finalized_column = ticket_column
    update!(ticket_column: origin, position: (origin.tickets.maximum(:position) || -1) + 1)
    reindex_column!(finalized_column)
  end

  # Cancelling never deletes the ticket - it is a terminal status, so the
  # record, its history and its attachments all stay readable.
  def cancel!(user = Current.user, reason: nil)
    return if cancelled?

    # Cancelar um ticket que ainda esta na Triagem tambem o tira da fila, igual ao
    # encerramento: ninguem vai decidir sobre algo cancelado.
    triage_attrs = pending_triage? ? { pending_triage: false, triaged_at: Time.zone.now, triaged_by: user } : {}
    transaction do
      update!(status: :cancelled, cancelled_at: Time.zone.now, close_reason: reason.presence || 'cancelled', **triage_attrs)
      ticket_activities.create!(
        account_id: account_id, user: user, activity_type: :cancelled,
        previous_value: status_previously_was, meta: { reason: reason }.compact
      )
      move_to_finalized_column!
    end
  end

  # Solicitante. A ticket has no contact FK, so the requester is the contact of
  # the earliest linked Conversation. Resolved in Ruby rather than SQL so it
  # reuses the `conversations: :contact` preload instead of firing a query, and
  # `min_by(&:id)` makes it deterministic - `conversations.first` has no ORDER BY.
  # There is no `created_by_id` column; the opener is whoever the `created`
  # activity was attributed to. Nullable - tickets created outside a request
  # (seeds, console, automation) have no acting user.
  def created_by_user
    return @created_by_user if defined?(@created_by_user)

    @created_by_user = ticket_activities.to_a.find { |activity| activity.activity_type == 'created' }&.user
  end

  # Um so lugar para os registros auxiliares (anexo, apontamento, checklist,
  # vinculo de conversa) escreverem no Historico. `details` e o que a pessoa le
  # no "Informacoes" da entrada ({ rotulo => valor }).
  def log_activity!(activity_type, details: {}, user: Current.user, **attributes)
    ticket_activities.create!(
      account_id: account_id, user: user, activity_type: activity_type,
      meta: details.present? ? { details: details } : {}, **attributes
    )
  end

  # O chat de onde o ticket veio quando ele ja nao esta vinculado a nenhum: a
  # conversa foi apagada ou desvinculada. Sai do primeiro registro de vinculo, que
  # guarda o numero e a caixa de entrada - assim vale tambem para os tickets antigos.
  # `nil` enquanto houver conversa vinculada, ou se o ticket nunca teve uma.
  def origin_conversation_info
    return if ticket_conversations.any?

    linked = ticket_activities.where(activity_type: :conversation_linked).order(:id).first
    return if linked.blank?

    unlinked = ticket_activities.exists?(activity_type: :conversation_unlinked, new_value: linked.new_value)
    {
      display_id: linked.new_value.to_s.delete('#').to_i,
      inbox_name: linked.meta.to_h.dig('details', 'Caixa de entrada'),
      removed: unlinked ? 'unlinked' : 'deleted'
    }
  end

  private

  # Roda em TODO caminho que cria um ticket (criacao normal, ticket filho,
  # duplicar, Projetos) - nao so' na tela de criacao - porque a regra e' da
  # Mesa, e nao de uma unica tela. `default_checklist` so' existe quando um
  # admin configurou um, entao uma Mesa sem isso continua sem ganhar nada
  # sozinha.
  def attach_default_checklist
    team&.default_checklist&.attach_to!(self)
  end

  def set_default_position
    return if position.present? && position != 0

    self.position = (ticket_column&.tickets&.maximum(:position) || -1) + 1
  end

  # Human-friendly, per-account sequential ticket number (e.g. #42), kept
  # separate from the internal primary key `id`. Uses a Postgres advisory
  # transaction lock (rather than a DB sequence/trigger like
  # Conversation#display_id) so account creation/teardown doesn't need to
  # manage a per-account sequence object. Must run inside the save
  # transaction (see the `before_create` callback above) so the lock is held
  # until this ticket's row is actually committed.
  def set_display_id
    return if display_id.present? || account_id.blank?

    Ticket.connection.execute("SELECT pg_advisory_xact_lock(#{account_id.to_i}, 891273461)")
    self.display_id = (Ticket.where(account_id: account_id).maximum(:display_id) || 0) + 1
  end

  def reindex_column!(column)
    column.tickets.order(:position, :id).each_with_index do |ticket, index|
      ticket.update_column(:position, index) if ticket.position != index # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def normalize_compile_modules
    self.compile_modules = Array(compile_modules).map { |name| name.to_s.strip }.compact_blank.uniq
  end

  def compile_modules_within_limits
    if compile_modules.size > COMPILE_MODULES_MAX
      errors.add(:compile_modules, :too_long, count: COMPILE_MODULES_MAX)
    elsif compile_modules.any? { |name| name.length > COMPILE_MODULE_NAME_MAX }
      errors.add(:compile_modules, :too_long, count: COMPILE_MODULE_NAME_MAX)
    end
  end

  def ticket_column_belongs_to_account
    return if ticket_column.blank? || account.blank?

    errors.add(:ticket_column, :invalid) if ticket_column.team.account_id != account_id
  end

  # A ticket's Mesa (`team`) must be the same Mesa its Estagio
  # (`ticket_column`) belongs to - there's no such thing as a ticket sitting
  # in one Mesa's column while being "owned" by a different Mesa.
  def team_matches_ticket_column
    return if ticket_column.blank? || team.blank?

    errors.add(:team, :invalid) if ticket_column.team_id != team_id
  end

  # One entry carrying the ticket's opening state, rather than a separate event
  # per field the form happened to fill in.
  def log_created_activity
    return if skip_change_activities

    ticket_activities.create!(
      account_id: account_id, user: Current.user, activity_type: :created,
      meta: creation_meta
    )
  end

  def creation_meta
    {
      origin: origin.presence || 'manual',
      company_id: company_id, contact_id: contact_id,
      team_id: team_id, ticket_column_id: ticket_column_id,
      ticket_category_id: ticket_category_id, ticket_category_name: ticket_category&.name,
      priority: priority, assignee_id: assignee_id, parent_id: parent_id,
      phone_call: (true if phone_call)
    }.compact
  end

  def log_changes_activity
    return if skip_change_activities

    changes = saved_changes
    TRACKED_ATTRIBUTE_ACTIVITY_TYPES.each do |attribute, activity_type|
      next unless changes.key?(attribute)

      previous_value, new_value = changes[attribute]
      next if previous_value == new_value

      ticket_activities.create!(
        account_id: account_id,
        user: Current.user,
        activity_type: activity_type,
        previous_value: activity_value(attribute, previous_value),
        new_value: activity_value(attribute, new_value),
        meta: change_meta(attribute)
      )
    end
  end

  # Datas vao em ISO 8601 (o Historico formata na leitura) e a descricao e
  # cortada: o texto inteiro mora no ticket, e a auditoria so precisa mostrar o
  # que mudou sem despejar um documento na linha do tempo.
  def activity_value(attribute, value)
    return nil if value.nil?
    return value.iso8601 if value.respond_to?(:iso8601)
    return value.to_s.truncate(500) if %w[description resolution observation].include?(attribute)

    value.to_s
  end

  # O nivel do responsavel (2 a 5) vai na atividade, para o Historico dizer em
  # qual nivel a pessoa entrou ou saiu.
  def change_meta(attribute)
    level = attribute[/\Aassignee_(\d)_id\z/, 1]
    level ? { level: level.to_i } : {}
  end
end
