# Pergunta ao Agente de atendimento o que responder a uma mensagem do cliente e aplica a
# resposta. Varias mensagens seguidas do mesmo chat viram varias chamadas ao mesmo tempo:
# o agente junta e so' a ultima volta com texto, entao nenhuma cancela a outra.
#
# Sem nova tentativa de proposito: repetir a chamada poderia responder o cliente duas vezes.
# Se o agente falhar (fora do ar, tempo esgotado, erro), a conversa vai para a fila, para o
# cliente nao ficar sem resposta.
class AttendantAgent::ReplyJob < ApplicationJob
  queue_as :medium

  # As notas internas saem no idioma da conta.
  def perform(message)
    I18n.with_locale(message.conversation.account.locale) { reply(message) }
  end

  private

  def reply(message)
    conversation = Conversation.find(message.conversation_id)
    bot = AttendantAgent::Holding.claim(conversation)
    return if bot.blank?

    response = ask_agent(bot, message)
    conversation.reload
    AttendantAgent::ResponseHandler.new(
      conversation: conversation, bot: bot, response: response, held: AttendantAgent::Holding.holding?(conversation)
    ).perform
  rescue AttendantAgent::Client::Error => e
    Rails.logger.warn("[AttendantAgent] conversa #{conversation.id}: #{e.message}")
    hand_off_after_failure(conversation, bot, e.message)
  rescue StandardError => e
    raise if conversation.nil? || bot.nil?

    ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
    hand_off_after_failure(conversation, bot, e.message)
  end

  # As imagens vao antes, para a resposta desta mensagem ja' considerar o print. Os
  # audios vao como texto (transcritos), dentro da propria mensagem.
  def ask_agent(bot, message)
    transcripts = AttendantAgent::Audios.new(message: message).perform
    unread = AttendantAgent::Images.new(bot: bot, message: message).perform.reject { |attachment| transcripts.key?(attachment) }
    payload = AttendantAgent::PayloadBuilder.new(message: message, unread_attachments: unread,
                                                 audio_transcripts: transcripts.values).perform
    AttendantAgent::Client.new(bot).send_message(payload)
  end

  def hand_off_after_failure(conversation, bot, error)
    AttendantAgent::Handoff.new(
      conversation: conversation.reload, bot: bot,
      reason: I18n.t('conversations.attendant_agent.failed', error: error)
    ).perform
  end
end
