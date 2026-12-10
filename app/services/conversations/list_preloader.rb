# Pre-carrega, para uma pagina da lista de conversas, o que o partial
# `_conversation.json.jbuilder` le de cada conversa:
# - a ultima mensagem (qualquer tipo) e a ultima que nao e' atividade, com
#   anexos e remetente;
# - quantas mensagens do cliente estao sem leitura (no maximo 10, como antes).
#
# Sem isso, cada conversa fazia umas 4 consultas a mais (e mais algumas do
# `push_event_data`), e a lista - a rota mais chamada do sistema - crescia em
# consultas junto com o numero de conversas.
#
# Grava o resultado em `conversation.list_preload`; quem nao passa por aqui
# (abrir uma conversa, eventos em tempo real) continua consultando como antes.
class Conversations::ListPreloader
  UNREAD_CAP = 10
  MESSAGE_PRELOADS = [{ attachments: [{ file_attachment: [:blob] }] }, :sender].freeze

  def initialize(conversations)
    @conversations = conversations.to_a
  end

  def perform
    return @conversations if @conversations.empty?

    last = last_messages(non_activity: false)
    last_real = last_messages(non_activity: true)
    # Sem `uniq`: quando as duas sao a mesma mensagem, sao dois objetos distintos
    # (um de cada consulta) e os dois precisam dos anexos carregados.
    preload_messages(last.values + last_real.values)
    unread = unread_counts

    @conversations.each { |conversation| attach(conversation, last, last_real, unread) }
  end

  private

  def attach(conversation, last, last_real, unread)
    [last[conversation.id], last_real[conversation.id]].compact.each do |message|
      message.association(:conversation).target = conversation
    end
    conversation.list_preload = {
      last_message: last[conversation.id],
      last_non_activity_message: last_real[conversation.id],
      unread_count: [unread[conversation.id].to_i, UNREAD_CAP].min
    }
  end

  def ids
    @ids ||= @conversations.map(&:id)
  end

  def account_id
    @conversations.first.account_id
  end

  def last_messages(non_activity:)
    scope = Message.unscoped.where(conversation_id: ids, account_id: account_id)
    scope = scope.where.not(message_type: :activity) if non_activity
    scope.select('DISTINCT ON (messages.conversation_id) messages.*')
         .order(Arel.sql('messages.conversation_id, messages.created_at DESC, messages.id DESC'))
         .index_by(&:conversation_id)
  end

  def preload_messages(messages)
    return if messages.empty?

    ActiveRecord::Associations::Preloader.new(records: messages, associations: MESSAGE_PRELOADS).call
  end

  # Mesma regra de `Conversation#unread_messages`: as mensagens do cliente depois
  # da ultima leitura do agente (ou todas, se ele nunca leu).
  def unread_counts
    Message.unscoped
           .joins('INNER JOIN conversations ON conversations.id = messages.conversation_id')
           .where(conversation_id: ids, account_id: account_id, message_type: :incoming)
           .where('conversations.agent_last_seen_at IS NULL OR messages.created_at > conversations.agent_last_seen_at')
           .group(:conversation_id)
           .count
  end
end
