require 'rails_helper'

RSpec.describe AiAttendanceReport::Builder do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:bot) { create(:agent_bot, account: account, bot_type: :attendant, outgoing_url: 'http://agente.test') }
  let(:agent) { create(:user, account: account) }

  def ai_conversation(**attributes)
    create(:conversation, account: account, inbox: inbox, **attributes)
  end

  def message(conversation, type, content, **attributes)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type, content: content, **attributes)
  end

  def bot_reply(conversation, content, **attributes)
    message(conversation, :outgoing, content, sender: bot, **attributes)
  end

  def rows(params = {})
    described_class.new(account: account, params: params).rows.index_by { |row| row[:id] }
  end

  it 'tells resolved, handed off and taken over conversations apart' do
    resolved = ai_conversation
    message(resolved, :incoming, 'Como emito a segunda via do boleto?')
    bot_reply(resolved, 'Acesse o menu Financeiro.')
    resolved.update!(status: :resolved)

    handed_off = ai_conversation(status: :open)
    bot_reply(handed_off, 'Vou chamar o suporte.')
    bot_reply(handed_off, "Agente de atendimento passou a conversa para a fila: Suporte.\nMotivo: erro na nota", private: true)

    taken_over = ai_conversation(status: :open)
    bot_reply(taken_over, 'Olá!')
    message(taken_over, :outgoing, 'Deixa comigo', sender: agent)

    result = rows

    expect(result[resolved.id]).to include(outcome: :resolved, subject: 'Como emito a segunda via do boleto?', not_understood: false)
    expect(result[handed_off.id]).to include(outcome: :handed_off, handoff_reason: 'erro na nota', queue: 'Suporte')
    expect(result[taken_over.id]).to include(outcome: :taken_over)
  end

  it 'flags what the AI did not understand, by signal or by what it answered' do
    by_guardrail = ai_conversation
    bot_reply(by_guardrail, 'Vou encaminhar.', content_attributes: { attendant_agent: { guardrail: 'limite_de_ferramentas' } })
    by_phrase = ai_conversation
    bot_reply(by_phrase, 'Desculpe, não consegui entender o que houve.')
    fine = ai_conversation
    bot_reply(fine, 'Pronto, resolvido.')

    result = rows(outcome: 'not_understood')

    expect(result.keys).to contain_exactly(by_guardrail.id, by_phrase.id)
    expect(result[by_guardrail.id][:signal]).to eq('A IA não conseguiu concluir a resposta')
    expect(described_class.new(account: account, params: { outcome: 'not_understood' }).summary).to include(total: 3, not_understood: 2)
  end

  it 'reads the fields saved by a real handoff' do
    conversation = ai_conversation(status: :pending, assignee_agent_bot: bot).reload
    AttendantAgent::Handoff.new(conversation: conversation, bot: bot, reason: 'cliente pediu', signals: { failed: true }).perform

    expect(rows[conversation.id]).to include(
      outcome: :handed_off, handoff_reason: 'cliente pediu', signal: 'O agente de atendimento não respondeu'
    )
  end

  it 'leaves out conversations without the AI or outside the period' do
    message(ai_conversation, :incoming, 'Oi')
    old = ai_conversation
    bot_reply(old, 'Olá', created_at: 2.months.ago)

    expect(rows(from: 1.week.ago.to_date.to_s)).to be_empty
  end

  it 'builds both files, keeping customer text out of spreadsheet formulas' do
    conversation = ai_conversation
    message(conversation, :incoming, '=HYPERLINK("http://x") 😀 — “teste”')
    bot_reply(conversation, 'Olá')
    builder = described_class.new(account: account, params: {})

    xlsx = AiAttendanceReport::XlsxBuilder.new(builder: builder).render
    pdf = AiAttendanceReport::PdfBuilder.new(builder: builder, generated_by: 'Ana').render
    sheet = Roo::Excelx.new(StringIO.new(xlsx)).sheet('Conversas')

    expect(sheet.row(2)).to include('=HYPERLINK("http://x") 😀 — “teste”')
    column = AiAttendanceReport::Builder::COLUMNS.index { |key, _| key == :subject } + 1
    expect(sheet.formula(2, column)).to be_nil
    expect(pdf).to start_with('%PDF')
  end

  it 'adds the full conversations to both files when asked' do
    conversation = ai_conversation
    message(conversation, :incoming, '=SOMA(1) A nota foi rejeitada')
    bot_reply(conversation, 'Vou verificar.')
    bot_reply(conversation, 'Motivo: erro na nota', private: true)
    builder = described_class.new(account: account, params: {})

    xlsx = AiAttendanceReport::XlsxBuilder.new(builder: builder, include_messages: true).render
    sheet = Roo::Excelx.new(StringIO.new(xlsx)).sheet('Mensagens')
    pdf = AiAttendanceReport::PdfBuilder.new(builder: builder, generated_by: 'Ana', include_messages: true).render

    expect(sheet.column(5)).to include('=SOMA(1) A nota foi rejeitada', 'Vou verificar.', 'Motivo: erro na nota')
    expect(sheet.column(4)).to include("IA - #{bot.name} (nota interna)")
    expect(pdf.bytesize).to be > AiAttendanceReport::PdfBuilder.new(builder: builder, generated_by: 'Ana').render.bytesize
  end

  it 'refuses too many full conversations' do
    bot_reply(ai_conversation, 'Olá')
    stub_const('AiAttendanceReport::Builder::MAX_TRANSCRIPTS', 0)

    expect { described_class.new(account: account, params: {}).transcripts }.to raise_error(described_class::TooManyTranscripts)
  end

  it 'shows Brasilia time when the account has no timezone' do
    conversation = ai_conversation
    bot_reply(conversation, 'Olá', created_at: Time.utc(2026, 12, 14, 13, 39))

    expect(rows[conversation.id][:started_at]).to eq('14/12/2026 10:39')
    transcript = AiAttendanceReport::Transcript.new(conversation: conversation).perform
    expect(transcript[:messages].last[:created_at]).to eq('14/12/2026 10:39')
  end

  it 'builds the PDF when there is nothing to show' do
    pdf = AiAttendanceReport::PdfBuilder.new(builder: described_class.new(account: account, params: {}), generated_by: 'Ana').render

    expect(pdf).to start_with('%PDF')
  end
end
