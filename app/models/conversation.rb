# == Schema Information
#
# Table name: conversations
#
#  id                     :integer          not null, primary key
#  additional_attributes  :jsonb
#  agent_last_seen_at     :datetime
#  assignee_last_seen_at  :datetime
#  cached_label_list      :text
#  contact_last_seen_at   :datetime
#  custom_attributes      :jsonb
#  first_reply_created_at :datetime
#  identifier             :string
#  last_activity_at       :datetime         not null
#  priority               :integer
#  snoozed_until          :datetime
#  status                 :integer          default("open"), not null
#  status_changed_at      :datetime
#  uuid                   :uuid             not null
#  waiting_since          :datetime
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  account_id             :integer          not null
#  assignee_agent_bot_id  :bigint
#  assignee_id            :integer
#  campaign_id            :bigint
#  contact_id             :bigint
#  contact_inbox_id       :bigint
#  display_id             :integer          not null
#  inbox_id               :integer          not null
#  queue_id               :bigint
#  requeued_at            :datetime
#  sla_policy_id          :bigint
#  team_id                :bigint
#
# Indexes
#
#  conv_acid_inbid_stat_asgnid_idx                    (account_id,inbox_id,status,assignee_id)
#  index_conversations_on_account_id                  (account_id)
#  index_conversations_on_account_id_and_display_id   (account_id,display_id) UNIQUE
#  index_conversations_on_assignee_id_and_account_id  (assignee_id,account_id)
#  index_conversations_on_campaign_id                 (campaign_id)
#  index_conversations_on_contact_id                  (contact_id)
#  index_conversations_on_contact_inbox_id            (contact_inbox_id)
#  index_conversations_on_created_at                  (created_at)
#  index_conversations_on_first_reply_created_at      (first_reply_created_at)
#  index_conversations_on_id_and_account_id           (account_id,id)
#  index_conversations_on_identifier_and_account_id   (identifier,account_id)
#  index_conversations_on_inbox_id                    (inbox_id)
#  index_conversations_on_priority                    (priority)
#  index_conversations_on_queue_id                    (queue_id)
#  index_conversations_on_requeued_at                 (requeued_at)
#  index_conversations_on_status_and_account_id       (status,account_id)
#  index_conversations_on_status_and_priority         (status,priority)
#  index_conversations_on_team_id                     (team_id)
#  index_conversations_on_uuid                        (uuid) UNIQUE
#  index_conversations_on_waiting_since               (waiting_since)
#

