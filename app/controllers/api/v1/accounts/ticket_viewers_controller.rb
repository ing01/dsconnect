# "Quem esta' vendo" o ticket: o navegador entra (e renova) com POST e sai com DELETE.
class Api::V1::Accounts::TicketViewersController < Api::V1::Accounts::BaseController
  before_action :fetch_ticket

  def create
    render json: { payload: tracker.join(Current.user) }
  end

  def destroy
    tracker.leave(Current.user)
    head :ok
  end

  private

  def fetch_ticket
    @ticket = Current.account.tickets.find(params[:ticket_id])
    authorize @ticket, :show?
  end

  def tracker
    Tickets::ViewerTracker.new(Current.account, @ticket)
  end
end
