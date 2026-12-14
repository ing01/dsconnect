# == Schema Information
#
# Table name: agent_bots
#
#  id                    :bigint           not null, primary key
#  bot_config            :jsonb
#  bot_type              :integer          default("webhook")
#  description           :string
#  name                  :string
#  outgoing_url          :string
#  secret                :string
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  account_id            :bigint
#  conversation_flow_id  :bigint
#
# Indexes
#
#  index_agent_bots_on_account_id            (account_id)
#  index_agent_bots_on_conversation_flow_id  (conversation_flow_id)
#

class AgentBot < ApplicationRecord
  include AccessTokenable
  include Avatarable

  include WebhookSecretable

  scope :accessible_to, lambda { |account|
    account_id = account&.id
    where(account_id: [nil, account_id])
  }

  has_many :agent_bot_inboxes, dependent: :destroy_async
  has_many :inboxes, through: :agent_bot_inboxes
  has_many :messages, as: :sender, dependent: :nullify
  has_many :platform_app_permissibles, as: :permissible, dependent: :destroy
  has_many :assigned_conversations, class_name: 'Conversation',
                                    foreign_key: :assignee_agent_bot_id,
                                    dependent: :nullify,
                                    inverse_of: :assignee_agent_bot
  belongs_to :account, optional: true
  belongs_to :conversation_flow, optional: true
  # attendant: o Agente de atendimento externo (AttendantAgent::*). O DSConnect
  # pergunta a ele o que responder a cada mensagem do cliente e entrega a resposta.
  enum bot_type: { webhook: 0, flow: 1, attendant: 2 }

  ATTENDANT_DEFAULT_TIMEOUT = 30
  ATTENDANT_TIMEOUT_RANGE = (5..120)

  # O token que o agente espera no `Authorization: Bearer` (entregue pela equipe dele).
  encrypts :auth_token if Chatwoot.encryption_configured?

  validates :outgoing_url, length: { maximum: Limits::URL_LENGTH_LIMIT }
  validates :conversation_flow, presence: true, if: :flow?
  validates :outgoing_url, presence: true, if: :attendant?

  def available_name
    name
  end

  def push_event_data(inbox = nil)
    {
      id: id,
      name: name,
      avatar_url: avatar_url || inbox&.avatar_url,
      type: 'agent_bot',
      bot_type: bot_type,
      conversation_flow_id: conversation_flow_id
    }
  end

  def webhook_data
    {
      id: id,
      name: name,
      type: 'agent_bot'
    }
  end

  def system_bot?
    account.nil?
  end

  # Configuracao do Agente de atendimento (em `bot_config`):
  #   timeout_seconds  - quanto esperar a resposta (o agente junta mensagens por ~4s e depois consulta a IA)
  #   default_queue_id - para onde vai o chat quando o agente pede uma fila que nao existe, ou falha
  #   holding_queue_id - fila em que o chat fica enquanto o agente atende (ex.: "IA & Triagem"), so
  #                      para a equipe ver de onde veio; nao distribui (Queues::DistributionService)
  #   handoff_column_id - Estagio (da mesma Mesa) para onde o chamado vai quando o agente pede uma pessoa
  #   ticket_team_id / ticket_column_id - Mesa e Estagio dos chamados que o DSConnect abre pelo agente
  def attendant_timeout
    value = bot_config['timeout_seconds'].to_i
    value.positive? ? value.clamp(ATTENDANT_TIMEOUT_RANGE) : ATTENDANT_DEFAULT_TIMEOUT
  end

  def attendant_setting_id(key)
    bot_config[key].presence&.to_i
  end
end

AgentBot.include_mod_with('Audit::AgentBot')
