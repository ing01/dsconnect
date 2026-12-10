# Roda o teste do playground (AttendantAgent::Playground) fora da requisicao: o agente
# pode levar mais de 15 s, e em producao o rack-timeout corta a requisicao nesse ponto.
# O resultado fica no Redis (compartilhado entre os containers) e a tela o busca em
# Api::V1::Accounts::AgentBotsController#playground_result.
class AttendantAgent::PlaygroundJob < ApplicationJob
  queue_as :high

  RESULT_TTL = 10.minutes.to_i

  def self.result_key(bot_id, user_id, request_id)
    "attendant_playground:#{bot_id}:#{user_id}:#{request_id}"
  end

  def self.write_result(key, value)
    Redis::Alfred.setex(key, value.to_json, RESULT_TTL)
  end

  def self.read_result(key)
    raw = Redis::Alfred.get(key)
    raw.present? ? JSON.parse(raw) : nil
  end

  def perform(key, bot_id, user_id, attributes)
    bot = AgentBot.find(bot_id)
    user = User.find(user_id)
    company = bot.account.companies.find_by(id: attributes['company_id']) if attributes['company_id'].present?
    data = AttendantAgent::Playground.new(
      bot: bot, user: user, session_id: attributes['session_id'], company: company,
      text: attributes['text'], history: attributes['history']
    ).perform
    self.class.write_result(key, { status: 'done', data: data })
  rescue AttendantAgent::Client::Error => e
    self.class.write_result(key, { status: 'error', error: e.message })
  rescue StandardError => e
    Rails.logger.error("[AttendantAgent::PlaygroundJob] #{e.class}: #{e.message}")
    self.class.write_result(key, { status: 'error', error: "erro interno (#{e.class})" })
  end
end
