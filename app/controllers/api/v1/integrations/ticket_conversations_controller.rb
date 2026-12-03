# O vinculo chamado <-> conversa (o mesmo da tela do ticket), pela API de Integracao.
# `conversation_id` e' o id da conversa - o `chatId` que o DSConnect manda ao Agente de
# atendimento. Conversa ou chamado de outra conta: 404.
#   GET    /tickets/:ticket_id/conversations
#   POST   /tickets/:ticket_id/conversations   { "conversation_id": 123 }  (repetir nao duplica)
#   DELETE /tickets/:ticket_id/conversations/:conversation_id
class Api::V1::Integrations::TicketConversationsController < Api::V1::Integrations::BaseController
  before_action :set_ticket

  def index
    render json: { payload: @ticket.conversations.includes(:inbox).order(:id).map { |conversation| conversation_json(conversation) } }
  end

  def create
    conversation = current_account.conversations.find(params.require(:conversation_id))
    link = TicketConversation.find_or_create_by!(ticket: @ticket, conversation: conversation) do |new_link|
      new_link.account_id = current_account.id
    end
    render json: conversation_json(conversation), status: link.previously_new_record? ? :created : :ok
  end

  def destroy
    @ticket.ticket_conversations.find_by!(conversation_id: params[:id]).destroy!
    head :no_content
  end

  private

  def set_ticket
    @ticket = current_account.tickets.find(params[:ticket_id])
  end

  def conversation_json(conversation)
    {
      id: conversation.id,
      display_id: conversation.display_id,
      status: conversation.status,
      inbox: conversation.inbox&.name,
      contact_id: conversation.contact_id
    }
  end
end
