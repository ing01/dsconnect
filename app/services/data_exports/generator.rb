require 'caxlsx'

# Monta o .xlsx de uma exportacao e o anexa ao pedido. Roda dentro do
# DataExports::GenerateJob; qualquer falha vira "falhou" no pedido, com a mensagem
# que a tela mostra - nunca fica "processando" pra sempre.
class DataExports::Generator
  # Teto de linhas por aba: acima disso o Excel fica lento demais pra abrir e o
  # processo pesado demais pra montar. A mensagem manda restringir o periodo.
  MAX_ROWS = 100_000
  # Uma celula do Excel guarda no maximo 32.767 caracteres; acima disso o arquivo
  # fica corrompido.
  CELL_LIMIT = 32_000
  XLSX_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'.freeze

  class TooManyRows < StandardError
    attr_reader :count

    def initialize(count)
      @count = count
      super("#{count} linhas")
    end
  end

  pattr_initialize :data_export

  # As mensagens de erro (que a tela mostra) saem no idioma da conta.
  def perform
    I18n.with_locale(data_export.account.locale.presence || I18n.default_locale) { generate }
  end

  private

  def generate
    data_export.update!(status: :processing, started_at: Time.current, error_message: nil)
    sheets = DataExports::Sheets.for(data_export)
    ensure_within_limit!(sheets)
    attach_file(sheets)
    data_export.mark_completed!(row_count: sheets.sum(&:count))
  rescue TooManyRows => e
    data_export.mark_failed!(I18n.t('errors.data_export.too_many', count: e.count, limit: MAX_ROWS))
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: data_export.account).capture_exception
    data_export.mark_failed!(I18n.t('errors.data_export.failed'))
  end

  def attach_file(sheets)
    data_export.file.attach(io: StringIO.new(render(sheets)), filename: data_export.filename, content_type: XLSX_TYPE)
  end

  def ensure_within_limit!(sheets)
    biggest = sheets.map(&:count).max.to_i
    raise TooManyRows, biggest if biggest > MAX_ROWS
  end

  def render(sheets)
    package = Axlsx::Package.new
    sheets.each { |sheet| add_sheet(package.workbook, sheet) }
    package.to_stream.read
  end

  def add_sheet(workbook, sheet)
    workbook.add_worksheet(name: sheet.name) do |worksheet|
      worksheet.add_row(sheet.headers, style: header_style(workbook))
      sheet.each_row { |row| add_row(worksheet, row) }
      worksheet.column_widths(*widths(sheet))
      freeze_header(worksheet)
      worksheet.auto_filter = "A1:#{Axlsx.col_ref(sheet.headers.size - 1)}1"
    end
  end

  # Texto sai SEMPRE como texto: sem isso o Excel le "=SOMA(...)" digitado por um
  # cliente como formula (e um nome de empresa nao pode executar nada ao abrir).
  def add_row(worksheet, row)
    values = row.map { |value| value.is_a?(String) ? value[0, CELL_LIMIT] : value }
    worksheet.add_row(values, types: values.map { |value| value.is_a?(String) ? :string : nil })
  end

  def freeze_header(worksheet)
    worksheet.sheet_view.pane do |pane|
      pane.state = :frozen
      pane.y_split = 1
      pane.top_left_cell = 'A2'
      pane.active_pane = :bottom_left
    end
  end

  def header_style(workbook)
    workbook.styles.add_style(b: true, bg_color: 'EEEEEE', border: { style: :thin, color: 'CCCCCC' })
  end

  def widths(sheet)
    sheet.headers.map { |label| label.to_s.length.clamp(10, 40) + 6 }
  end
end
