require 'rails_helper'

# O ticket de atendimento por telefone (Suporte): a marca, o filtro que a encontra
# e o registro no Historico. O que interessa e' o contrato com a tela.
RSpec.describe 'Ticket phone call flag', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:team) { create(:team, account: account) }
  let(:column) { create(:ticket_column, team: team, position: 0) }
  let(:category) { team.ticket_categories.first }
  let(:company) { create(:company, account: account) }
  let(:contact) { create(:contact, account: account, company: company) }

  def auth
    administrator.create_new_auth_token
  end

  def create_ticket(extra = {})
    post "/api/v1/accounts/#{account.id}/tickets",
         params: { ticket: { title: 'Ligar para o cliente', description: 'detalhes', priority: 'high',
                             company_id: company.id, contact_id: contact.id, team_id: team.id,
                             ticket_column_id: column.id, ticket_category_id: category.id }.merge(extra) },
         headers: auth, as: :json
  end

  describe 'opening a ticket' do
    it 'is not a phone call by default' do
      create_ticket

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['phone_call']).to be(false)
    end

    it 'saves the flag when the form sends it' do
      create_ticket(phone_call: true)

      expect(response.parsed_body['phone_call']).to be(true)
      expect(Ticket.find(response.parsed_body['id'])).to be_phone_call
    end

    it 'records the flag on the creation activity' do
      create_ticket(phone_call: true)

      activity = Ticket.find(response.parsed_body['id']).ticket_activities.created.last
      expect(activity.meta['phone_call']).to be(true)
    end

    it 'leaves the flag out of the creation activity when it is not a phone call' do
      create_ticket

      activity = Ticket.find(response.parsed_body['id']).ticket_activities.created.last
      expect(activity.meta).not_to have_key('phone_call')
    end
  end

  describe 'changing the flag' do
    let(:ticket) { create(:ticket, account: account, ticket_column: column, team: team) }

    def update(attributes)
      patch "/api/v1/accounts/#{account.id}/tickets/#{ticket.id}",
            params: { ticket: attributes }, headers: auth, as: :json
    end

    it 'flags and unflags the ticket' do
      update(phone_call: true)
      expect(ticket.reload).to be_phone_call

      update(phone_call: false)
      expect(ticket.reload).not_to be_phone_call
    end

    it 'writes the change in the history, with who did it' do
      Current.user = administrator

      expect { update(phone_call: true) }
        .to change { ticket.ticket_activities.phone_call_changed.count }.by(1)

      activity = ticket.ticket_activities.phone_call_changed.last
      expect(activity).to have_attributes(previous_value: 'false', new_value: 'true')
    end

    it 'does not write to the history when the value stays the same' do
      expect { update(phone_call: false, title: 'Outro titulo') }
        .not_to(change { ticket.ticket_activities.phone_call_changed.count })
    end
  end

  describe 'GET /tickets?phone_call=' do
    let!(:ligacao) { create(:ticket, account: account, ticket_column: column, team: team, phone_call: true) }
    let!(:normal) { create(:ticket, account: account, ticket_column: column, team: team) }

    def listar(params)
      get "/api/v1/accounts/#{account.id}/tickets", params: params, headers: auth, as: :json
      response.parsed_body['payload'].pluck('id')
    end

    it 'returns only the phone call tickets' do
      ids = listar({ phone_call: true })

      expect(ids).to include(ligacao.id)
      expect(ids).not_to include(normal.id)
    end

    it 'returns only the others when asked for the opposite' do
      ids = listar({ phone_call: false })

      expect(ids).to include(normal.id)
      expect(ids).not_to include(ligacao.id)
    end

    # A garantia de que o filtro novo nao mexeu na listagem de sempre.
    it 'returns both when the filter is absent' do
      expect(listar({})).to include(ligacao.id, normal.id)
    end

    it 'shows the flag in the payload, so the card can draw the badge' do
      get "/api/v1/accounts/#{account.id}/tickets", params: {}, headers: auth, as: :json

      by_id = response.parsed_body['payload'].index_by { |ticket| ticket['id'] }
      expect(by_id[ligacao.id]['phone_call']).to be(true)
      expect(by_id[normal.id]['phone_call']).to be(false)
    end
  end

  describe 'the history labels' do
    it 'writes Sim/Nao for the flag change' do
      ticket = create(:ticket, account: account, ticket_column: column, team: team)
      activity = ticket.ticket_activities.create!(
        account: account, activity_type: :phone_call_changed, previous_value: 'false', new_value: 'true'
      )

      labels = Tickets::ActivityLabeler.new([activity]).labels_for(activity)

      expect(labels).to include(previous_label: 'Não', new_label: 'Sim')
    end
  end

  # O apontamento de tempo da ligacao: a categoria so' vale no ticket marcado.
  describe 'phone call time entries' do
    let(:ticket) { create(:ticket, account: account, ticket_column: column, team: team) }

    def apontar(category)
      post "/api/v1/accounts/#{account.id}/tickets/#{ticket.id}/time_entries",
           params: { ticket_time_entry: { category: category, hours: 0.5, worked_on: Time.zone.today.to_s } },
           headers: auth, as: :json
    end

    it 'records the call time on a phone call ticket' do
      ticket.update!(phone_call: true)

      expect { apontar('ligacao') }.to change { ticket.ticket_time_entries.where(category: 'ligacao').count }.by(1)
      expect(response).to have_http_status(:success)
    end

    it 'refuses the call category on an ordinary ticket' do
      expect { apontar('ligacao') }.not_to(change { ticket.ticket_time_entries.count })
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'still accepts the other categories on an ordinary ticket' do
      expect { apontar('implantacao') }.to change { ticket.ticket_time_entries.count }.by(1)
    end
  end
end
