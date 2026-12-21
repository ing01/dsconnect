module SortHandler
  extend ActiveSupport::Concern

  QUEUE_POSITION_SQL = 'COALESCE(conversations.priority, -1) = 3 DESC, conversations.queue_due_at ASC NULLS LAST, ' \
                       'conversations.created_at ASC, conversations.id ASC'.freeze

  class_methods do
    def sort_on_last_activity_at(sort_direction = :desc)
      order(last_activity_at: sort_direction)
    end

    def sort_on_created_at(sort_direction = :asc)
      order(created_at: sort_direction)
    end

    def sort_on_priority(sort_direction = :desc)
      order(generate_sql_query("priority #{sort_direction.to_s.upcase} NULLS LAST, last_activity_at DESC"))
    end

    def sort_on_priority_created_at(sort_direction = :desc)
      order(generate_sql_query("priority #{sort_direction.to_s.upcase} NULLS LAST, created_at ASC"))
    end

    def sort_on_waiting_since(sort_direction = :asc)
      order(generate_sql_query("(waiting_since IS NULL), waiting_since #{sort_direction.to_s.upcase}, created_at ASC"))
    end

    # Ordem da fila: urgentes primeiro e, no restante, o prazo que vence antes
    # (ver QueueAttendanceDeadline) - um Baixo perto de vencer passa na frente de
    # um Alto recem-chegado. Vale para a aba "Na fila", `Queues#claim_next` e o
    # `sortOnQueuePosition` do frontend.
    def sort_on_queue_position(_sort_direction = :asc)
      order(generate_sql_query(SortHandler::QUEUE_POSITION_SQL))
    end

    def last_messaged_conversations
      Message.except(:order).select(
        'DISTINCT ON (conversation_id) conversation_id, id, created_at, message_type'
      ).order('conversation_id, created_at DESC')
    end

    def sort_on_last_user_message_at
      order('grouped_conversations.message_type', 'grouped_conversations.created_at ASC')
    end

    private

    def generate_sql_query(query)
      Arel::Nodes::SqlLiteral.new(sanitize_sql_for_order(query))
    end
  end
end
