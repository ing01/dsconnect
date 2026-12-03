# A porta de entrada do fluxo: comeca uma execucao e retoma as que esperam.
#
# Fica separado do runner porque quem chama e o listener, que so sabe de eventos
# - "uma conversa comecou", "chegou uma mensagem" - e nao de etapas.
class AutomationRules::Flow::DispatcherService
  class << self
    # Chamado quando a regra casou pelo caminho normal das automacoes. Uma regra
    # sem etapas nao e um fluxo, e segue pelas acoes de sempre.
    #
    # O retorno decide se o listener (`AutomationRuleListener#execute_rule`)
    # tambem roda as ACOES CLASSICAS da regra (`AutomationRules::ActionService`)
    # - `true` significa "o fluxo ja e dono deste evento, nao rode as acoes
    # classicas por cima"; so `false` cai nas acoes de sempre.
    def start(rule:, conversation:)
      return false if rule.flow_steps.blank?
      # Caixa com Agente de atendimento: quem faz a triagem e' o agente. O fluxo nao comeca
      # nem durante a conversa com ele nem depois do handoff (por cima do atendente), e o
      # evento nao cai nas acoes classicas da regra.
      return true if AttendantAgent::Holding.inbox_bot(conversation.inbox).present?
      # Uma conversa nao entra duas vezes na mesma triagem: se ja ha execucao
      # viva (rodando OU esperando resposta), a que existe e que manda - mas
      # o evento continua sendo do fluxo (`true`), nunca das acoes classicas.
      # Sem isso, toda mensagem trocada DURANTE o fluxo (responder o numero do
      # ticket, o CNPJ, "sim"/"nao"...) tambem disparava a acao classica da
      # regra por cima do proprio fluxo - a acao configurada e' o que fazia o
      # bot "parar de responder" no meio da conversa.
      return true if live_run(rule: rule, conversation: conversation).present?
      # Uma vez encaminhada para humano, a conversa e' dele ate ele resolver -
      # o bot nao pode "tomar de volta" so porque o cliente mandou mais uma
      # mensagem enquanto ainda esta em aberto. Sem isso, qualquer mensagem
      # depois de um handoff reiniciava a triagem inteira do zero (identificar
      # empresa, perguntar ticket de novo...) por cima do atendimento humano
      # ja em andamento - exatamente o problema: nenhuma execucao ficava mais
      # "viva" (o handoff e status terminal), entao a checagem acima nao via
      # nada e comecava uma nova. So volta a comecar sozinho quando a propria
      # conversa for marcada como resolvida (o atendimento anterior realmente
      # terminou) - ai sim uma mensagem nova e um atendimento novo de verdade.
      return true if handed_off_while_open?(rule: rule, conversation: conversation)
      # Bloqueio nao e uma etapa configuravel - roda aqui, antes de existir
      # execucao, para nenhum fluxo mal montado poder pular essa checagem. Aqui
      # SIM cai nas acoes classicas de proposito (design original): um contato
      # bloqueado nao entra no fluxo, mas a regra pode ainda querer marcar algo.
      return false unless AutomationRules::Flow::BlockGateService.new(conversation: conversation).allowed?
      # Conversa comecada pelo agente ("Nova Conversa") - quem fala primeiro
      # e' a empresa, entao a resposta do cliente e' so a continuacao de um
      # atendimento humano, nao uma triagem nova pra rodar por cima.
      return false if agent_initiated?(conversation)
      # Fora do horario de atendimento (Configuracao de Atendimento), a triagem
      # nem comeca - o cliente so recebe o aviso de offline e a conversa cai na
      # fila esperando o proximo horario. So vale pra COMECAR um fluxo: uma
      # execucao ja em andamento (checagem acima) nunca e interrompida no meio.
      return true if outside_attendance_hours(conversation)

      run = AutomationFlowRun.create!(
        account_id: conversation.account_id, automation_rule: rule,
        conversation: conversation, status: :running
      )
      seed_known_contact(run, conversation)
      seed_account_settings(run, conversation)
      AutomationRules::Flow::RunnerService.new(run: run).perform
      true
    rescue ActiveRecord::RecordNotUnique
      # Dois eventos da mesma conversa podem chegar juntos e passar os dois pela
      # verificacao acima. Quem perde a corrida apenas desiste: o indice e a
      # garantia de verdade, e a execucao que venceu ja esta conduzindo - o
      # evento continua sendo do fluxo, por isso `true` aqui tambem.
      true
    end

    # Uma mensagem do cliente e o que destrava uma execucao parada. Mensagem de
    # agente nao: a triagem espera a pessoa do outro lado, e retomar com o texto
    # do atendente responderia a pergunta no lugar dela.
    def resume(message:)
      return false unless message.incoming?
      # Mesma regra do `agent_initiated?` em `start`, aplicada a uma triagem
      # que ja estava esperando resposta ANTES do agente puxar a conversa pra
      # si por "Nova Conversa" (ex: numero com `lock_to_single_conversation`,
      # onde a mesma Conversation e' reaproveitada) - sem isso, a resposta do
      # cliente ainda destrancava a pergunta antiga do bot por cima do
      # atendimento manual que acabou de comecar.
      return false if agent_initiated?(message.conversation)

      runs = AutomationFlowRun.waiting.where(conversation_id: message.conversation_id)
      return false if runs.empty?

      runs.each { |run| AutomationRules::Flow::RunnerService.new(run: run, message: message).perform }
      true
    end

    # Um atendente respondeu ao cliente enquanto a triagem ainda estava viva: a
    # conversa ja e' dele. A execucao termina aqui, como um handoff - sem isso o
    # bot seguia conduzindo o cliente por cima do atendente (perguntando, criando
    # ticket, avisando que o "encaminhava para a fila") e, no fim, sobrescrevia
    # Mesa, prioridade e Fila que o atendimento humano ja tinha definido.
    #
    # So' a MENSAGEM de um atendente conta: atribuir a conversa sozinho nao
    # encerra a triagem, porque contas com atribuicao automatica ja nascem com
    # responsavel e a triagem tem de rodar do mesmo jeito.
    #
    # So' enfileira: o encerramento espera a passada em andamento terminar (o
    # mesmo lock do runner), e isso nao pode segurar o job de eventos - ele ainda
    # tem de entregar o push ao cliente e as notificacoes da mesma mensagem.
    def yield_to_human(message:)
      return unless human_reply?(message)
      return unless AutomationFlowRun.live.exists?(conversation_id: message.conversation_id)

      AutomationRules::YieldToHumanJob.perform_later(message.id)
    end

    # O que o job faz: encerra as execucoes vivas da conversa.
    def hand_off_to_human(message:)
      AutomationFlowRun.live.where(conversation_id: message.conversation_id).find_each do |run|
        run.with_exclusive_pass do
          next unless run.live?

          run.update!(status: :handed_off, current_step_id: nil, waiting_until: nil)
          run.events.create!(
            account_id: run.account_id, step_type: 'human_took_over', outcome: :ok,
            result: { message_id: message.id }, created_at: Time.zone.now
          )
        end
      end
    end

    # Execucoes que ficaram esperando alem do prazo. A conversa nao pode ficar
    # presa num bot que espera para sempre.
    def expire_stale
      AutomationFlowRun.expired.find_each do |run|
        run.update!(status: :handed_off, current_step_id: nil, waiting_until: nil,
                    last_error: I18n.t('automations.flow.errors.timeout'))
        run.events.create!(
          account_id: run.account_id, step_type: 'timeout', outcome: :failed,
          error: I18n.t('automations.flow.errors.timeout'), created_at: Time.zone.now
        )
      end
    end

    private

    # Resposta de um atendente ao cliente: de saida, publica (nota interna nao
    # conta), de um usuario e nao de uma automacao.
    def human_reply?(message)
      message.outgoing? && !message.private? && message.sender_type == 'User' &&
        message.content_attributes['automation_rule_id'].blank?
    end

    # Marcado por `Api::V1::Accounts::ConversationsController#mark_as_agent_initiated`
    # quando a conversa comeca pelo botao "Nova Conversa" do dashboard.
    def agent_initiated?(conversation)
      conversation.additional_attributes['agent_initiated'].present?
    end

    def live_run(rule:, conversation:)
      AutomationFlowRun.live.find_by(automation_rule_id: rule.id, conversation_id: conversation.id)
    end

    def handed_off_while_open?(rule:, conversation:)
      return false if conversation.resolved?

      AutomationFlowRun.handed_off.exists?(automation_rule_id: rule.id, conversation_id: conversation.id)
    end

    # Mesma regra dos handoffs do fluxo (`Steps::Handoff`, rede de seguranca do
    # runner): sem fila, a conversa ficava so aberta, sem aparecer em nenhuma
    # aba pra ninguem pegar. O aviso de offline so sai uma vez por dia por
    # conversa - sem isso, cada mensagem nova do cliente fora do horario
    # repetia o aviso inteiro.
    def outside_attendance_hours(conversation)
      account = conversation.account
      return false if account.within_attendance_hours?

      send_offline_notice(account, conversation)
      route_to_queue(account, conversation)
      conversation.bot_handoff!(dispatch_event: false)
      true
    end

    def send_offline_notice(account, conversation)
      return if offline_notice_sent_today?(conversation)

      Messages::MessageBuilder.new(
        nil, conversation,
        { content: account.attendance_offline_message_or_default, private: false,
          content_attributes: { attendance_offline_notice: true } }
      ).perform
    end

    # A marca e' lida em Ruby, NUNCA por `content_attributes ->> 'chave'` no SQL:
    # `Message` grava `content_attributes` como TEXTO JSON (`store ..., coder: JSON`
    # numa coluna `json`) e nesse formato o `->>` devolve sempre NULL - o aviso
    # "ja mandei hoje" nunca era achado e saia a cada mensagem do cliente.
    def offline_notice_sent_today?(conversation)
      conversation.messages.today.reorder(created_at: :desc).limit(200).any? do |message|
        attributes = message.content_attributes
        attributes.respond_to?(:key?) && attributes['attendance_offline_notice'].to_s == 'true'
      end
    end

    def route_to_queue(account, conversation)
      return if conversation.queue_id.present?

      queue_id = conversation.routing_default_queue&.id || account.helpdesk_default_queue_id
      conversation.update!(queue_id: queue_id) if queue_id.present?
    end

    # O contato de quem esta escrevendo ja e conhecido antes do fluxo comecar
    # (o WhatsApp resolve isso por telefone antes de a Conversation existir) -
    # nao ha motivo para uma etapa `find_contact` (que busca por NOME dentro de
    # uma Empresa) so para gravar o que ja se sabe. `find_contact` continua
    # disponivel para o caso raro de um numero compartilhado por varias pessoas.
    def seed_known_contact(run, conversation)
      contact = conversation.contact
      return if contact.blank?

      run.write_variable('contato.id', contact.id)
      run.write_variable('contato.nome', contact.name)
      run.write_variable('contato.email', contact.email)
      seed_known_company(run, contact)
    end

    # Quando o contato ja tem UMA UNICA Empresa vinculada (o caso do Portal do
    # Cliente, autenticado - ao contrario do WhatsApp, que so descobre a
    # Empresa perguntando o CNPJ), a variavel `empresa.*` ja sai pronta antes
    # do fluxo comecar. Uma etapa `condition` checando `empresa.id` (`e'
    # presente`) logo no inicio do fluxo pode entao pular direto para depois
    # da identificacao, sem perguntar CNPJ de novo para quem ja esta
    # logado. Com MAIS de uma Empresa, fica de fora de proposito: a escolha
    # ali e' real, e quem decide isso e' a etapa `list_companies`/`find_company`
    # do proprio fluxo.
    # `client_company_ids` (e nao `contact.companies`) de proposito: aquela
    # junta o FK antigo (`company_id`) com a associacao nova
    # (`company_contacts`), porque um contato de antes dessa segunda tabela
    # existir tem so o FK - e `contact.companies` sozinho devolveria uma
    # lista VAZIA para ele, fazendo esta funcao nunca identificar ninguem
    # criado antes da mudanca (o caso comum de quem ja tinha cadastro).
    def seed_known_company(run, contact)
      empresa_ids = contact.client_company_ids
      return unless empresa_ids.one?

      empresa = Company.find_by(id: empresa_ids.first, account_id: contact.account_id)
      return if empresa.blank?

      run.write_variable('empresa.id', empresa.id)
      run.write_variable('empresa.nome', empresa.name)
      run.write_variable('empresa.cnpj', empresa.cnpj)
    end

    # `{{conta.telefone_suporte}}` fica disponivel pra qualquer mensagem do
    # fluxo (ex: empresa bloqueada) - lido de novo a cada execucao, nunca
    # gravado no modelo do fluxo, entao mudar a configuracao vale para a
    # proxima conversa sem precisar "recriar o fluxo".
    def seed_account_settings(run, conversation)
      run.write_variable('conta.telefone_suporte', conversation.account.helpdesk_support_phone_number)
    end
  end
end
