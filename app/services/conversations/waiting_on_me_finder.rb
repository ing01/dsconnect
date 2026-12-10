# Conversas ABERTAS, atribuidas a quem pergunta, em que o cliente escreveu e
# ainda nao houve resposta. Alimenta o aviso "!" das abas, do menu lateral e da
# aba do navegador.
#
# Antes o navegador buscava a lista de conversas inteira (umas 12 consultas por
# conversa) so' para acender esse aviso, varias vezes por minuto em cada tela
# aberta - era a rota que mais pesava no servidor. Aqui e' uma consulta so'.
#
# Mesma regra que o front usava na lista:
# - ha mensagem do cliente depois da ultima leitura (`agent_last_seen_at`);
# - a ultima mensagem que nao e' atividade e' do cliente, ou uma nota privada
#   (nota nao e' resposta);
# - essa ultima mensagem chegou depois da ultima vez que alguem viu a conversa.
class Conversations::WaitingOnMeFinder
  pattr_initialize [:account!, :user!]

  INCOMING = Message.message_types[:incoming]
  ACTIVITY = Message.message_types[:activity]

  # [{ id: display_id, last_message_at: segundos }]
  def perform
    rows.filter_map { |row| waiting_entry(*row) }
  end

  private

  def waiting_entry(display_id, agent_seen, assignee_seen, last_at, last_type, last_private) # rubocop:disable Metrics/ParameterLists
    return unless last_type == INCOMING || last_private == true

    arrived = last_at.to_i
    seen = [agent_seen, assignee_seen].compact.max.to_i
    return if seen.positive? && arrived <= seen

    { id: display_id, last_message_at: arrived }
  end

  def rows
    account.conversations.open.where(assignee_id: user.id)
           .joins(last_message_join)
           .where(unread_incoming_condition)
           .pluck(:display_id, :agent_last_seen_at, :assignee_last_seen_at,
                  Arel.sql('last_msg.created_at'), Arel.sql('last_msg.message_type'), Arel.sql('last_msg.private'))
  end

  def last_message_join
    <<~SQL.squish
      INNER JOIN LATERAL (
        SELECT m.created_at, m.message_type, m.private
        FROM messages m
        WHERE m.conversation_id = conversations.id
          AND m.account_id = conversations.account_id
          AND m.message_type <> #{ACTIVITY}
        ORDER BY m.created_at DESC, m.id DESC
        LIMIT 1
      ) last_msg ON TRUE
    SQL
  end

  def unread_incoming_condition
    <<~SQL.squish
      EXISTS (
        SELECT 1 FROM messages u
        WHERE u.conversation_id = conversations.id
          AND u.account_id = conversations.account_id
          AND u.message_type = #{INCOMING}
          AND (conversations.agent_last_seen_at IS NULL OR u.created_at > conversations.agent_last_seen_at)
      )
    SQL
  end
end
