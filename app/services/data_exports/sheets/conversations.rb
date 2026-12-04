# Conversas (atendimentos): uma linha por conversa, sem o texto das mensagens -
# volume e dado pessoal. So' a quantidade de mensagens.
class DataExports::Sheets::Conversations < DataExports::Sheets::Base
  HEADERS = ['Nº', 'Caixa de entrada', 'Canal', 'Contato', 'E-mail do contato', 'Telefone do contato', 'Empresa', 'Status',
             'Prioridade', 'Fila', 'Mesa', 'Atendente', 'Etiquetas', 'Qtde de mensagens', 'Tickets vinculados', 'Criada em',
             'Primeira resposta', 'Última atividade'].freeze
  STATUSES = { 'open' => 'Aberta', 'resolved' => 'Resolvida', 'pending' => 'Pendente', 'snoozed' => 'Adiada' }.freeze
  PRIORITIES = { 'low' => 'Baixa', 'medium' => 'Média', 'high' => 'Alta', 'urgent' => 'Urgente' }.freeze
  INCLUDES = [:inbox, :assignee, :team, :queue, :tickets, { contact: :company }].freeze

  def sheets
    scope = period(account.conversations)
    scope = scope.where(status: filters['status']) if filters['status'].present?
    scope = scope.where(inbox_id: filters['inbox_id']) if filters['inbox_id'].present?

    [sheet(name: 'Conversas', headers: HEADERS, scope: scope, includes: INCLUDES) do |batch|
      messages = message_counts(batch)
      batch.map { |conversation| row(conversation, messages[conversation.id].to_i) }
    end]
  end

  private

  # `unscope(:order)`: Message tem ORDER BY created_at padrao, que o Postgres recusa junto do GROUP BY.
  def message_counts(batch)
    Message.unscope(:order).where(conversation_id: batch.map(&:id)).group(:conversation_id).count
  end

  def row(conversation, messages_count)
    contact = conversation.contact
    [conversation.display_id, conversation.inbox&.name, conversation.inbox&.channel_type.to_s.demodulize.presence,
     contact&.name, contact&.email, contact&.phone_number, contact&.company&.name, STATUSES[conversation.status.to_s],
     PRIORITIES[conversation.priority.to_s], conversation.queue&.name, conversation.team&.name,
     conversation.assignee&.name, conversation.cached_label_list.presence, messages_count,
     conversation.tickets.map { |ticket| "##{ticket.display_id}" }.join('; ').presence, local_time(conversation.created_at),
     local_time(conversation.first_reply_created_at), local_time(conversation.last_activity_at)]
  end
end
