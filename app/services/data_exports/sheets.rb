# O catalogo das planilhas que a exportacao sabe montar: um tipo (`DataExport#kind`)
# -> uma classe em DataExports::Sheets, que devolve as abas.
module DataExports::Sheets
  BUILDERS = {
    'companies' => 'DataExports::Sheets::Companies',
    'contacts' => 'DataExports::Sheets::Contacts',
    'tickets' => 'DataExports::Sheets::Tickets',
    'conversations' => 'DataExports::Sheets::Conversations',
    'projects' => 'DataExports::Sheets::Projects',
    'team' => 'DataExports::Sheets::Team'
  }.freeze

  def self.for(data_export)
    BUILDERS.fetch(data_export.kind).constantize.new(account: data_export.account, filters: data_export.filters).sheets
  end
end
