require 'rails_helper'

# Marcar pessoas da equipe num comentario interno ou numa mensagem ao cliente:
# elas recebem um aviso, sejam ou nao responsaveis pelo ticket.
RSpec.describe 'Ticket mentions', type: :request do
  let(:account) { create(:account) }
  let(:author) { create(:user, account: account, role: :administrator, name: 'Bruno') }
  let(:ana) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:carla) { create(:user, account: account, role: :agent, name: 'Carla') }
  let(:outsider) { create(:user, account: create(:account), role: :agent) }
  let(:team) { create(:team, account: account) }
  let(:column) { create(:ticket_column, team: team, position: 0) }
  let(:contact) { create(:contact, account: account, email: 'cliente@exemplo.com.br') }
  let(:ticket) { create(:ticket, account: account, team: team, ticket_column: column, contact: contact) }
  let(:base) { "/api/v1/accounts/#{account.id}/tickets/#{ticket.id}" }

  def mentions_of(user)
    user.notifications.where(notification_type: :ticket_mention)
  end

  def comment(ids, content: 'Veja isto, por favor.')
    perform_enqueued_jobs(only: Tickets::MentionNotificationJob) do
      post "#{base}/comments", params: { ticket_comment: { content: content, mentioned_user_ids: ids } },
                               headers: author.create_new_auth_token, as: :json
    end
  end

  def communicate(ids, extra = {})
    perform_enqueued_jobs(only: Tickets::MentionNotificationJob) do
      post "#{base}/customer_communications",
           params: { body: 'Ola, segue o retorno.', notify_customer: false, mentioned_user_ids: ids }.merge(extra),
           headers: author.create_new_auth_token, as: :json
    end
  end

  describe 'in an internal comment' do
    it 'notifies each marked person, even without being assignee or follower' do
      comment([ana.id, carla.id])

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['mentioned_user_ids']).to eq([ana.id, carla.id].sort)
      expect(mentions_of(ana).count).to eq(1)
      expect(mentions_of(carla).count).to eq(1)
      notification = mentions_of(ana).last
      expect(notification.primary_actor).to eq(ticket)
      expect(notification.secondary_actor).to eq(ticket.ticket_comments.last)
      expect(notification.meta).to eq('channel' => 'internal')
    end

    it 'ignores the author, people from other accounts, repeated and unknown ids' do
      comment([author.id, ana.id, ana.id, outsider.id, 999_999])

      expect(response.parsed_body['mentioned_user_ids']).to eq([ana.id])
      expect(Notification.where(notification_type: :ticket_mention).pluck(:user_id)).to eq([ana.id])
    end

    it 'notifies nobody when nobody is marked' do
      expect { comment([]) }.not_to change(Notification, :count)
      expect(response).to have_http_status(:success)
    end

    it 'accepts the ids sent along with a file' do
      perform_enqueued_jobs(only: Tickets::MentionNotificationJob) do
        post "#{base}/comments",
             params: { ticket_comment: { content: 'Segue o arquivo.', mentioned_user_ids: [ana.id.to_s],
                                         attachments: [fixture_file_upload('spec/assets/avatar.png', 'image/png')] } },
             headers: author.create_new_auth_token
      end

      expect(mentions_of(ana).count).to eq(1)
    end

    it 'keeps the mention in the comment list' do
      comment([ana.id])

      get "#{base}/comments", headers: author.create_new_auth_token

      expect(response.body).to include("\"mentioned_user_ids\":[#{ana.id}]")
    end

    it 'removes the notification with the comment' do
      comment([ana.id])

      perform_enqueued_jobs do
        delete "#{base}/comments/#{ticket.ticket_comments.last.id}", headers: author.create_new_auth_token
      end

      expect(mentions_of(ana)).to be_empty
    end

    it 'does nothing for a comment erased before the job ran' do
      post "#{base}/comments", params: { ticket_comment: { content: 'x', mentioned_user_ids: [ana.id] } },
                               headers: author.create_new_auth_token, as: :json
      ticket.ticket_comments.last.destroy!

      expect { perform_enqueued_jobs(only: Tickets::MentionNotificationJob) }.not_to raise_error
      expect(mentions_of(ana)).to be_empty
    end
  end

  describe 'in a message to the customer' do
    it 'notifies the marked people on the customer side' do
      communicate([ana.id])

      expect(response).to have_http_status(:created)
      expect(response.parsed_body['mentioned_user_ids']).to eq([ana.id])
      expect(mentions_of(ana).last.meta).to eq('channel' => 'customer')
    end

    it 'also notifies when the message goes by e-mail, without naming anyone in it' do
      # O mailer so entrega com SMTP configurado, e sem SMTP_ADDRESS o ambiente
      # troca o metodo de entrega (ver customer_communication_service_spec).
      allow_any_instance_of(TicketCustomerMailer).to receive(:smtp_config_set_or_development?).and_return(true) # rubocop:disable RSpec/AnyInstance
      previous = ActionMailer::Base.delivery_method
      ActionMailer::Base.delivery_method = :test
      begin
        communicate([ana.id], notify_customer: true)
      ensure
        ActionMailer::Base.delivery_method = previous
      end

      expect(response.parsed_body['status']).to eq('sent')
      expect(mentions_of(ana).count).to eq(1)
      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq(['cliente@exemplo.com.br'])
      expect(mail.encoded).not_to include(ana.email, 'mentioned_user_ids')
    end

    it 'notifies nobody when the delivery fails' do
      allow(TicketCustomerMailer).to receive(:with).and_raise(StandardError, 'smtp fora')

      communicate([ana.id], notify_customer: true)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(mentions_of(ana)).to be_empty
    end

    it 'does not show the mention to the integration or the customer payloads' do
      communicate([ana.id])
      views = Rails.root.glob('app/views/api/v1/{client,integrations}/**/*.jbuilder')

      expect(views.map(&:read).join).not_to include('mentioned_user_ids')
    end
  end

  describe 'the notification itself' do
    it 'says who marked, previews the text and opens the right side' do
      account.update!(locale: 'pt_BR')
      comment([ana.id], content: 'Confere o NCM?')
      notification = mentions_of(ana).last

      expect(notification.push_message_title).to eq("Marcaram você no ticket ##{ticket.display_id}")
      expect(notification.push_message_body).to eq('Bruno: Confere o NCM?')
      expect(notification.push_target_path).to eq("/app/accounts/#{account.id}/tickets/#{ticket.id}?tab=communication")
      expect(notification.push_event_data[:secondary_actor]).to include(content: 'Confere o NCM?')
    end

    it 'opens the customer side for a customer message and strips the markup' do
      communicate([ana.id], body: '<p>Ola, <strong>tudo certo</strong></p>')
      notification = mentions_of(ana).last

      expect(notification.push_message_body).to eq('Bruno: Ola, tudo certo')
      expect(notification.push_target_path).to end_with('?tab=communication&channel=customer')
    end

    it 'survives the loss of the original text' do
      comment([ana.id])
      notification = mentions_of(ana).last
      TicketComment.where(id: notification.secondary_actor_id).delete_all

      expect(notification.reload.push_message_body).to eq(ticket.title)
    end

    it 'shows up in the notification list of the person' do
      comment([ana.id])

      get "/api/v1/accounts/#{account.id}/notifications", headers: ana.create_new_auth_token

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['data']['payload'].pluck('notification_type')).to include('ticket_mention')
    end

    it 'comes with push on for a new agent' do
      setting = ana.notification_settings.find_by(account_id: account.id)

      expect(setting.push_ticket_mention?).to be(true)
    end

    it 'sends the push to who has it on' do
      expect { comment([ana.id]) }.to have_enqueued_job(Notification::PushNotificationJob)
    end
  end
end
