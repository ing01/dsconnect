class ConversationFinder
  attr_reader :current_user, :current_account, :params

  DEFAULT_STATUS = 'open'.freeze
  SORT_OPTIONS = {
    'last_activity_at_asc' => %w[sort_on_last_activity_at asc],
    'last_activity_at_desc' => %w[sort_on_last_activity_at desc],
    'created_at_asc' => %w[sort_on_created_at asc],
    'created_at_desc' => %w[sort_on_created_at desc],
    'priority_asc' => %w[sort_on_priority asc],
    'priority_desc' => %w[sort_on_priority desc],
    'waiting_since_asc' => %w[sort_on_waiting_since asc],
    'waiting_since_desc' => %w[sort_on_waiting_since desc],
    'priority_desc_created_at_asc' => %w[sort_on_priority_created_at desc],
    'unread' => %w[sort_on_unread desc],

    # To be removed in v3.5.0
    'latest' => %w[sort_on_last_activity_at desc],
    'sort_on_created_at' => %w[sort_on_created_at asc],
    'sort_on_priority' => %w[sort_on_priority desc],
    'sort_on_waiting_since' => %w[sort_on_waiting_since asc]
  }.with_indifferent_access
  # assumptions
  # inbox_id if not given, take from all conversations, else specific to inbox
  # assignee_type if not given, take 'all'
  # conversation_status if not given, take 'open'

  # response of this class will be of type
  # {conversations: [array of conversations], count: {open: count, resolved: count}}

  # params
  # assignee_type, inbox_id, :status

  def initialize(current_user, params)
    @current_user = current_user
    @current_account = current_user.account
    @is_admin = current_account.account_users.find_by(user_id: current_user.id)&.administrator?
    @params = params
  end

  def perform
    set_up

    mine_count, unassigned_count, all_count, queue_count = set_count_for_all_conversations
    assigned_count = all_count - unassigned_count

    filter_by_assignee_type

    {
      conversations: conversations,
      count: {
        mine_count: mine_count,
        assigned_count: assigned_count,
        unassigned_count: unassigned_count,
        all_count: all_count,
        queue_count: queue_count
      }
    }
  end

  def perform_meta_only
    set_up

    mine_count, unassigned_count, all_count, queue_count = set_count_for_all_conversations
    assigned_count = all_count - unassigned_count

    {
      count: {
        mine_count: mine_count,
        assigned_count: assigned_count,
        unassigned_count: unassigned_count,
        all_count: all_count,
        queue_count: queue_count,
        **team_queue_counts
      }
    }
  end

  private

  def set_up
    set_inboxes
    set_team
    set_queue
    set_assignee_type

    find_all_conversations
    filter_by_status unless params[:q]
    filter_by_team
    filter_by_queue
    filter_by_labels
    filter_by_query
    filter_by_source_id
  end

  # Quantas estao na fila em cada time, para os numeros do menu lateral. So' quando
  # pedido (`by_team`), numa consulta com o mesmo criterio e permissao da contagem geral.
  def team_queue_counts
    return {} unless params[:by_team]

    { queue_count_by_team: @conversations.unscope(:order).queued.where.not(team_id: nil).group(:team_id).count }
  end

  def set_inboxes
    @inbox_ids = if params[:inbox_id]
                   @current_user.assigned_inboxes.where(id: params[:inbox_id])
                 else
                   @current_user.assigned_inboxes.pluck(:id)
                 end
  end

  def set_assignee_type
    @assignee_type = params[:assignee_type]
  end

  def set_team
    @team = current_account.teams.find(params[:team_id]) if params[:team_id]
  end

  def set_queue
    @queue = current_account.queues.find(params[:queue_id]) if params[:queue_id]
    # Varias filas de uma vez (filtro da lista de conversas). So as da conta:
    # id de outra conta vira lista vazia, e nao some o filtro.
    @queue_ids = current_account.queues.where(id: Array(params[:queue_ids])).pluck(:id) if params[:queue_ids].present?
  end

  def find_conversation_by_inbox
    @conversations = current_account.conversations

    return unless params[:inbox_id]

    @conversations = @conversations.where(inbox_id: @inbox_ids)
  end

  def find_all_conversations
    find_conversation_by_inbox
    # Apply permission-based filtering
    @conversations = Conversations::PermissionFilterService.new(
      @conversations,
      current_user,
      current_account
    ).perform
    filter_by_conversation_type if params[:conversation_type]
    @conversations
  end

  def filter_by_assignee_type
    case @assignee_type
    when 'me'
      @conversations = mine_conversations
    when 'unassigned'
      @conversations = @conversations.unassigned
    when 'assigned'
      @conversations = @conversations.assigned
    when 'queue'
      # Qualquer conversa numa Fila (`ServiceQueue`), nao uma especifica -
      # e' a aba "Na fila" da lista de conversas, nao a tela de UMA Fila.
      @conversations = @conversations.queued
    end
    @conversations
  end

  def filter_by_conversation_type
    case @params[:conversation_type]
    when 'mention'
      conversation_ids = current_account.mentions.where(user: current_user).pluck(:conversation_id)
      @conversations = @conversations.where(id: conversation_ids)
    when 'participating'
      participant_conversation_ids = ConversationParticipant.where(account_id: current_account.id, user_id: current_user.id).select(:conversation_id)
      @conversations = @conversations.where(id: participant_conversation_ids)
    when 'unattended'
      @conversations = @conversations.unattended
    end
    @conversations
  end

  def filter_by_query
    return unless params[:q]

    allowed_message_types = [Message.message_types[:incoming], Message.message_types[:outgoing]]
    @conversations = conversations.joins(:messages).where('messages.content ILIKE :search', search: "%#{params[:q]}%")
                                  .where(messages: { message_type: allowed_message_types }).includes(:messages)
                                  .where('messages.content ILIKE :search', search: "%#{params[:q]}%")
                                  .where(messages: { message_type: allowed_message_types })
  end

  # "Minhas": as atribuidas a mim e, na aba Pausadas, as que EU atendia quando a
  # pausa por inatividade tirou o atendente (a pausa guarda quem era em
  # `paused_assignee_id`).
  def mine_conversations(scope = @conversations)
    return scope.assigned_to(current_user) unless params[:status] == 'snoozed'

    scope.where(
      "conversations.assignee_id = :id OR (conversations.additional_attributes ->> 'paused_assignee_id') = :text_id",
      id: current_user.id, text_id: current_user.id.to_s
    )
  end

  # O contador "Minhas" precisa ter o MESMO criterio da lista: na aba Pausadas a
  # pausa tira o atendente (assignee_id fica vazio), entao contar so assignee_id
  # mostrava 0 com as conversas do agente listadas logo abaixo.
  def mine_count_sql
    mine = "assignee_id = #{current_user.id.to_i}"
    return mine unless params[:status] == 'snoozed'

    "#{mine} OR (additional_attributes ->> 'paused_assignee_id') = '#{current_user.id.to_i}'"
  end

  def filter_by_status
    return if params[:status] == 'all'

    status = params[:status] || DEFAULT_STATUS
    @conversations = if status.to_s == 'open'
                       @conversations.where(status: :open).or(held_by_attendant_agent)
                     else
                       @conversations.where(status: status)
                     end
  end

  # A conversa com o Agente de atendimento fica Pendente (para a fila nao
  # distribuir), mas a equipe a acompanha em Abertas, na fila de espera da IA.
  def held_by_attendant_agent
    @conversations.where(status: :pending, assignee_id: nil, assignee_agent_bot_id: AgentBot.attendant.select(:id))
  end

  def filter_by_team
    return unless @team

    @conversations = @conversations.where(team: @team)
  end

  def filter_by_queue
    @conversations = @conversations.where(queue: @queue) if @queue
    @conversations = @conversations.where(queue_id: @queue_ids) if @queue_ids
  end

  def filter_by_labels
    return unless params[:labels]

    @conversations = @conversations.tagged_with(params[:labels], any: true)
  end

  def filter_by_source_id
    return unless params[:source_id]

    @conversations = @conversations.joins(:contact_inbox)
    @conversations = @conversations.where(contact_inboxes: { source_id: params[:source_id] })
  end

  def set_count_for_all_conversations
    return legacy_count_for_all_conversations if @conversations.limit_value || @conversations.offset_value || @conversations.eager_loading?

    counts = @conversations.unscope(:order).pick(
      Arel.sql("COUNT(*) FILTER (WHERE #{mine_count_sql})"),
      Arel.sql('COUNT(*) FILTER (WHERE assignee_id IS NULL AND assignee_agent_bot_id IS NULL)'),
      Arel.sql('COUNT(*)'),
      Arel.sql('COUNT(*) FILTER (WHERE queue_id IS NOT NULL AND assignee_id IS NULL AND status <> 3)')
    )
    counts || [0, 0, 0, 0]
  end

  def legacy_count_for_all_conversations
    [
      mine_conversations.count,
      @conversations.unassigned.count,
      @conversations.count,
      @conversations.queued.count
    ]
  end

  def current_page
    params[:page] || 1
  end

  def conversations_base_query
    @conversations.includes(
      :taggings, :inbox, { assignee: { avatar_attachment: [:blob] } }, { contact: contact_preloads }, :team, :queue,
      :contact_inbox, { tickets: :team }
    )
  end

  # As empresas do contato saem em cada cartao da lista; sem pre-carregar eram
  # duas consultas a mais por conversa (company_ids e companies).
  def contact_preloads
    preloads = [{ avatar_attachment: [:blob] }]
    preloads << :companies if Contact.reflect_on_association(:companies)
    preloads
  end

  def conversations
    @conversations = conversations_base_query

    if @assignee_type == 'queue'
      # A aba "Na fila" sempre usa a ordem da fila (devolvidas primeiro,
      # depois prioridade/antiguidade) - nao depende do sort_by escolhido
      # pelo usuario, que vale pras outras abas.
      @conversations = @conversations.sort_on_queue_position
    else
      sort_by, sort_order = SORT_OPTIONS[params[:sort_by]] || SORT_OPTIONS['last_activity_at_desc']
      @conversations = @conversations.send(sort_by, sort_order)
    end

    if params[:updated_within].present?
      @conversations.where('conversations.updated_at > ?', Time.zone.now - params[:updated_within].to_i.seconds)
    else
      @conversations.page(current_page).per(ENV.fetch('CONVERSATION_RESULTS_PER_PAGE', '25').to_i)
    end
  end
end
ConversationFinder.prepend_mod_with('ConversationFinder')
