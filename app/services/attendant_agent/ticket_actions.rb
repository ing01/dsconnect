# As acoes de chamado que vem na resposta do agente:
#   status "created" - o agente ja abriu o chamado pela API: o DSConnect so' liga ao chat.
#   status "pending" - o agente nao conseguiu abrir: o DSConnect abre com o que veio, na
#                      Mesa/Estagio configurados no bot, e liga ao chat.
# Se nao der para abrir (categoria que nao existe na Mesa, bot sem Mesa...), fica uma
# nota interna na conversa com os dados, para a pessoa abrir na mao.
class AttendantAgent::TicketActions
  PRIORITIES = %w[low medium high urgent].freeze
  # O agente manda a prioridade padrao da empresa (lida do DueRules) em portugues.
  PRIORITY_NAMES = { 'baixa' => 'low', 'media' => 'medium', 'alta' => 'high', 'urgente' => 'urgent' }.freeze
  # O numero de tela (ticketNumber) e' o que o agente usa; o id do banco tambem vale.
  NUMBER_KEYS = %w[ticketNumber ticket_number number display_id].freeze
  ID_KEYS = %w[ticketId ticket_id id].freeze

  pattr_initialize [:conversation!, :bot!]

  delegate :account, to: :conversation

  # O chamado deste atendimento: o aberto mais recente ligado a conversa.
  def self.current_ticket(conversation)
    conversation.tickets.open.reorder(created_at: :desc).first
  end

  def apply(action)
    case action[:status].to_s
    when 'created' then link(find_ticket(action))
    when 'pending' then open_ticket(ticket_data(action))
    end
  end

  private

  def find_ticket(action)
    sources = [action, ticket_data(action)]
    number = sources.flat_map { |source| source.values_at(*NUMBER_KEYS) }.find(&:present?)
    return account.tickets.find_by(display_id: number) if number

    id = sources.flat_map { |source| source.values_at(*ID_KEYS) }.find(&:present?)
    account.tickets.find_by(id: id) if id
  end

  def ticket_data(action)
    data = action[:ticket] || action[:data] || action[:payload] || action
    data.is_a?(Hash) ? data.with_indifferent_access : {}.with_indifferent_access
  end

  def link(ticket)
    return if ticket.blank?

    TicketConversation.find_or_create_by!(ticket: ticket, conversation: conversation) do |link|
      link.account_id = account.id
    end
  end

  def open_ticket(data)
    team = account.teams.find_by(id: bot.attendant_setting_id('ticket_team_id'))
    return note_failure(data, I18n.t('conversations.attendant_agent.no_team')) if team.blank?

    ticket = account.tickets.create!(ticket_attributes(team, data))
    link(ticket)
    ticket
  rescue ActiveRecord::RecordInvalid => e
    note_failure(data, e.record.errors.full_messages.to_sentence)
  end

  def ticket_attributes(team, data)
    contact = conversation.contact
    {
      team: team,
      ticket_column: column_of(team),
      title: (data[:title].presence || data[:subject].presence || default_title).to_s.truncate(255),
      description: description_of(data),
      priority: priority_of(data[:priority]),
      ticket_category: category_of(team, category_name(data)),
      contact: contact,
      company: conversation.customer_company,
      origin: 'attendant_agent'
    }
  end

  # No contrato do agente a Categoria do chamado vem em `kind` (duvida, erro...) e
  # `category` e' o modulo do sistema. Sem `kind`, vale o `category`.
  def category_name(data)
    data[:kind].presence || data[:categoryName].presence || data[:category_name].presence || data[:category]
  end

  # O modulo e a urgencia proposta nao tem campo proprio no chamado: vao no fim da descricao.
  def description_of(data)
    lines = [data[:description].presence || data[:summary].presence]
    lines << "#{I18n.t('conversations.attendant_agent.fields.module')}: #{data[:category]}" if data[:kind].present? && data[:category].present?
    urgency = data[:proposedUrgency]
    if urgency.is_a?(Hash) && urgency[:level].present?
      proposal = [urgency[:level], urgency[:reason].presence].compact.join(' - ')
      lines << "#{I18n.t('conversations.attendant_agent.fields.proposed_urgency')}: #{proposal}"
    end
    lines.compact.join("

").presence
  end

  def priority_of(value)
    name = AttendantAgent::Handoff.normalize(value)
    PRIORITIES.include?(name) ? name : PRIORITY_NAMES.fetch(name, 'medium')
  end

  def column_of(team)
    team.ticket_columns.find_by(id: bot.attendant_setting_id('ticket_column_id')) ||
      team.ticket_columns.order(:position, :id).first
  end

  def category_of(team, name)
    wanted = AttendantAgent::Handoff.normalize(name)
    return if wanted.blank?

    team.ticket_categories.detect { |category| AttendantAgent::Handoff.normalize(category.name) == wanted }
  end

  def default_title
    I18n.t('conversations.attendant_agent.ticket_title', name: conversation.contact&.name || "##{conversation.display_id}")
  end

  def note_failure(data, error)
    lines = [I18n.t('conversations.attendant_agent.ticket_failed', error: error)]
    title = data[:title].presence || data[:subject].presence
    lines << "#{I18n.t('conversations.attendant_agent.fields.title')}: #{title}" if title
    lines << "#{I18n.t('conversations.attendant_agent.fields.category')}: #{category_name(data)}" if category_name(data).present?
    lines << "#{I18n.t('conversations.attendant_agent.fields.description')}: #{description_of(data)}" if description_of(data)
    conversation.messages.create!(
      account_id: account.id, inbox_id: conversation.inbox_id, message_type: :outgoing,
      private: true, sender: bot, content: lines.join("\n")
    )
  end
end
