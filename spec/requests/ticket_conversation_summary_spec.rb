require 'rails_helper'

RSpec.describe 'Ticket conversation summary', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:column) { create(:ticket_column, team: create(:team, account: account)) }
  let(:ticket) { create(:ticket, account: account, team: column.team, ticket_column: column) }
  let(:summary_service) { instance_double(Captain::TicketSummaryService) }

  before do
    Redis::Alfred.delete("TICKET_SUMMARY::#{ticket.id}:#{admin.id}")
    allow(Captain::TicketSummaryService).to receive(:new).and_return(summary_service)
  end

  def ask(waiting: false)
    post "/api/v1/accounts/#{account.id}/tickets/#{ticket.id}/summarize_conversation",
         params: { waiting: waiting }, headers: admin.create_new_auth_token, as: :json
    response.parsed_body
  end

  it 'answers at once and delivers the summary to whoever is waiting' do
    allow(summary_service).to receive(:perform).and_return(message: 'Resumo', title: 'Titulo')

    expect { expect(ask).to eq('pending' => true) }.to have_enqueued_job(Tickets::ConversationSummaryJob).once
    expect { ask(waiting: true) }.not_to have_enqueued_job(Tickets::ConversationSummaryJob)

    Tickets::ConversationSummaryJob.perform_now(ticket, admin)

    expect(ask(waiting: true)).to eq('message' => 'Resumo', 'title' => 'Titulo')
  end

  it 'passes the reason on when the AI fails' do
    allow(summary_service).to receive(:perform).and_return(error: 'sem credito')

    ask
    Tickets::ConversationSummaryJob.perform_now(ticket, admin)

    expect(ask(waiting: true)).to eq('error' => 'sem credito')
    expect(response).to have_http_status(:unprocessable_entity)
  end
end