class Conversation < ApplicationRecord
  include Labelable
  include LlmFormattable
  include AssignmentHandler
  include AutoAssignmentHandler
  include ActivityMessageHandler
  include UrlHelper
  include SortHandler
  include PushDataHelper
  include ConversationMuteHelpers

  CONVERSATION_UPDATED_ADDITIONAL_ATTRIBUTE_KEYS = %w[conversation_language].freeze
  FILTERED_UNREAD_COUNT_ADDITIONAL_ATTRIBUTE_KEYS = %w[browser_language conversation_language mail_subject referer].freeze
  FILTERED_UNREAD_COUNT_UPDATE_KEYS = %w[
    cached_label_list campaign_id custom_attributes first_reply_created_at label_list last_activity_at priority snoozed_until waiting_since
  ].freeze
  private_constant :CONVERSATION_UPDATED_ADDITIONAL_ATTRIBUTE_KEYS, :FILTERED_UNREAD_COUNT_ADDITIONAL_ATTRIBUTE_KEYS,
                   :FILTERED_UNREAD_COUNT_UPDATE_KEYS

  validates :account_id, presence: true
  validates :inbox_id, presence: true
  validates :contact_id, presence: true
  before_validation :validate_additional_attributes
  before_validation :reset_agent_bot_when_assignee_present
  before_validation :route_to_inbox_default_queue, on: :create
  before_validation :route_to_default_queue_without_automation, on: :create
  validates :additional_attributes, jsonb_attributes_length: true
  validates :custom_attributes, jsonb_attributes_length: true
  validates :uuid, uniqueness: true
  validate :validate_referer_url

  enum status: { open: 0, resolved: 1, pending: 2, snoozed: 3 }
  enum priority: { low: 0, medium: 1, high: 2, urgent: 3 }

  scope :unassigned, -> { where(assignee_id: nil, assignee_agent_bot_id: nil) }
  scope :assigned, -> { where.not(assignee_id: nil).or(where.not(assignee_agent_bot_id: nil)) }
  scope :assigned_to, ->(agent) { where(assignee_id: agent.id) }
  # Qualquer Fila, nao uma especifica (isso e' `ConversationFinder#filter_by_queue`,
  # que recebe `queue_id` e so serve para a tela de UMA Fila por vez). Só as
  # ainda sem dono - uma vez atribuida ela sai da fila, `queue_id` so fica
  # gravado como historico de qual fila ela veio.
  # Conversa Pausada (status snoozed, inclusive pausa por inatividade) nao esta
  # esperando atendente, entao nao conta como "na fila".
  scope :queued, -> { where.not(queue_id: nil).where(assignee_id: nil).where.not(status: :snoozed) }
  scope :sort_on_unread, lambda { |_direction|
    order(unread_messages_count_arel.desc).sort_on_last_activity_at('desc')
  }
  scope :unattended, -> { where(first_reply_created_at: nil).or(where.not(waiting_since: nil)) }
  scope :resolvable_not_waiting, lambda { |auto_resolve_after|
    return none if auto_resolve_after.to_i.zero?

    open.where('last_activity_at < ? AND waiting_since IS NULL', Time.now.utc - auto_resolve_after.minutes)
  }
  scope :resolvable_all, lambda { |auto_resolve_after|
    return none if auto_resolve_after.to_i.zero?

    open.where('last_activity_at < ?', Time.now.utc - auto_resolve_after.minutes)
  }

  scope :last_user_message_at, lambda {
    joins(
      "INNER JOIN (#{last_messaged_conversations.to_sql}) AS grouped_conversations
      ON grouped_conversations.conversation_id = conversations.id"
    ).sort_on_last_user_message_at
  }

  belongs_to :account
  belongs_to :inbox
  belongs_to :assignee, class_name: 'User', optional: true, inverse_of: :assigned_conversations
  belongs_to :assignee_agent_bot, class_name: 'AgentBot', optional: true
  belongs_to :contact
  belongs_to :contact_inbox
  belongs_to :team, optional: true
  belongs_to :queue, class_name: 'ServiceQueue', optional: true
  belongs_to :campaign, optional: true

  has_many :mentions, dependent: :destroy_async
  has_many :messages, dependent: :destroy_async, autosave: true
  has_one :csat_survey_response, dependent: :destroy_async
  has_one :conversation_flow_state, dependent: :destroy
  has_many :conversation_participants, dependent: :destroy_async
  # O inverso de Ticket#conversations. Uma conversa pode estar vinculada a mais
  # de um ticket, e e por aqui que uma resposta no Chat encontra os tickets cujo
  # SLA de atendimento ela cumpre (TicketSlaListener).
  has_many :ticket_conversations, dependent: :destroy_async
  has_many :tickets, through: :ticket_conversations
  has_many :notifications, as: :primary_actor, dependent: :destroy_async
  has_many :attachments, through: :messages
  has_many :reporting_events, dependent: :destroy_async
  has_many :automation_rule_pending_executions, dependent: :delete_all
  # Historico de execucoes da triagem por etapas (AutomationRules::Flow) sobre
  # esta conversa - onde parou, o que decidiu, e o erro de cada tentativa.
  has_many :automation_flow_runs, dependent: :delete_all

  before_save :sync_queue_with_team, if: :will_save_change_to_team_id?
  before_save :apply_queue_defaults
  before_save :ensure_snooze_until_reset
  before_save :clear_cancelled_flag
  before_save :set_status_changed_at
  before_save :set_requeued_at
  before_save :release_assignee_over_limit_on_reopen
  # DIAGNOSTICO TEMPORARIO (remover depois de achar a causa): registra de onde
  # vem toda mudanca de assignee_id, pra pegar em flagrante um caminho que
  # ainda nao apareceu em nenhum log (Rails/Sidekiq) investigado ate agora.
  before_save :log_assignee_change_source_temp, if: :will_save_change_to_assignee_id?
  before_create :determine_conversation_status
  before_create :ensure_waiting_since
  include QueueAttendanceDeadline
  include ConversationTicketDeletionTrail

  after_update_commit :execute_after_update_commit_callbacks
  after_create_commit :notify_conversation_creation
  after_create_commit :load_attributes_created_by_db_triggers
  before_destroy :set_unread_count_deletion_data
  after_destroy_commit :notify_conversation_deletion

  delegate :auto_resolve_after, to: :account

  def can_reply?
    Conversations::MessageWindowService.new(self).can_reply?
  end

  def language
    additional_attributes&.dig('conversation_language')
  end

  # Be aware: The precision of created_at and last_activity_at may differ from Ruby's Time precision.
  # Our DB column (see schema) stores timestamps with second-level precision (no microseconds), so
  # if you assign a Ruby Time with microseconds, the DB will truncate it. This may cause subtle differences
  # if you compare or copy these values in Ruby, also in our specs
  # So in specs rely on to be_with(1.second) instead of to eq()
  # TODO: Migrate to use a timestamp with microsecond precision
  def last_activity_at
    self[:last_activity_at] || created_at
  end

  def last_incoming_message
    messages.where(account_id: account_id)&.incoming&.last
  end

  # "Cancelar conversa": resolvida em silencio, sem mensagem de encerramento
  # nem pesquisa de satisfacao pro cliente. Marca em additional_attributes.
  def cancelled?
    additional_attributes.is_a?(Hash) && additional_attributes['cancelled'].present?
  end

  def toggle_status
    # FIXME: implement state machine with aasm
    self.status = open? ? :resolved : :open
    self.status = :open if pending? || snoozed?
    save
  end

  def toggle_priority(priority = nil)
    self.priority = priority.presence
    save
  end

  def bot_handoff!(dispatch_event: true)
    update(waiting_since: Time.current) if waiting_since.blank?
    self.assignee_agent_bot = nil
    open!
    dispatch_bot_handoff_event if dispatch_event
  end

  def dispatch_bot_handoff_event
    dispatcher_dispatch(CONVERSATION_BOT_HANDOFF)
  end

  def unread_messages
    agent_last_seen_at.present? ? messages.created_since(agent_last_seen_at) : messages
  end

  def assignee_unread_messages
    assignee_last_seen_at.present? ? messages.created_since(assignee_last_seen_at) : messages
  end

  def unread_incoming_messages
    unread_messages.where(account_id: account_id).incoming.last(10)
  end

  # Dados da lista ja carregados para a pagina toda (Conversations::ListPreloader).
  attr_accessor :list_preload

  def unread_incoming_count
    list_preload ? list_preload[:unread_count] : unread_incoming_messages.count
  end

  def cached_label_list_array
    (cached_label_list || '').split(',').map(&:strip)
  end

  def notifiable_assignee_change?
    return false unless saved_change_to_assignee_id?
    return false if assignee_id.blank?
    return false if self_assign?(assignee_id)

    true
  end

  # Virtual attribute till we switch completely to polymorphic assignee
  def assignee_type
    return 'AgentBot' if assignee_agent_bot_id.present?
    return 'User' if assignee_id.present?

    nil
  end

  def assigned_entity
    assignee_agent_bot || assignee
  end

  def tweet?
    inbox.inbox_type == 'Twitter' && additional_attributes['type'] == 'tweet'
  end

  def self.unread_messages_count_arel
    messages = Message.arel_table
    conversations = arel_table
    unread_messages = messages
                      .project(messages[:id].count)
                      .where(unread_messages_condition(messages, conversations))

    Arel::Nodes::Grouping.new(unread_messages.ast)
  end

  def self.unread_messages_condition(messages, conversations)
    messages[:conversation_id].eq(conversations[:id])
                              .and(messages[:account_id].eq(conversations[:account_id]))
                              .and(messages[:message_type].eq(Message.message_types[:incoming]))
                              .and(
                                conversations[:agent_last_seen_at].eq(nil)
                                  .or(messages[:created_at].gt(conversations[:agent_last_seen_at]))
                              )
  end

  def recent_messages
    messages.chat.last(5)
  end

  def csat_survey_link
    "#{ENV.fetch('FRONTEND_URL', nil)}/survey/responses/#{uuid}"
  end

  def dispatch_conversation_updated_event(previous_changes = nil)
    dispatcher_dispatch(CONVERSATION_UPDATED, previous_changes)
  end

  # O agente ja tem, NESTA caixa, o maximo de conversas abertas da "Excecao da
  # distribuicao" (Colaboradores/Automacao) - sem contar esta conversa. Mesmo
  # limite e mesmo escopo que o rodizio e a fila usam para nao entregar
  # conversa nova a quem ja esta cheio.
  # A Fila padrao da caixa, se ativa. E' a escolha mais especifica que existe
  # para a conversa: toda etapa de automacao que encaminha para humanos sem uma
  # Fila PROPRIA usa esta antes da Fila geral da conta - senao a conversa nascia
  # na fila da caixa e a automacao a jogava na geral (relato da Ingrid,
  # 2026-11-26: "ta indo tudo pra suporte").
  def inbox_default_queue
    default_queue = inbox&.default_queue
    default_queue if default_queue&.active?
  end

  # A Fila padrao da EMPRESA do contato, se ativa (pedido da Ingrid,
  # 2026-12-01): a configuracao do cliente vale mais que a da caixa.
  def company_default_queue
    default_queue = routing_company&.default_queue
    default_queue if default_queue&.active?
  end

  # A Fila que vale quando ninguem escolheu outra: a da Empresa do cliente,
  # senao a da caixa. Uma Fila escolhida na propria etapa do fluxo continua
  # vencendo as duas - isso fica com quem chama.
  def routing_default_queue
    company_default_queue || inbox_default_queue
  end

  # A empresa do cliente: a identificada pela triagem, senao a do contato.
  def customer_company
    routing_company
  end

  def assignee_at_open_chats_limit?(user_id)
    limit = distribution_max_open_chats
    return false unless limit.positive?

    account.open_chats_count_for(user_id, except_id: id) >= limit
  end

  private

  # Pausar libera a vaga do agente (so' conversa ABERTA conta no limite), entao
  # enquanto o chat esta pausado ele pode receber outro. Se o cliente do pausado
  # volta e o agente ja esta no limite, devolver o chat a ele estoura o limite
  # (relato da Ingrid, 2026-11-25: 3 de limite, terminou com 4 e depois 6).
  # Nesse caso a conversa sai dele e volta para a distribuicao (fila ou rodizio).
  # So' na reabertura automatica (cliente respondeu / prazo do adiamento venceu):
  # quem reabre na mao (`Current.user`) esta escolhendo assumir.
  #
  # Mesma coisa quando o agente NAO esta online: o "Adiar" manual mantem o agente
  # na conversa, e a resposta do cliente a reabria com ele mesmo offline - e
  # offline ele nem consegue responder (relato da Ingrid, 2026-11-26: conversa
  # #1144 voltou para o Joao Lucas fora do expediente, cliente esperando 1h).
  def release_assignee_over_limit_on_reopen
    return unless will_save_change_to_status? && status_in_database == 'snoozed' && open?
    return if Current.user.present? || assignee_id.blank?
    return unless !assignee_online_for_distribution? || assignee_at_open_chats_limit?(assignee_id)

    self.assignee_id = nil
    @released_over_limit = true
  end

  # O mesmo criterio de "online" do rodizio (AutoAssignment::AgentAssignmentService):
  # conectado agora (ou com "ficar offline automaticamente" desligado) e com o
  # status Online - Ocupado e Offline nao recebem conversa de volta.
  def assignee_online_for_distribution?
    ::OnlineStatusTracker.get_available_users(account_id)[assignee_id.to_s] == 'online'
  end

  def execute_after_update_commit_callbacks
    handle_resolved_status_change
    notify_status_change
    create_activity
    invalidate_filtered_unread_count_conversation
    notify_conversation_updation
    trigger_queue_auto_assignment
    send_inbox_resolve_message
  end

  # Mensagem de encerramento da caixa de entrada (Portal e WhatsApp), enviada
  # quando um atendente clica em Resolver. Resolver por sistema (inatividade,
  # automacao) nao tem `Current.user` e nao envia.
  def send_inbox_resolve_message
    return unless saved_change_to_status? && resolved? && Current.user.present?
    return if cancelled?

    content = inbox.inactivity_config['resolve_message']
    return if content.blank? || !inbox.inactivity_supported? || !can_reply?

    messages.create!(
      account_id: account_id, inbox_id: inbox_id, message_type: :outgoing, content: content,
      content_attributes: { Queues::InactivityService::NOTICE_KEY => 'resolve' }
    )
  end

  # A marca de cancelada so vale enquanto a conversa esta resolvida.
  def clear_cancelled_flag
    return unless will_save_change_to_status? && !resolved? && cancelled?

    self.additional_attributes = additional_attributes.except('cancelled', 'cancelled_reason')
  end

  def trigger_queue_auto_assignment
    released = @released_over_limit
    @released_over_limit = false
    return unless queue_id.present? && assignee_id.blank?
    # Conversa de fila que voltou da pausa e saiu de um agente no limite: o
    # rodizio da caixa nunca pega conversa com fila, entao quem redistribui e' a fila.
    return unless saved_change_to_queue_id? || released

    ::Queues::AutoAssignJob.perform_later(self)
  end

  def handle_resolved_status_change
    # When conversation is resolved, clear waiting_since/requeued_at using update_columns to avoid callbacks
    return unless saved_change_to_status? && status == 'resolved'

    # rubocop:disable Rails/SkipsModelValidations
    update_columns(waiting_since: nil, requeued_at: nil)
    # rubocop:enable Rails/SkipsModelValidations
  end

  def ensure_snooze_until_reset
    self.snoozed_until = nil unless snoozed?
  end

  def set_status_changed_at
    self.status_changed_at = Time.current if new_record? || status_changed?
  end

  # Marca o momento em que um atendente devolve a conversa pra fila
  # (desatribui uma conversa que ja tinha dono, com fila atribuida) - usado
  # pra furar a fila (ver `SortHandler#sort_on_queue_position`). Some de novo
  # assim que a conversa ganha um novo assignee.
  def set_requeued_at
    return unless assignee_id_changed?

    if assignee_id.blank? && assignee_id_was.present? && queue_id.present?
      self.requeued_at = Time.current
    elsif assignee_id.present?
      self.requeued_at = nil
    end
  end

  def ensure_waiting_since
    self.waiting_since = created_at
  end

  def validate_additional_attributes
    self.additional_attributes = {} unless additional_attributes.is_a?(Hash)
  end

  def reset_agent_bot_when_assignee_present
    return if assignee_id.blank?

    # Pendente e o estado de "com o bot". Uma pessoa foi posta na conversa e o bot
    # sai, entao ela passa a Aberta - senao sumia de Abertas e de Na fila, com
    # responsavel e sem ninguem ver (ex.: atribuida a mao enquanto o Agente de
    # atendimento conversava).
    # So na atribuicao depois de criada: quem cria ja Pendente e com responsavel
    # (ex.: campanha) escolheu esse estado.
    self.status = :open if persisted? && pending? && assignee_id_changed?
    self.assignee_agent_bot_id = nil
  end

  def determine_conversation_status
    self.status = :resolved and return if contact.blocked?

    return handle_campaign_status if campaign.present?

    set_active_bot_conversation if inbox.active_bot?
  end

  def handle_campaign_status
    set_active_bot_conversation if campaign.sender_id.nil? && inbox.active_bot?
  end

  def set_active_bot_conversation
    # TODO: make this an inbox config instead of assuming bot conversations should start as pending
    self.status = :pending
    return unless inbox.agent_bot_inbox&.active? && assignee_id.blank?

    self.assignee_agent_bot = inbox.agent_bot
  end

  def notify_conversation_creation
    dispatcher_dispatch(CONVERSATION_CREATED)
  end

  def notify_conversation_deletion
    return if @unread_count_deletion_data.blank?

    Rails.configuration.dispatcher.dispatch(CONVERSATION_DELETED, Time.zone.now, conversation_data: @unread_count_deletion_data)
  end

  def notify_conversation_updation
    return unless previous_changes.keys.present? && allowed_keys?

    dispatch_conversation_updated_event(previous_changes)
  end

  def list_of_keys
    %w[team_id queue_id assignee_id assignee_agent_bot_id status snoozed_until custom_attributes label_list waiting_since
       first_reply_created_at priority requeued_at queue_due_at]
  end

  # Caixa com Fila padrao: a conversa ja nasce nela e no Time da Fila, com ou sem
  # automacao (e uma escolha explicita da caixa, ao contrario da Fila geral da conta).
  # A Empresa de quem chama: a que o fluxo desta conversa identificou (o
  # contato pode trabalhar em mais de uma, e a triagem pergunta qual), senao a
  # Empresa principal do contato.
  def routing_company
    identified_id = automation_flow_runs.order(id: :desc).limit(5)
                                        .filter_map { |run| run.read_variable('empresa.id') }.first
    identified = account.companies.find_by(id: identified_id) if identified_id.present?
    identified || contact&.try(:company)
  end

  # A Fila padrao da Empresa do cliente vem antes da caixa.
  def route_to_inbox_default_queue
    return if queue_id.present? || assignee_id.present?
    # Caixa com Agente de atendimento: enquanto ele atende, so' a fila de espera dele
    # (se configurada); a fila de atendimento vem no handoff (AttendantAgent::Handoff).
    return route_to_attendant_holding_queue if AttendantAgent::Holding.takes_new?(self)

    default_queue = routing_default_queue
    return if default_queue.blank?

    self.queue_id = default_queue.id
    self.team_id ||= default_queue.team_id
  end

  def route_to_attendant_holding_queue
    bot = AttendantAgent::Holding.inbox_bot(inbox)
    assign_attributes(AttendantAgent::Holding.holding_attributes(bot).compact)
    # O bot tem que constar ja aqui: a fila de espera traz o time, e trocar o time
    # (`ensure_assignee_is_from_team`, before_save) escolhe um agente por rodizio quando a
    # conversa ainda nao tem bot - o bot so entrava depois (`set_active_bot_conversation`,
    # before_create), e a conversa nascia com agente, pendente e invisivel nas abas.
    self.assignee_agent_bot = bot
  end

  # Sem nenhuma automacao ativa ninguem encaminha a conversa para a Fila, e ela
  # ficava solta em "Todos" misturada com as ja atendidas. Com automacao ativa,
  # quem decide a Fila e' o proprio fluxo (handoff).
  def route_to_default_queue_without_automation
    return if queue_id.present? || assignee_id.present?
    return if AttendantAgent::Holding.takes_new?(self)

    default_queue_id = account.helpdesk_default_queue_id
    return if default_queue_id.blank? || account.automation_rules.active.exists?

    self.queue_id = default_queue_id
  end

  # A Fila pertence a um Time. Trocar so' o Time (menu da conversa, automacao, macro)
  # deixava a conversa na Fila antiga, e o Painel de Conversas e a aba "Na fila" a
  # contavam la. Ela passa para a Fila do Time novo quando ele tem exatamente uma
  # ativa; sem nenhuma ou com varias, nao ha como escolher e a Fila fica como esta.
  # Quem muda a Fila junto com o Time ja decidiu, e vale a escolha.
  def sync_queue_with_team
    return unless queue_follows_team?

    team_queue_ids = account.queues.active.where(team_id: team_id).limit(2).ids
    self.queue_id = team_queue_ids.first if team_queue_ids.one?
  end

  # So' a conversa que ja esta numa Fila de outro Time, e so' quando a Fila nao veio
  # escolhida junto.
  def queue_follows_team?
    return false if new_record? || team_id.blank? || queue_id.blank?

    !will_save_change_to_queue_id? && queue&.team_id != team_id
  end

  def apply_queue_defaults
    return unless queue_id.present? && queue_id_changed?

    queue&.apply_defaults_to(self)
  end

  # DIAGNOSTICO TEMPORARIO - ver comentario junto do `before_save` que chama isto.
  def log_assignee_change_source_temp
    app_frames = caller.select { |line| line.include?('/app/') || line.include?('/enterprise/') }.first(12)
    Rails.logger.warn(
      "[DIAG-ASSIGNEE] conversation=#{id || 'new'} change=#{assignee_id_change.inspect} " \
      "current_user=#{Current.user&.id.inspect} caller=\n  #{app_frames.join("\n  ")}"
    )
  end

  def allowed_keys?
    previous_changes.keys.intersect?(list_of_keys) ||
      additional_attributes_changed?(CONVERSATION_UPDATED_ADDITIONAL_ATTRIBUTE_KEYS)
  end

  def invalidate_filtered_unread_count_conversation
    return unless filtered_unread_count_update?

    ::Conversations::UnreadCounts::FilteredCountInvalidator.new(account).conversation_changed!
  end

  def filtered_unread_count_update?
    previous_changes.keys.intersect?(FILTERED_UNREAD_COUNT_UPDATE_KEYS) ||
      additional_attributes_changed?(FILTERED_UNREAD_COUNT_ADDITIONAL_ATTRIBUTE_KEYS)
  end

  def additional_attributes_changed?(keys)
    Array(previous_changes['additional_attributes']).compact.any? { |attributes| attributes.keys.intersect?(keys) }
  end

  def load_attributes_created_by_db_triggers
    # Display id is set via a trigger in the database
    # So we need to specifically fetch it after the record is created
    # We can't use reload because it will clear the previous changes, which we need for the dispatcher
    obj_from_db = self.class.find(id)
    self[:display_id] = obj_from_db[:display_id]
    self[:uuid] = obj_from_db[:uuid]
  end

  def notify_status_change
    {
      CONVERSATION_OPENED => -> { saved_change_to_status? && open? },
      CONVERSATION_RESOLVED => -> { saved_change_to_status? && resolved? },
      CONVERSATION_STATUS_CHANGED => -> { saved_change_to_status? },
      CONVERSATION_READ => -> { saved_change_to_contact_last_seen_at? },
      CONVERSATION_CONTACT_CHANGED => -> { saved_change_to_contact_id? }
    }.each do |event, condition|
      condition.call && dispatcher_dispatch(event, status_change)
    end
  end

  def dispatcher_dispatch(event_name, changed_attributes = nil)
    Rails.configuration.dispatcher.dispatch(event_name, Time.zone.now, conversation: self, notifiable_assignee_change: notifiable_assignee_change?,
                                                                       changed_attributes: changed_attributes,
                                                                       performed_by: Current.executed_by)
  end

  def set_unread_count_deletion_data
    @unread_count_deletion_data = {
      id: id,
      account_id: account_id,
      inbox_id: inbox_id,
      assignee_id: assignee_id,
      team_id: team_id,
      cached_label_list: cached_label_list
    }
  end

  def conversation_status_changed_to_open?
    return false unless open?
    # saved_change_to_status? method only works in case of update
    return true if previous_changes.key?(:id) || saved_change_to_status?
  end

  def create_label_change(user_name)
    return unless user_name

    previous_labels, current_labels = previous_changes[:label_list]
    return unless (previous_labels.is_a? Array) && (current_labels.is_a? Array)

    create_label_added(user_name, current_labels - previous_labels)
    create_label_removed(user_name, previous_labels - current_labels)
  end

  def validate_referer_url
    return unless additional_attributes['referer']

    self['additional_attributes']['referer'] = nil unless url_valid?(additional_attributes['referer'])
  end

  # creating db triggers
  trigger.before(:insert).for_each(:row) do
    "NEW.display_id := nextval('conv_dpid_seq_' || NEW.account_id);"
  end
end

Conversation.include_mod_with('Audit::Conversation')
Conversation.include_mod_with('Concerns::Conversation')
Conversation.prepend_mod_with('Conversation')
