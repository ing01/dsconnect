# Teste do Agente de atendimento pela tela (Configuracoes > Robos > Testar).
#
# Manda ao agente a mensagem como se viesse de um cliente da empresa escolhida e
# devolve a resposta crua, mais a fila em que o DSConnect poria a conversa se o
# agente pedisse uma pessoa. Nada e' gravado nem executado: nao cria conversa,
# nao manda mensagem a cliente, nao faz handoff e nao abre chamado.
#
# O agente guarda o contexto pelo chatId; cada sessao da tela tem o seu
# (playground-<bot>-<usuario>-<sessao>), limpo pelo #reset.
class AttendantAgent::Playground
  TEXT_LIMIT = AttendantAgent::PayloadBuilder::TEXT_LIMIT
  HISTORY_LIMIT = AttendantAgent::PayloadBuilder::HISTORY_LIMIT

  pattr_initialize [:bot!, :user!, :session_id!, :company, :text, :history, :image_url]

  def perform
    # Como no atendimento: a imagem vai antes, e a mensagem seguinte ja' responde olhando para ela.
    client.send_image(chat_id, image_url) if image_url.present?
    response = client.send_message(payload).with_indifferent_access
    request = handoff_request(response)
    {
      reply: response[:reply].to_s,
      handoff: request,
      handoff_queue: (queue_summary(target_queue(request)) if request),
      actions: hash_actions(response),
      knowledge_lookups: Array(response[:knowledgeLookups]),
      meta: response[:meta].is_a?(Hash) ? response[:meta] : {}
    }
  end

  def reset
    client.reset_chat(chat_id)
  end

  def chat_id
    "playground-#{bot.id}-#{user.id}-#{session_id.to_s.gsub(/[^a-zA-Z0-9-]/, '').first(40)}"
  end

  private

  def client
    @client ||= AttendantAgent::Client.new(bot)
  end

  def payload
    {
      chatId: chat_id,
      messageId: "#{chat_id}-#{Time.current.to_i}",
      text: limit(text, TEXT_LIMIT) || '',
      channel: 'api',
      customer: customer,
      history: playground_history,
      metadata: { playground: true }
    }
  end

  def customer
    {
      id: "playground-#{user.id}",
      name: limit("Teste DSConnect (#{user.name})", 200),
      dsconnectCompanyId: company&.id,
      company: limit(company&.name, 200),
      duerulesClient: limit(company.try(:duerules_client), 200)
    }.compact
  end

  # O historico vem da tela: [{ role: customer|assistant, text: }], do mais antigo ao mais novo.
  def playground_history
    items = Array(history).last(HISTORY_LIMIT)
    items.each_with_index.filter_map do |item, index|
      item = item.to_h.with_indifferent_access
      role = item[:role].to_s == 'assistant' ? 'assistant' : 'customer'
      content = limit(item[:text], TEXT_LIMIT)
      next if content.blank?

      { messageId: "#{chat_id}-h#{index}", role: role, text: content, at: (items.size - index).minutes.ago.iso8601 }
    end
  end

  # Mesma regra do AttendantAgent::ResponseHandler.
  def handoff_request(response)
    handoff = response[:handoff]
    return handoff.to_h.with_indifferent_access if handoff.is_a?(Hash) && ActiveModel::Type::Boolean.new.cast(handoff[:required])

    hash_actions(response).map(&:with_indifferent_access)
                          .find { |action| action[:type].to_s == 'handoff' && action[:status].to_s == 'pending' }
  end

  # Mesma ordem do AttendantAgent::Handoff: a fila pelo nome que o agente pediu, a Fila
  # padrao do bot, a da Empresa e a Fila geral da conta. (A da caixa so' existe numa
  # conversa de verdade.)
  def target_queue(request)
    queues = bot.account.queues.active
    queue_by_name(queues, request[:queue].presence || request[:queueName]) ||
      queues.find_by(id: bot.attendant_setting_id('default_queue_id')) ||
      company_queue ||
      queues.find_by(id: bot.account.helpdesk_default_queue_id)
  end

  def queue_by_name(queues, name)
    wanted = AttendantAgent::Handoff.normalize(name)
    return if wanted.blank?

    queues.detect { |queue| AttendantAgent::Handoff.normalize(queue.name) == wanted }
  end

  def company_queue
    queue = company.try(:default_queue)
    queue if queue&.active?
  end

  def hash_actions(response)
    Array(response[:actions]).grep(Hash)
  end

  def queue_summary(queue)
    queue && { id: queue.id, name: queue.name }
  end

  def limit(value, size)
    value.to_s.strip.presence&.truncate(size)
  end
end
