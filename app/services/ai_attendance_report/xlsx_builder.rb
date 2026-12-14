require 'caxlsx'

# A planilha dos "Atendimentos da IA", feita para ser editada: aba "Resumo" e aba
# "Conversas", com filtro, cabecalho fixo e duas colunas em branco para quem revisa.
class AiAttendanceReport::XlsxBuilder
  COLUMNS = AiAttendanceReport::Builder::COLUMNS
  REVIEW_HEADERS = ['Avaliação da revisão', 'Observação'].freeze
  WIDTHS = {
    display_id: 11, started_at: 17, contact: 24, company: 24, inbox: 20, outcome_label: 21, not_understood_label: 14,
    signal: 45, subject: 55, handoff_reason: 45, queue: 16, assignee: 20, replies: 10, resolution: 60,
    priority: 11, ticket: 34, status: 14, duration: 12, theme: 20, headline: 34, details: 60, done: 70,
    situation: 45, pending: 45, overview: 80, customer_messages: 12
  }.freeze

  MESSAGE_HEADERS = %w[Conversa Cliente Data Autor Mensagem].freeze
  # O Excel nao aceita mais que isso numa celula.
  CELL_LIMIT = 32_000

  pattr_initialize [:builder!, :include_messages]

  def render
    package = Axlsx::Package.new
    workbook = package.workbook
    styles = build_styles(workbook)
    summary_sheet(workbook, styles)
    conversations_sheet(workbook, styles)
    messages_sheet(workbook, styles) if include_messages
    package.to_stream.read
  end

  private

  def build_styles(workbook)
    border = { style: :thin, color: 'D9DEE7' }
    {
      title: workbook.styles.add_style(b: true, sz: 15, fg_color: '1F2A44'),
      header: workbook.styles.add_style(b: true, bg_color: '1F2A44', fg_color: 'FFFFFF', border: border,
                                        alignment: { vertical: :center, wrap_text: true }),
      cell: workbook.styles.add_style(border: border, alignment: { vertical: :top, wrap_text: true }),
      alert: workbook.styles.add_style(border: border, bg_color: 'FDE8E8', fg_color: '9B1C1C',
                                       alignment: { vertical: :top, wrap_text: true })
    }
  end

  def summary_sheet(workbook, styles)
    summary = builder.summary
    workbook.add_worksheet(name: 'Resumo') do |sheet|
      sheet.add_row(['Atendimentos da IA'], style: styles[:title])
      sheet.add_row(["Período: #{builder.period_label}"])
      sheet.add_row([])
      sheet.add_row(%w[Indicador Quantidade], style: styles[:header])
      summary_lines(summary).each { |line| sheet.add_row(line, style: styles[:cell]) }
      themes_block(sheet, styles)
      reasons_block(sheet, styles)
      sheet.column_widths(70, 14)
    end
  end

  def summary_lines(summary)
    [['Conversas atendidas pela IA', summary[:total]]] +
      AiAttendanceReport::Builder::OUTCOMES.map { |key, label| [label, summary[key]] } +
      [['Com sinal de que a IA não entendeu', summary[:not_understood]]]
  end

  def themes_block(sheet, styles)
    return if builder.themes.empty?

    sheet.add_row([])
    sheet.add_row(%w[Tema Quantidade], style: styles[:header])
    builder.themes.each { |line| sheet.add_row(line, style: styles[:cell]) }
  end

  def reasons_block(sheet, styles)
    reasons = builder.handoff_reasons(50)
    return if reasons.empty?

    sheet.add_row([])
    sheet.add_row(['Motivo do repasse', 'Quantidade'], style: styles[:header])
    reasons.each { |line| sheet.add_row(line, style: styles[:cell], escape_formulas: true) }
  end

  def conversations_sheet(workbook, styles)
    keys = COLUMNS.map(&:first)
    headers = COLUMNS.map(&:last) + REVIEW_HEADERS
    workbook.add_worksheet(name: 'Conversas') do |sheet|
      sheet.add_row(headers, style: styles[:header])
      builder.rows.each { |row| add_conversation(sheet, styles, row.values_at(*keys) + [nil, nil], row[:not_understood]) }
      sheet.auto_filter = "A1:#{Axlsx.col_ref(headers.size - 1)}#{sheet.rows.size}"
      freeze_header(sheet)
      sheet.column_widths(*(keys.map { |key| WIDTHS.fetch(key) } + [22, 40]))
    end
  end

  # Uma linha por mensagem: da para filtrar pela conversa.
  def messages_sheet(workbook, styles)
    workbook.add_worksheet(name: 'Mensagens') do |sheet|
      sheet.add_row(MESSAGE_HEADERS, style: styles[:header])
      builder.transcripts.each { |transcript| add_messages(sheet, styles, transcript) }
      sheet.auto_filter = "A1:E#{sheet.rows.size}"
      freeze_header(sheet)
      sheet.column_widths(11, 24, 17, 30, 110)
    end
  end

  def add_messages(sheet, styles, transcript)
    transcript[:messages].each do |message|
      body = AiAttendanceReport::Transcript.body(message).truncate(CELL_LIMIT)
      values = [transcript[:display_id], transcript[:contact], message[:created_at], AiAttendanceReport::Transcript.author(message), body]
      sheet.add_row(values, style: styles[:cell], escape_formulas: true)
    end
  end

  # `escape_formulas`: texto do cliente comecando com "=" nao pode virar formula.
  def add_conversation(sheet, styles, values, alert)
    style = Array.new(values.size, styles[:cell])
    style[COLUMNS.index { |key, _| key == :not_understood_label }] = styles[:alert] if alert
    sheet.add_row(values, style: style, escape_formulas: true)
  end

  def freeze_header(sheet)
    sheet.sheet_view.pane do |pane|
      pane.state = :frozen
      pane.y_split = 1
      pane.x_split = 1
      pane.top_left_cell = 'B2'
      pane.active_pane = :bottom_right
    end
  end
end
