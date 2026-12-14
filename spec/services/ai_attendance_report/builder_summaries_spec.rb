require 'rails_helper'

RSpec.describe AiAttendanceReport::Builder do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:bot) { create(:agent_bot, account: account, bot_type: :attendant, outgoing_url: 'http://agente.test') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:record) do
    { assunto: 'Nota rejeitada', tema: 'Nota fiscal', pedido: 'Emitir a nota fiscal', detalhes: 'Rejeição 539',
      feito: ['IA orientou tentar de novo'], situacao: 'Aguardando o cliente', resolucao: '', pendencias: 'Testar',
      resumo: 'O cliente não conseguiu emitir.' }
  end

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

  def stub_ai(data = record)
    summarizer = instance_double(AiAttendanceReport::SummaryService, perform: data)
    allow(AiAttendanceReport::SummaryService).to receive(:new).and_return(summarizer)
  end

  it 'saves the record on the conversation and keeps it until a new one is made' do
    message(:incoming, 'Não consigo emitir a nota')
    message(:outgoing, 'Tente de novo.', sender: bot)
    stub_ai

    AiAttendanceReport::SummarizeJob.perform_now(conversation.reload)

    expect(row).to include(subject: 'Emitir a nota fiscal', headline: 'Nota rejeitada', theme: 'Nota fiscal',
                           done: '• IA orientou tentar de novo', pending: 'Testar', resolution: nil, summarized: true)
    expect(conversation.reload.additional_attributes.to_h.keys).not_to include('attendance_record')
    message(:incoming, 'continua dando erro')
    expect(row).to include(summarized: false, subject: 'Emitir a nota fiscal')
  end

  it 'leaves the record in a private note at the handoff, without making it outdated' do
    message(:incoming, 'Não consigo emitir a nota')
    conversation.reload.update!(status: :pending, assignee_agent_bot: bot)
    stub_ai

    perform_enqueued_jobs(only: AiAttendanceReport::SummarizeJob) do
      AttendantAgent::Handoff.new(conversation: conversation.reload, bot: bot, reason: 'precisa do cadastro fiscal').perform
    end

    note = conversation.messages.reorder(:id).last
    expect(note).to have_attributes(private: true, sender: bot)
    expect(note.content).to include('Emitir a nota fiscal', '- IA orientou tentar de novo', 'precisa do cadastro fiscal')
    expect(row).to include(summarized: true, outcome: :handed_off, handoff_reason: 'precisa do cadastro fiscal')
    expect(AiAttendanceReport::Record.payload(conversation.reload)).to include(outdated: false)
  end

  it 'closes the record when an AI conversation is resolved' do
    create(:agent_bot_inbox, inbox: inbox, agent_bot: bot, account: account)
    message(:incoming, 'Não consigo emitir a nota')
    message(:outgoing, 'Tente de novo.', sender: bot)

    expect { AttendantAgent::EventRouter.conversation_resolved(conversation.reload) }
      .to have_enqueued_job(AiAttendanceReport::SummarizeJob)
  end

  it 'asks for the missing records in a single chain per account' do
    message(:incoming, 'Não consigo emitir a nota')
    message(:outgoing, 'Tente de novo.', sender: bot)
    Redis::Alfred.delete(AiAttendanceReport::BackfillJob.lock_key(account.id))
    builder = described_class.new(account: account, params: {})

    expect { 2.times { builder.request_summaries } }.to have_enqueued_job(AiAttendanceReport::BackfillJob).once.on_queue('deferred')
  end

  it 'makes one record at a time and stops when the AI keeps failing' do
    message(:incoming, 'Não consigo emitir a nota')
    stub_ai(nil)

    expect { AiAttendanceReport::BackfillJob.perform_now(account.id, [conversation.id, 0]) }
      .to have_enqueued_job(AiAttendanceReport::BackfillJob).with(account.id, [0], 1)
    expect { AiAttendanceReport::BackfillJob.perform_now(account.id, [conversation.id, 0], 2) }
      .not_to have_enqueued_job(AiAttendanceReport::BackfillJob)
  end

  it 'does not let a hanging AI call hold a worker' do
    expect(Llm::Config.with_api_key('chave', request_timeout: 60, max_retries: 0, &:config))
      .to have_attributes(request_timeout: 60, max_retries: 0)
  end

  it 'sends the conversation to the AI and reads the answer' do
    message(:incoming, 'Não consigo emitir a nota', created_at: Time.utc(2026, 12, 14, 13, 5))
    message(:outgoing, 'Tente de novo.', sender: bot, created_at: Time.utc(2026, 12, 14, 13, 6))
    service = AiAttendanceReport::SummaryService.new(account: account, messages: AiAttendanceReport::Record.messages(conversation))
    answer = record.stringify_keys.merge('tema' => 'Assunto inventado')
    allow(service).to receive(:make_api_call).and_return({ message: answer })

    expect(service.perform).to include(pedido: 'Emitir a nota fiscal', feito: ['IA orientou tentar de novo'], tema: nil)
    expect(service).to have_received(:make_api_call) do |arguments|
      expect(arguments[:messages].last[:content])
        .to eq("[14/12 10:05] Cliente: Não consigo emitir a nota\n[14/12 10:06] IA: Tente de novo.")
    end
  end
end
