require 'rails_helper'

# Agente de atendimento: a conversa fica com ele (Pendente, sem fila) ate ele pedir uma
# pessoa; a cada mensagem do cliente o DSConnect chama o agente e aplica a resposta.
RSpec.describe AttendantAgent::ReplyJob do
  let(:account) { create(:account, locale: 'pt_BR') }
  let(:team) { create(:team, account: account) }
  let(:column) { create(:ticket_column, team: team) }
  let!(:support_queue) { ServiceQueue.create!(account: account, team: team, name: 'Suporte') }
  let!(:fallback_queue) { ServiceQueue.create!(account: account, team: team, name: 'Geral') }
  let(:inbox) { create(:inbox, account: account) }
  let(:company) { create(:company, account: account, name: 'Eletrosul Matriz', duerules_client: 'eletrosul') }
  let(:contact) { create(:contact, account: account, name: 'Maria', company: company) }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox) }
  let(:agent_url) { 'https://agente.test/v1/dsconnect/messages' }
  let!(:bot) do
    create(:agent_bot, account: account, bot_type: :attendant, outgoing_url: 'https://agente.test/', auth_token: 'segredo',
                       bot_config: { 'default_queue_id' => fallback_queue.id.to_s, 'ticket_team_id' => team.id.to_s,
                                     'ticket_column_id' => column.id.to_s, 'timeout_seconds' => '10' })
  end

  before { create(:agent_bot_inbox, inbox: inbox, agent_bot: bot) }

  def new_conversation
    create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
  end

  def customer_says(conversation, text)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, sender: contact, content: text)
  end

  def agent_answers(body)
    stub_request(:post, agent_url).to_return(status: 200, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  describe 'conversa nova' do
    it 'fica com o agente, pendente e fora da fila, mesmo com Fila padrao na caixa' do
      inbox.update!(default_queue: support_queue)

      conversation = new_conversation

      expect(conversation).to be_pending
      expect(conversation.assignee_agent_bot).to eq(bot)
      expect(conversation.queue_id).to be_nil
    end

    it 'caixa sem o agente continua como antes' do
      other_inbox = create(:inbox, account: account, default_queue: support_queue)

      conversation = create(:conversation, account: account, inbox: other_inbox, contact: contact)

      expect(conversation).not_to be_pending
      expect(conversation.queue_id).to eq(support_queue.id)
    end

    context 'with fila de espera da IA configurada' do
      let!(:ai_queue) { ServiceQueue.create!(account: account, team: team, name: 'IA & Triagem', distribution_strategy: 'round_robin') }

      before { bot.update!(bot_config: bot.bot_config.merge('holding_queue_id' => ai_queue.id.to_s)) }

      # Que a fila nao distribui conversa com o agente, o teste
      # 'a distribuicao da fila nao pega conversa que ainda esta com o agente' cobre.
      it 'conversa nova fica nessa fila, pendente e com o agente' do
        conversation = new_conversation

        expect(conversation.reload).to be_pending
        expect(conversation.queue_id).to eq(ai_queue.id)
        expect(conversation.assignee_id).to be_nil
        expect(conversation.assignee_agent_bot).to eq(bot)
      end

      it 'conversa nova nao ganha agente por rodizio do time, mesmo com distribuicao automatica ligada' do
        team.update!(allow_auto_assign: true)
        agent = create(:user, account: account, role: :agent)
        create(:team_member, team: team, user: agent)
        create(:inbox_member, inbox: inbox, user: agent)

        conversation = new_conversation

        expect(conversation.reload.assignee_id).to be_nil
        expect(conversation.assignee_agent_bot).to eq(bot)
        expect(conversation.queue_id).to eq(ai_queue.id)
      end

      it 'no handoff sai dela para a fila pedida' do
        conversation = new_conversation
        message = customer_says(conversation, 'quero um atendente')
        agent_answers(reply: 'Vou te passar.', handoff: { required: true, queue: 'suporte' })

        described_class.perform_now(message)

        expect(conversation.reload.queue_id).to eq(support_queue.id)
        expect(conversation).to be_open
      end

      it 'conversa reaberta volta para ela' do
        conversation = new_conversation
        conversation.update!(assignee_agent_bot: nil, queue: support_queue, status: :pending)

        expect(AttendantAgent::Holding.claim(conversation)).to eq(bot)
        expect(conversation.reload.queue_id).to eq(ai_queue.id)
      end
    end

    # Atribuida a mao enquanto o agente conversava: continuava Pendente e sumia de
    # Abertas e de Na fila, mesmo com responsavel.
    it 'atribuir uma pessoa abre a conversa e tira o agente' do
      conversation = new_conversation
      human = create(:user, account: account)

      conversation.update!(assignee: human, queue: support_queue)

      expect(conversation.reload).to be_open
      expect(conversation.assignee_agent_bot).to be_nil
      expect(AttendantAgent::Holding.candidate?(conversation)).to be(false)
    end

    it 'a mensagem do cliente vai para o agente' do
      conversation = new_conversation

      expect { customer_says(conversation, 'oi') }.to have_enqueued_job(described_class)
    end

    it 'nao manda o webhook generico ao endereco do agente' do
      conversation = new_conversation

      expect { customer_says(conversation, 'oi') }.not_to have_enqueued_job(AgentBots::WebhookJob)
    end
  end

  describe '#perform' do
    let(:conversation) { new_conversation }

    it 'manda os dados do chat com o token e entrega a resposta ao cliente' do
      customer_says(conversation, 'meu sistema travou')
      message = customer_says(conversation, 'ajuda')
      agent_answers(reply: 'Ola Maria, vou verificar.', handoff: { required: false })

      described_class.perform_now(message)

      expect(WebMock).to(have_requested(:post, agent_url).with do |request|
        body = JSON.parse(request.body)
        request.headers['Authorization'] == 'Bearer segredo' &&
          body['chatId'] == conversation.id.to_s && body['messageId'] == message.id.to_s && body['text'] == 'ajuda' &&
          body['customer'] == { 'id' => contact.id.to_s, 'name' => 'Maria',
                                'phone' => contact.phone_number.presence, 'email' => contact.email.presence,
                                'dsconnectContactId' => contact.id, 'dsconnectCompanyId' => company.id,
                                'company' => 'Eletrosul Matriz', 'duerulesClient' => 'eletrosul' }.compact &&
          body.values.exclude?(nil) && body['customer'].values.exclude?(nil) && !body.key?('ticketNumber') &&
          body['history'].pluck('text') == ['meu sistema travou'] && body['history'].first['role'] == 'customer'
      end)
      reply = conversation.messages.outgoing.last
      expect(reply.content).to eq('Ola Maria, vou verificar.')
      expect(reply.sender).to eq(bot)
      expect(conversation.reload).to be_pending
    end

    it 'com a fila atrasada, so a mensagem mais nova chama o agente' do
      first = customer_says(conversation, 'meu sistema travou')
      last = customer_says(conversation, 'ajuda')
      agent_answers(reply: 'Vou verificar.', handoff: { required: false })

      described_class.perform_now(first)
      expect(WebMock).not_to have_requested(:post, agent_url)

      described_class.perform_now(last)
      expect(WebMock).to have_requested(:post, agent_url).once
    end

    it 'resposta vazia nao manda nada e a conversa continua com o agente' do
      message = customer_says(conversation, 'oi')
      agent_answers(reply: nil, handoff: { required: false })

      expect { described_class.perform_now(message) }.not_to(change { conversation.messages.outgoing.count })
      expect(conversation.reload.assignee_agent_bot).to eq(bot)
    end

    it 'handoff: vai para a fila pedida pelo nome, sem acento nem maiuscula, e distribui' do
      message = customer_says(conversation, 'quero falar com alguem')
      agent_answers(reply: 'Vou te passar para o suporte.', handoff: { required: true, queue: 'suporte', reason: 'pediu humano' })

      expect { described_class.perform_now(message) }.to have_enqueued_job(Queues::AutoAssignJob)

      conversation.reload
      expect(conversation).to be_open
      expect(conversation.queue_id).to eq(support_queue.id)
      expect(conversation.team_id).to eq(team.id)
      expect(conversation.assignee_agent_bot).to be_nil
      note = conversation.messages.where(private: true).last
      expect(note.content).to include('Suporte', 'pediu humano')
    end

    it 'handoff mesmo com reply vazio; fila que nao existe vai para a Fila padrao do bot' do
      message = customer_says(conversation, 'boleto')
      agent_answers(reply: nil, handoff: { required: true, queue: 'financeiro' })

      described_class.perform_now(message)

      expect(conversation.reload.queue_id).to eq(fallback_queue.id)
      expect(conversation.messages.where(private: true).last.content).to include('financeiro')
    end

    it 'acao de handoff pendente tambem transfere' do
      message = customer_says(conversation, 'oi')
      agent_answers(reply: nil, actions: [{ type: 'handoff', status: 'pending', queue: 'Suporte' }])

      described_class.perform_now(message)

      expect(conversation.reload.queue_id).to eq(support_queue.id)
    end

    it 'agente fora do ar: a conversa vai para a fila, para o cliente nao ficar sem resposta' do
      message = customer_says(conversation, 'oi')
      stub_request(:post, agent_url).to_timeout

      described_class.perform_now(message)

      conversation.reload
      expect(conversation).to be_open
      expect(conversation.queue_id).to eq(fallback_queue.id)
      expect(conversation.messages.where(private: true).last.content).to include('não respondeu')
    end

    it 'agente respondeu erro HTTP: tambem vai para a fila' do
      message = customer_says(conversation, 'oi')
      stub_request(:post, agent_url).to_return(status: 500, body: 'erro')

      described_class.perform_now(message)

      expect(conversation.reload.queue_id).to eq(fallback_queue.id)
    end

    it 'atendente assumiu enquanto o agente pensava: nada vai ao cliente' do
      message = customer_says(conversation, 'oi')
      human = create(:user, account: account)
      stub_request(:post, agent_url).to_return do
        conversation.reload.update!(assignee: human, status: :open)
        { status: 200, body: { reply: 'resposta atrasada', handoff: { required: true, queue: 'suporte' } }.to_json }
      end

      described_class.perform_now(message)

      expect(conversation.messages.outgoing.where(content: 'resposta atrasada')).to be_empty
      expect(conversation.reload.assignee).to eq(human)
      expect(conversation.queue_id).to be_nil
    end

    it 'chamado pendente: o DSConnect abre na Mesa/Estagio do bot, com a categoria do kind, e liga ao chat' do
      message = customer_says(conversation, 'erro na nota')
      agent_answers(reply: 'Abri um chamado.', actions: [{
                      type: 'ticket', status: 'pending', error: 'API sem configuracao',
                      ticket: { subject: 'Erro ao emitir nota', description: 'Cliente nao consegue emitir', category: 'Fiscal',
                                kind: 'erro', priority: 'alta', proposedUrgency: { level: 'urgente', reason: 'parou o faturamento' } }
                    }])

      described_class.perform_now(message)

      ticket = conversation.reload.tickets.last
      expect(ticket).to have_attributes(title: 'Erro ao emitir nota', team_id: team.id, ticket_column_id: column.id,
                                        priority: 'high', contact_id: contact.id, company_id: company.id)
      expect(ticket.ticket_category.name).to eq('Erro')
      expect(ticket.description).to include('Cliente nao consegue emitir', 'Módulo: Fiscal', 'urgente - parou o faturamento')
    end

    it 'payload: textos dentro dos limites do contrato e endereco com o caminho colado nao duplica' do
      bot.update!(outgoing_url: "#{agent_url}/")
      message = customer_says(conversation, 'x' * 9000)
      agent_answers(reply: nil)

      described_class.perform_now(message)

      expect(WebMock).to(have_requested(:post, agent_url).with { |request| JSON.parse(request.body)['text'].length == 8000 })
    end

    it 'chamado pendente com categoria que nao existe: nota interna para abrir na mao' do
      message = customer_says(conversation, 'oi')
      agent_answers(reply: nil, actions: [{ type: 'ticket', status: 'pending', ticket: { title: 'X', description: 'Y', category: 'Inexistente' } }])

      expect { described_class.perform_now(message) }.not_to change(Ticket, :count)
      expect(conversation.messages.where(private: true).last.content).to include('Abra o chamado manualmente', 'Inexistente')
    end

    it 'chamado ja criado pelo agente: so liga ao chat, e o numero vai nas proximas mensagens' do
      ticket = create(:ticket, ticket_column: column, account: account)
      message = customer_says(conversation, 'oi')
      agent_answers(reply: 'Chamado aberto.', actions: [{ type: 'ticket', status: 'created', ticketNumber: ticket.display_id }])

      described_class.perform_now(message)

      expect(conversation.reload.tickets).to eq([ticket])
      expect(AttendantAgent::PayloadBuilder.new(message: customer_says(conversation, 'e ai?')).perform[:ticketNumber]).to eq(ticket.display_id)
    end

    it 'conversa resolvida que o cliente reabre volta para o agente e sai da fila antiga' do
      conversation.update!(assignee_agent_bot: nil, status: :resolved, queue: support_queue)
      message = customer_says(conversation, 'voltei')
      agent_answers(reply: 'Oi de novo!')

      described_class.perform_now(message)

      conversation.reload
      expect(conversation).to be_pending
      expect(conversation.assignee_agent_bot).to eq(bot)
      expect(conversation.queue_id).to be_nil
      expect(conversation.messages.outgoing.last.content).to eq('Oi de novo!')
    end
  end

  describe 'atendente responde enquanto o agente conversa' do
    it 'a conversa passa a ser dele e o agente para' do
      conversation = new_conversation
      human = create(:user, account: account)
      create(:inbox_member, inbox: inbox, user: human)

      perform_enqueued_jobs(only: AttendantAgent::ReleaseJob) do
        create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, sender: human, content: 'Oi, sou a Ana')
      end

      conversation.reload
      expect(conversation).to be_open
      expect(conversation.assignee).to eq(human)
      expect(conversation.assignee_agent_bot).to be_nil
      expect { customer_says(conversation, 'oi Ana') }.not_to have_enqueued_job(described_class)
    end
  end

  it 'a distribuicao da fila nao pega conversa que ainda esta com o agente' do
    conversation = new_conversation
    conversation.update!(queue: support_queue)
    service = Queues::DistributionService.new(conversation.reload)
    allow(service).to receive(:next_agent).and_return(create(:user, account: account))

    expect { service.perform }.not_to(change { conversation.reload.assignee_id })
  end

  it 'conversa resolvida: avisa o agente para esquecer o chat' do
    conversation = new_conversation
    stub = stub_request(:post, "https://agente.test/v1/dsconnect/chats/#{conversation.id}/reset")

    perform_enqueued_jobs(only: AttendantAgent::ResetJob) { conversation.resolved! }

    expect(stub).to have_been_requested
  end

  describe 'classificacao e estagios do chamado' do
    let(:conversation) { new_conversation }
    let!(:complexity) do
      account.ticket_complexities.create!(name: 'Analise longa').tap { |item| item.replace_teams!([team.id]) }
    end
    let(:ticket) do
      create(:ticket, account: account, ticket_column: column, priority: 'medium', assignee: nil).tap do |item|
        TicketConversation.create!(ticket: item, conversation: conversation, account: account)
      end
    end

    before { bot.update!(bot_config: bot.bot_config.merge('handoff_column_id' => queue_column.id.to_s)) }

    def queue_column
      @queue_column ||= create(:ticket_column, team: team, name: 'Em fila de atendimento')
    end

    def answer_and_run(body)
      ticket
      agent_answers({ reply: 'Ok.', handoff: { required: false } }.merge(body))
      described_class.perform_now(customer_says(conversation, 'o caixa travou'))
    end

    it 'grava a prioridade na conversa e prioridade e complexidade no chamado' do
      answer_and_run(classification: { priority: 'high', complexityId: complexity.id })

      expect(conversation.reload.priority).to eq('high')
      expect(ticket.reload.priority).to eq('high')
      expect(ticket.ticket_complexity).to eq(complexity)
    end

    it 'sem classificacao, ou com valor invalido, nada muda' do
      answer_and_run(classification: { priority: 'altissima', complexityId: 0 })

      expect(conversation.reload.priority).to be_nil
      expect(ticket.reload.priority).to eq('medium')
      expect(ticket.ticket_complexity).to be_nil
    end

    it 'no handoff o chamado vai para o estagio de fila, ja classificado' do
      answer_and_run(handoff: { required: true, queue: 'suporte' }, classification: { priority: 'baixa' })

      expect(ticket.reload.ticket_column_id).to eq(queue_column.id)
      expect(ticket.priority).to eq('low')
      expect(conversation.reload).to be_open
    end

    it 'sem handoff o chamado fica onde esta' do
      answer_and_run({})

      expect(ticket.reload.ticket_column_id).to eq(column.id)
    end

    it 'chamado que ja tem responsavel nao e movido no handoff' do
      ticket.update!(assignee: create(:user, account: account))

      answer_and_run(handoff: { required: true, queue: 'suporte' })

      expect(ticket.reload.ticket_column_id).to eq(column.id)
    end

    it 'manda ao agente as complexidades da Mesa dos chamados' do
      account.ticket_complexities.create!(name: 'De outra Mesa')

      answer_and_run({})

      expect(WebMock).to(have_requested(:post, agent_url).with do |request|
        JSON.parse(request.body)['metadata']['complexities'] == [{ 'id' => complexity.id, 'name' => 'Analise longa' }]
      end)
    end
  end

  describe 'anexos' do
    let(:conversation) { new_conversation }
    let(:images_url) { "https://agente.test/v1/dsconnect/chats/#{conversation.id}/images" }

    def customer_sends(file, file_type, content_type, text: nil, meta: {})
      message = build(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming,
                                sender: contact, content: text)
      message.attachments.new(account_id: account.id, file_type: file_type, meta: meta,
                              file: fixture_file_upload(Rails.root.join('spec/assets', file), content_type))
      message.save!
      message
    end

    it 'manda o link da imagem antes da mensagem, e a mensagem sem texto vai vazia' do
      image_stub = stub_request(:post, images_url).to_return(status: 200, body: { ok: true, images: 1 }.to_json)
      agent_answers(reply: 'Vi o erro no print.', handoff: { required: false })
      message = customer_sends('sample.png', :image, 'image/png')

      described_class.perform_now(message)

      # O link temporario (abre sem login), nao o permanente da tela, que pede login.
      expect(image_stub.with do |request|
        url = JSON.parse(request.body)['url']
        url.include?('/rails/active_storage/disk/') && url.end_with?('sample.png')
      end).to have_been_requested
      expect(WebMock).to(have_requested(:post, agent_url).with { |request| JSON.parse(request.body)['text'] == '' })
      expect(conversation.messages.outgoing.last.content).to eq('Vi o erro no print.')
    end

    it 'imagem recusada pelo agente nao derruba o atendimento: o texto avisa do anexo' do
      stub_request(:post, images_url).to_return(status: 422, body: { error: 'demorou' }.to_json)
      agent_answers(reply: 'Pode descrever o erro?', handoff: { required: false })
      message = customer_sends('sample.png', :image, 'image/png', text: 'olha isso')

      described_class.perform_now(message)

      expect(WebMock).to(have_requested(:post, agent_url).with do |request|
        JSON.parse(request.body)['text'] == "olha isso\n[O cliente enviou um anexo que você não consegue ver: sample.png.]"
      end)
      expect(conversation.messages.outgoing.last.content).to eq('Pode descrever o erro?')
    end

    def agent_text
      texts = []
      expect(WebMock).to(have_requested(:post, agent_url).with { |request| texts << JSON.parse(request.body) })
      texts.last
    end

    it 'audio ja transcrito vai como texto, sem aviso de anexo e sem transcrever de novo' do
      agent_answers(reply: 'Entendi.', handoff: { required: false })
      message = customer_sends('sample.mp3', :audio, 'audio/mpeg', meta: { transcribed_text: 'preciso da segunda via do boleto' })
      allow(Messages::AudioTranscriptionService).to receive(:new).and_call_original

      described_class.perform_now(message)

      expect(agent_text['text']).to eq('[Áudio do cliente, transcrito: preciso da segunda via do boleto]')
      expect(Messages::AudioTranscriptionService).not_to have_received(:new)
    end

    it 'audio ainda sem transcricao e transcrito na hora, junto do texto da mensagem' do
      agent_answers(reply: 'Entendi.', handoff: { required: false })
      message = customer_sends('sample.mp3', :audio, 'audio/mpeg', text: 'oi')
      transcriber = instance_double(Messages::AudioTranscriptionService, perform: { success: true, transcriptions: 'o caixa travou' })
      allow(Messages::AudioTranscriptionService).to receive(:new).and_return(transcriber)

      described_class.perform_now(message)

      expect(agent_text['text']).to eq("oi\n[Áudio do cliente, transcrito: o caixa travou]")
    end

    it 'audio que nao deu para transcrever cai no aviso de anexo' do
      agent_answers(reply: 'Pode escrever?', handoff: { required: false })
      message = customer_sends('sample.mp3', :audio, 'audio/mpeg')
      transcriber = instance_double(Messages::AudioTranscriptionService, perform: { success: true, transcriptions: '' })
      allow(Messages::AudioTranscriptionService).to receive(:new).and_return(transcriber)

      described_class.perform_now(message, described_class::AUDIO_ATTEMPTS)

      expect(agent_text['text']).to eq('[O cliente enviou um anexo que você não consegue ver: sample.mp3.]')
      expect(conversation.messages.outgoing.last.content).to eq('Pode escrever?')
    end

    it 'audio que ainda nao esta pronto: espera e tenta de novo, sem perguntar ao agente' do
      message = customer_sends('sample.mp3', :audio, 'audio/mpeg')
      allow(Messages::AudioTranscriptionService).to receive(:new).and_raise(ActiveStorage::FileNotFoundError)

      expect { described_class.perform_now(message) }.to have_enqueued_job(described_class).with(message, 2)

      expect(WebMock).not_to have_requested(:post, agent_url)
      expect(conversation.messages.outgoing).to be_empty
    end

    it 'na nova tentativa, com o audio pronto, responde sobre o que foi dito' do
      agent_answers(reply: 'Entendi.', handoff: { required: false })
      message = customer_sends('sample.mp3', :audio, 'audio/mpeg')
      transcriber = instance_double(Messages::AudioTranscriptionService, perform: { success: true, transcriptions: 'nao imprime' })
      allow(Messages::AudioTranscriptionService).to receive(:new).and_return(transcriber)

      described_class.perform_now(message, 2)

      expect(agent_text['text']).to eq('[Áudio do cliente, transcrito: nao imprime]')
    end

    it 'audio antigo entra no historico pela transcricao salva' do
      customer_sends('sample.mp3', :audio, 'audio/mpeg', meta: { transcribed_text: 'meu sistema nao abre' })
      agent_answers(reply: 'Vou verificar.', handoff: { required: false })
      message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming,
                                 sender: contact, content: 'e agora?')

      described_class.perform_now(message)

      expect(agent_text['history'].last['text']).to eq('[Áudio do cliente, transcrito: meu sistema nao abre]')
    end

    it 'os anexos das mensagens puladas vao junto com a mais nova' do
      image_stub = stub_request(:post, images_url).to_return(status: 200, body: { ok: true }.to_json)
      agent_answers(reply: 'Vi.', handoff: { required: false })
      customer_sends('sample.png', :image, 'image/png')
      customer_sends('sample.mp3', :audio, 'audio/mpeg')
      customer_sends('sample.pdf', :file, 'application/pdf')
      transcriber = instance_double(Messages::AudioTranscriptionService, perform: { success: true, transcriptions: '' })
      allow(Messages::AudioTranscriptionService).to receive(:new).and_return(transcriber)

      described_class.perform_now(customer_says(conversation, 'e ai?'))

      expect(image_stub).to have_been_requested.once
      expect(agent_text['text']).to start_with('e ai?').and include('sample.mp3', 'sample.pdf')
    end

    it 'anexo que nao e imagem nao vai para a rota de imagens, so o aviso no texto' do
      agent_answers(reply: 'Nao consigo abrir PDF.', handoff: { required: false })
      message = customer_sends('sample.pdf', :file, 'application/pdf')

      described_class.perform_now(message)

      expect(WebMock).not_to have_requested(:post, images_url)
      expect(WebMock).to(have_requested(:post, agent_url).with do |request|
        JSON.parse(request.body)['text'].include?('sample.pdf')
      end)
    end
  end
end
