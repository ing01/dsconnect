require 'prawn'
require 'prawn/table'

# O PDF dos "Atendimentos da IA": capa com os indicadores, grafico do desfecho, motivos de
# repasse e uma secao por situacao, com o que interessa revisar em cada uma.
class AiAttendanceReport::PdfBuilder
  NAVY = '1F2A44'.freeze
  GRAY = '6B7280'.freeze
  LINE = 'E5E7EB'.freeze
  COLORS = { resolved: '15803D', handed_off: '1D4ED8', taken_over: 'B45309', with_ai: '6D28D9', no_request: '6B7280',
             not_understood: 'B91C1C' }.freeze

  CARD_LABELS = { resolved: 'Resolvidas pela IA', handed_off: 'Passadas ao suporte',
                  taken_over: 'Assumidas pela equipe', with_ai: 'Com a IA agora',
                  no_request: 'Sem solicitação' }.freeze

  # [titulo, filtro das linhas, cor, titulo da ultima coluna, texto da ultima coluna]
  SECTIONS = [
    ['A IA não entendeu', ->(row) { row[:not_understood] }, :not_understood, 'Sinal', ->(row) { row[:signal] }],
    ['Passadas ao suporte', ->(row) { row[:outcome] == :handed_off }, :handed_off, 'Motivo',
     ->(row) { [row[:handoff_reason] || 'Motivo não informado', row[:queue] && "Fila: #{row[:queue]}"].compact.join("\n") }],
    ['Resolvidas pela IA', ->(row) { row[:outcome] == :resolved }, :resolved, 'Resolução', ->(row) { row[:resolution] }],
    ['Assumidas pela equipe', ->(row) { row[:outcome] == :taken_over }, :taken_over, 'Atendente', ->(row) { row[:assignee] }],
    ['Com a IA agora', ->(row) { row[:outcome] == :with_ai }, :with_ai, 'Até aqui', ->(row) { row[:resolution] }],
    ['Sem solicitação (só cumprimento ou agradecimento)', ->(row) { row[:outcome] == :no_request }, :no_request,
     'Resposta da IA', ->(row) { row[:resolution] }]
  ].freeze

  # As fontes embutidas do PDF cobrem so' Windows-1252; emoji e afins derrubariam o arquivo.
  SUBSTITUTIONS = { '‘' => "'", '’' => "'", '“' => '"', '”' => '"', '–' => '-', '—' => '-', '…' => '...' }.freeze

  pattr_initialize [:builder!, :generated_by!, :include_messages]

  def render
    pdf = Prawn::Document.new(page_size: 'A4', page_layout: :landscape, margin: 30)
    header(pdf)
    cards(pdf)
    outcome_bar(pdf)
    reasons(pdf)
    sections(pdf)
    conversations(pdf) if include_messages
    pdf.number_pages('<page> / <total>', at: [pdf.bounds.right - 60, -12], size: 7, color: GRAY)
    pdf.render
  end

  private

  def summary
    @summary ||= builder.summary
  end

  def header(pdf)
    top = pdf.cursor
    pdf.fill_color NAVY
    pdf.fill_rounded_rectangle [0, top], pdf.bounds.width, 58, 8
    pdf.fill_color 'FFFFFF'
    pdf.text_box 'Atendimentos da IA', at: [18, top - 12], size: 20, style: :bold, width: 400
    pdf.text_box printable("Período: #{builder.period_label}"), at: [18, top - 38], size: 9, width: 400
    pdf.text_box printable("Gerado em #{builder.local_time(Time.current)} por #{generated_by}"),
                 at: [pdf.bounds.width - 338, top - 38], size: 9, width: 320, align: :right
    pdf.fill_color '000000'
    pdf.move_down 72
  end

  def cards(pdf)
    items = card_items
    width = (pdf.bounds.width - (8 * (items.size - 1))) / items.size
    top = pdf.cursor
    items.each_with_index { |item, index| card(pdf, [index * (width + 8), top], width, item) }
    pdf.fill_color '000000'
    pdf.move_down 80
  end

  def card_items
    [['Atendidas', summary[:total], NAVY]] +
      CARD_LABELS.map { |key, label| [label, summary[key], COLORS[key]] } +
      [['Não entendeu', summary[:not_understood], COLORS[:not_understood]]]
  end

  def card(pdf, origin, width, item)
    label, value, color = item
    left, top = origin
    pdf.stroke_color LINE
    pdf.stroke_rounded_rectangle origin, width, 64, 6
    pdf.fill_color color
    pdf.fill_rectangle [left, top - 10], 3, 44
    pdf.text_box value.to_s, at: [left + 12, top - 10], size: 22, style: :bold, width: width - 16
    pdf.fill_color GRAY
    pdf.text_box printable("#{label}\n#{percent(value)}"), at: [left + 12, top - 36], size: 7.5, width: width - 16, height: 26
  end

  def percent(value)
    return '' if summary[:total].zero?

    "#{(value * 100.0 / summary[:total]).round}% do total"
  end

  # Uma barra com a fatia de cada desfecho.
  def outcome_bar(pdf)
    return if summary[:total].zero?

    pdf.text 'Como terminaram', size: 11, style: :bold, color: NAVY
    pdf.move_down 6
    left = 0
    top = pdf.cursor
    AiAttendanceReport::Builder::OUTCOMES.each_key do |key|
      width = pdf.bounds.width * summary[key] / summary[:total].to_f
      next if width.zero?

      pdf.fill_color COLORS[key]
      pdf.fill_rectangle [left, top], width, 14
      left += width
    end
    pdf.fill_color '000000'
    pdf.move_down 28
  end

  def reasons(pdf)
    list = builder.handoff_reasons
    return if list.empty?

    pdf.text 'Principais motivos de repasse', size: 11, style: :bold, color: NAVY
    pdf.move_down 6
    rows = list.map { |reason, count| [cell(reason, 160), count.to_s] }
    pdf.table(rows, width: pdf.bounds.width, column_widths: { 1 => 50 },
                    cell_style: { size: 8, padding: [4, 6], borders: [:bottom], border_color: LINE }) do |table|
      table.column(1).align = :right
    end
  end

  def sections(pdf)
    rows = builder.rows
    return empty_notice(pdf) if rows.empty?

    SECTIONS.each do |title, filter, color, last_header, last_value|
      list = rows.select(&filter)
      next if list.empty?

      section_title(pdf, "#{title} (#{list.size})", COLORS[color])
      data = list.map { |row| table_row(row, last_value.call(row)) }
      section_table(pdf, [['Conversa', 'Início', 'Cliente', 'O que o cliente pediu', last_header]] + data, COLORS[color])
    end
  end

  # Anexo ao fim: cada conversa inteira, mensagem a mensagem.
  def conversations(pdf)
    list = builder.transcripts
    return if list.empty?

    pdf.start_new_page
    pdf.text 'Conversas completas', size: 16, style: :bold, color: NAVY
    list.each { |transcript| conversation(pdf, transcript) }
  end

  def conversation(pdf, transcript)
    pdf.start_new_page if pdf.cursor < 80
    pdf.move_down 14
    pdf.text printable("##{transcript[:display_id]} - #{transcript[:contact]}"), size: 11, style: :bold, color: NAVY
    pdf.stroke_color LINE
    pdf.stroke_horizontal_rule
    transcript[:messages].each { |message| chat_message(pdf, message) }
  end

  def chat_message(pdf, message)
    pdf.move_down 6
    author = AiAttendanceReport::Transcript.author(message)
    pdf.text printable("#{author} · #{message[:created_at]}"), size: 7.5, style: :bold, color: author_color(message)
    pdf.text printable(AiAttendanceReport::Transcript.body(message)), size: 8.5, leading: 1
  end

  def author_color(message)
    return COLORS[:taken_over] if message[:private]

    { 'ai' => COLORS[:handed_off], 'agent' => COLORS[:resolved] }.fetch(message[:role], GRAY)
  end

  def empty_notice(pdf)
    pdf.move_down 10
    pdf.text printable('Nenhum atendimento da IA neste período.'), size: 10, color: GRAY
  end

  def section_title(pdf, title, color)
    pdf.start_new_page if pdf.cursor < 120
    pdf.move_down 16
    pdf.text printable(title), size: 12, style: :bold, color: color
    pdf.move_down 6
  end

  def table_row(row, last)
    client = [row[:contact], row[:company]].compact.join("\n")
    ["##{row[:display_id]}", row[:started_at], cell(client, 70), cell(row[:subject], 220), cell(last, 300)]
  end

  def section_table(pdf, data, color)
    fixed = [48, 62, 120]
    free = pdf.bounds.width - fixed.sum
    pdf.table(data, header: true, column_widths: fixed + [free * 0.42, free * 0.58],
                    cell_style: { size: 7.5, padding: [4, 5], borders: [:bottom], border_color: LINE }) do |table|
      table.row(0).font_style = :bold
      table.row(0).text_color = color
      table.row(0).background_color = 'F3F4F6'
    end
  end

  # Corta o texto longo e quebra palavras que nao caberiam na celula (links, por exemplo).
  def cell(value, limit)
    printable(value.to_s).truncate(limit).gsub(/(\S{24})(?=\S)/) { "#{Regexp.last_match(1)} " }
  end

  def printable(text)
    text.to_s.gsub(/[‘’“”–—…]/, SUBSTITUTIONS)
        .encode('Windows-1252', invalid: :replace, undef: :replace, replace: '')
        .encode('UTF-8')
  end
end
