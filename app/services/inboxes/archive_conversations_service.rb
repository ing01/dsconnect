# Excluir uma caixa de entrada nao pode apagar o historico. Antes da exclusao,
# as conversas (com mensagens, contatos da caixa e relatorios) vao para uma
# caixa de arquivo (canal API, sem envio externo) com o mesmo nome + "(arquivo)".
# Assim a caixa original pode ser apagada e o numero fica livre para reconfigurar.
class Inboxes::ArchiveConversationsService
  # Tabelas cujas linhas acompanham a conversa e apontam para a caixa.
  MOVED_TABLES = %w[
    conversations
    messages
    contact_inboxes
    reporting_events
    calls
    conversation_outcomes
    sla_events
  ].freeze

  def initialize(inbox)
    @inbox = inbox
  end

  # Retorna a caixa de arquivo, ou nil quando nao havia conversas para preservar.
  def perform
    return unless @inbox.conversations.exists?

    ActiveRecord::Base.transaction do
      archive = create_archive_inbox
      move_rows(archive)
      copy_members(archive)
      archive
    end
  end

  private

  def create_archive_inbox
    account = @inbox.account
    channel = Channel::Api.create!(account: account)
    account.inboxes.create!(
      name: "#{@inbox.name} (arquivo)",
      channel: channel,
      enable_auto_assignment: false,
      timezone: @inbox.timezone.presence || 'UTC'
    )
  end

  def move_rows(archive)
    connection = ActiveRecord::Base.connection
    MOVED_TABLES.each do |table|
      next unless connection.table_exists?(table) && connection.column_exists?(table, :inbox_id)

      connection.execute(
        "UPDATE #{connection.quote_table_name(table)} SET inbox_id = #{Integer(archive.id)} WHERE inbox_id = #{Integer(@inbox.id)}"
      )
    end
  end

  def copy_members(archive)
    @inbox.inbox_members.find_each do |member|
      archive.inbox_members.find_or_create_by!(user_id: member.user_id)
    end
  end
end
