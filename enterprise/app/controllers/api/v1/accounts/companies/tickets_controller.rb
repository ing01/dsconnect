class Api::V1::Accounts::Companies::TicketsController < Api::V1::Accounts::Companies::BaseController
  before_action :authorize_company_read!

  def index
    # Do maior numero de chamado para o menor: o mais recente primeiro.
    # Mesmo pre-carregamento da listagem do Kanban: o partial do ticket le umas
    # 15 associacoes, e so' 3 vinham carregadas - cada ticket fazia mais de 10
    # consultas, e uma empresa com centenas de tickets levava segundos.
    @tickets = @company.tickets.includes(*TicketListing::LIST_INCLUDES)
                       .order(Arel.sql('tickets.display_id DESC NULLS LAST'), id: :desc)
  end
end
