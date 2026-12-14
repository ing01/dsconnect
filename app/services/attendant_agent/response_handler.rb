# O que o DSConnect faz com a resposta do Agente de atendimento:
#   classification           - prioridade e complexidade (ver AttendantAgent::Classification).
#   reply (texto)            - envia ao cliente, como mensagem do bot. Vazio/nulo: nao envia nada
#                              (normal quando o cliente mandou varias mensagens seguidas).
#   actions[type=ticket]     - liga o chamado ja aberto ao chat, ou abre o que ficou pendente.
#   handoff.required = true  - passa a conversa para a fila indicada, mesmo com reply vazio.
#   actions[type=handoff, status=pending] - o mesmo handoff (o agente nao tem API de transferencia).
#
# meta.guardrail / meta.understood ficam gravados na mensagem, para o relatorio de
# atendimentos da IA saber quando ela nao entendeu o cliente.
#
# `held` diz se a conversa ainda estava com o agente quando a resposta chegou: se um
# atendente assumiu nesse meio tempo, nada vai ao cliente e nao ha handoff - so' o
# vinculo/abertura de chamado, que nao atrapalha o atendimento humano.
class AttendantAgent::ResponseHandler
  pattr_initialize [:conversation!, :bot!, :response!, :held!]

  def perform
    data = response.to_h.with_indifferent_access
    actions = Array(data[:actions]).select { |action| action.is_a?(Hash) }.map(&:with_indifferent_access)

    post_reply(data[:reply]) if held
    ticket_actions = AttendantAgent::TicketActions.new(conversation: conversation, bot: bot)
    actions.select { |action| action[:type].to_s == 'ticket' }.each { |action| ticket_actions.apply(action) }
    classify_and_handoff(data, actions) if held
  end

  private

  # A classificacao vem antes: quem pegar a conversa ja' a encontra classificada.
  def classify_and_handoff(data, actions)
    AttendantAgent::Classification.new(conversation: conversation, bot: bot, data: data[:classification]).apply
    handoff(data, actions)
  end

  def post_reply(reply)
    text = reply.is_a?(Hash) ? reply['text'] : reply
    return if text.blank?

    conversation.messages.create!(
      account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :outgoing,
      sender: bot, content: text.to_s, content_attributes: signal_attributes
    )
  end

  def signals
    meta = response.to_h.with_indifferent_access[:meta]
    return {} unless meta.is_a?(Hash)

    meta.with_indifferent_access.slice(:guardrail, :understood).to_h.compact.symbolize_keys
  end

  def signal_attributes
    signals.present? ? { attendant_agent: signals } : {}
  end

  def handoff(data, actions)
    request = handoff_request(data, actions)
    return if request.nil?

    AttendantAgent::Handoff.new(
      conversation: conversation, bot: bot,
      queue_name: request[:queue].presence || request[:queueName], reason: request[:reason], signals: signals
    ).perform
  end

  def handoff_request(data, actions)
    handoff = data[:handoff]
    return handoff.with_indifferent_access if handoff.is_a?(Hash) && ActiveModel::Type::Boolean.new.cast(handoff[:required])

    actions.find { |action| action[:type].to_s == 'handoff' && action[:status].to_s == 'pending' }
  end
end
