require 'rails_helper'

RSpec.describe ConversationTicketDeletionTrail do
  let(:account) { create(:account) }
  let(:column) { create(:ticket_column, team: create(:team, account: account)) }
  let(:ticket) { create(:ticket, account: account, team: column.team, ticket_column: column) }
  let(:inbox) { create(:inbox, account: account, name: 'Whatsapp Suporte') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:agent) { create(:user, account: account, role: :agent) }

  before { create(:ticket_conversation, ticket: ticket, conversation: conversation) }

  describe 'quando a conversa vinculada e apagada' do
    it 'deixa no ticket a atividade com o numero, a caixa e quem apagou' do
      display_id = conversation.display_id
      Current.user = agent

      conversation.destroy!

      activity = ticket.ticket_activities.find_by(activity_type: :conversation_deleted)
      expect(activity).to be_present
      expect(activity.new_value).to eq("##{display_id}")
      expect(activity.user).to eq(agent)
      expect(activity.meta.dig('details', 'Caixa de entrada')).to eq('Whatsapp Suporte')
    ensure
      Current.reset
    end

    it 'nao impede a exclusao se o registro falhar' do
      allow_any_instance_of(Ticket).to receive(:log_activity!).and_raise(StandardError, 'boom') # rubocop:disable RSpec/AnyInstance

      expect { conversation.destroy! }.not_to raise_error
      expect(Conversation.exists?(conversation.id)).to be(false)
    end
  end

  describe 'Ticket#origin_conversation_info' do
    it 'e nil enquanto houver conversa vinculada' do
      expect(ticket.reload.origin_conversation_info).to be_nil
    end

    it 'devolve o chat de origem depois que a conversa foi apagada' do
      display_id = conversation.display_id
      conversation.destroy!
      ticket.ticket_conversations.reload.destroy_all

      info = ticket.reload.origin_conversation_info

      expect(info).to eq(display_id: display_id, inbox_name: 'Whatsapp Suporte', removed: 'deleted')
    end

    it 'diz que foi desvinculada quando alguem desfez o vinculo' do
      ticket.ticket_conversations.find_by(conversation_id: conversation.id).destroy!

      expect(ticket.reload.origin_conversation_info).to include(removed: 'unlinked')
    end

    it 'e nil para um ticket que nunca teve conversa' do
      other = create(:ticket, account: account, team: column.team, ticket_column: column)

      expect(other.origin_conversation_info).to be_nil
    end
  end
end
