require 'rails_helper'

RSpec.describe AiAttendanceReport::Builder do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:bot) { create(:agent_bot, account: account, bot_type: :attendant, outgoing_url: 'http://agente.test') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }

  def message(type, content, **attributes)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type, content: content, **attributes)
  end

  def row
    described_class.new(account: account, params: {}).rows.find { |item| item[:id] == conversation.id }
  end

  def resolve!
    conversation.reload.update!(status: :resolved)
  end

  it 'does not count greetings and thanks as a resolved request' do
    message(:incoming, 'Obrigada!')
    message(:outgoing, 'Por nada! Se precisar, é só chamar.', sender: bot)
    resolve!

    expect(row).to include(outcome: :no_request, subject: nil)
  end

  it 'picks the real request and the fullest reply while there is no summary' do
    message(:incoming, 'Bom dia')
    message(:incoming, 'não deu certo')
    message(:outgoing, 'Reinicie o serviço de emissão e tente transmitir a nota de novo.', sender: bot)
    message(:incoming, 'obrigado')
    message(:outgoing, 'De nada!', sender: bot)
    resolve!

    expect(row).to include(outcome: :resolved, subject: 'não deu certo', summarized: false,
                           resolution: 'Reinicie o serviço de emissão e tente transmitir a nota de novo.')
  end

  it 'saves the AI summary on the conversation and shows it until a new message arrives' do
    message(:incoming, 'Não consigo emitir a nota')
    reply = message(:outgoing, 'Tente de novo.', sender: bot)
    summarizer = instance_double(AiAttendanceReport::SummaryService,
                                 perform: { pedido: 'Emitir a nota fiscal', resolucao: 'Orientado a tentar de novo.' })
    allow(AiAttendanceReport::SummaryService).to receive(:new).and_return(summarizer)

    AiAttendanceReport::SummarizeJob.perform_now(conversation.reload, 1.day.ago, reply.id)

    expect(row).to include(subject: 'Emitir a nota fiscal', resolution: 'Orientado a tentar de novo.', summarized: true)
    message(:incoming, 'continua dando erro')
    expect(row).to include(summarized: false)
  end

  it 'asks for the missing summaries' do
    message(:incoming, 'Não consigo emitir a nota')
    message(:outgoing, 'Tente de novo.', sender: bot)

    expect { described_class.new(account: account, params: {}).request_summaries }
      .to have_enqueued_job(AiAttendanceReport::SummarizeJob)
  end

  it 'sends the conversation to the AI and reads the answer' do
    message(:incoming, 'Não consigo emitir a nota')
    message(:outgoing, 'Tente de novo.', sender: bot)
    service = AiAttendanceReport::SummaryService.new(account: account, messages: conversation.messages.reorder(:id).to_a)
    allow(service).to receive(:make_api_call).and_return({ message: { 'pedido' => 'Emitir nota', 'resolucao' => 'Tentar de novo' } })

    expect(service.perform).to eq(pedido: 'Emitir nota', resolucao: 'Tentar de novo')
    expect(service).to have_received(:make_api_call) do |arguments|
      expect(arguments[:messages].last[:content]).to eq("Cliente: Não consigo emitir a nota\nIA: Tente de novo.")
    end
  end
end
