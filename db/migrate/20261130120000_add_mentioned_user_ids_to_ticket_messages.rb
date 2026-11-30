# As pessoas da equipe marcadas num comentario interno ou numa mensagem ao
# cliente (ver TicketMentions).
class AddMentionedUserIdsToTicketMessages < ActiveRecord::Migration[7.2]
  def change
    add_column :ticket_comments, :mentioned_user_ids, :bigint, array: true, default: [], null: false
    add_column :ticket_customer_communications, :mentioned_user_ids, :bigint, array: true, default: [], null: false
  end
end
