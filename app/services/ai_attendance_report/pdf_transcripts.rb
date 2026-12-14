# As conversas completas, no fim do PDF. Usa `printable` e `builder` de quem inclui.
module AiAttendanceReport::PdfTranscripts
  private

  # Anexo ao fim: cada conversa inteira, mensagem a mensagem.
  def conversations(pdf)
    list = builder.transcripts
    return if list.empty?

    pdf.start_new_page
    pdf.text 'Conversas completas', size: 16, style: :bold, color: AiAttendanceReport::PdfBuilder::NAVY
    list.each { |transcript| conversation(pdf, transcript) }
  end

  def conversation(pdf, transcript)
    pdf.start_new_page if pdf.cursor < 80
    pdf.move_down 14
    pdf.text printable("##{transcript[:display_id]} - #{transcript[:contact]}"), size: 11, style: :bold, color: AiAttendanceReport::PdfBuilder::NAVY
    pdf.stroke_color AiAttendanceReport::PdfBuilder::LINE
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
    return AiAttendanceReport::PdfBuilder::COLORS[:taken_over] if message[:private]

    colors = AiAttendanceReport::PdfBuilder::COLORS
    { 'ai' => colors[:handed_off], 'agent' => colors[:resolved] }.fetch(message[:role], AiAttendanceReport::PdfBuilder::GRAY)
  end
end
