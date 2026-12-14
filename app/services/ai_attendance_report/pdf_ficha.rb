# A ficha de um atendimento dentro do PDF: cabecalho e um paragrafo por campo (a quebra
# de pagina e' automatica). Usa `printable` de quem inclui.
module AiAttendanceReport::PdfFicha
  # [campo da linha, rotulo] da ficha, na ordem. Campo vazio nao aparece.
  FICHA = [
    [:overview, 'Resumo'], [:subject, 'Motivo do contato'], [:details, 'Detalhes'], [:done, 'O que foi feito'],
    [:situation, 'Como está'], [:resolution, 'Resolução'], [:pending, 'Pendências'], [:handoff_reason, 'Motivo do repasse'],
    [:queue, 'Fila'], [:assignee, 'Atendente'], [:ticket, 'Chamado'], [:signal, 'Não entendeu']
  ].freeze

  private

  def ficha(pdf, row, color)
    pdf.start_new_page if pdf.cursor < 90
    pdf.move_down 10
    title = ["##{row[:display_id]}", row[:contact], row[:company], row[:headline]].compact.join(' · ')
    pdf.text printable(title), size: 10.5, style: :bold, color: color
    pdf.text printable(ficha_subtitle(row)), size: 7.5, color: AiAttendanceReport::PdfBuilder::GRAY
    pdf.move_down 3
    FICHA.each { |key, label| ficha_field(pdf, key, label, row[key]) }
    pdf.stroke_color AiAttendanceReport::PdfBuilder::LINE
    pdf.move_down 6
    pdf.stroke_horizontal_rule
  end

  def ficha_subtitle(row)
    [row[:started_at], row[:duration] && "Duração: #{row[:duration]}", row[:theme] && "Tema: #{row[:theme]}",
     "Mensagens do cliente: #{row[:customer_messages]}", "Respostas da IA: #{row[:replies]}",
     row[:priority] && "Prioridade: #{row[:priority]}"].compact.join('   |   ')
  end

  def ficha_field(pdf, key, label, value)
    return if value.blank?

    pdf.move_down 2
    heading = { text: "#{label}: ", styles: [:bold], color: AiAttendanceReport::PdfBuilder::NAVY }
    # A lista de passos comeca na linha de baixo do rotulo.
    text = key == :done ? "\n#{value}" : value
    pdf.formatted_text [heading, { text: printable(text) }], size: 8.5, leading: 1
  end
end
