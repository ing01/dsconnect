require 'rails_helper'

RSpec.describe TicketActivity do
  describe 'associations' do
    it { is_expected.to belong_to(:account) }
    it { is_expected.to belong_to(:ticket) }
    it { is_expected.to belong_to(:user).optional }
  end

  # Regressao: editar uma descricao com mais de 255 caracteres falhava com
  # 'Previous value is too long (maximum is 255 characters)' - a descricao vai
  # para o Historico cortada em 500, e a validacao generica de string barrava.
  describe 'before/after values' do
    it 'accepts the 500-character description snapshot (past the generic 255 limit)' do
      activity = build(:ticket_activity, activity_type: :description_changed,
                                         previous_value: 'a' * 500, new_value: 'b' * 500)

      expect(activity).to be_valid
    end

    it 'still caps absurdly long values' do
      activity = build(:ticket_activity, new_value: 'x' * (described_class::MAX_VALUE_LENGTH + 1))

      expect(activity).not_to be_valid
      expect(activity.errors[:new_value]).to be_present
    end
  end

  describe 'activity_type enum' do
    it {
      expect(subject).to define_enum_for(:activity_type).with_values(
        created: 0,
        status_changed: 1,
        column_changed: 2,
        priority_changed: 3,
        assignee_changed: 4,
        team_changed: 5,
        comment_added: 6,
        resolved: 7,
        reopened: 8,
        closed: 9,
        conversation_linked: 10,
        conversation_unlinked: 11,
        transferred: 12,
        parent_changed: 13,
        child_created: 14,
        merged_ticket: 15,
        merged_into: 16,
        duplicated: 17,
        sla_hours_added: 18,
        cancelled: 19,
        follower_added: 20,
        follower_removed: 21,
        title_changed: 22,
        company_changed: 23,
        contact_changed: 24,
        classified: 25,
        customer_communication_sent: 26,
        category_changed: 27,
        blocked: 28,
        unblocked: 29,
        automation_note: 30,
        imported: 31,
        triaged: 32,
        due_date_changed: 33,
        scheduled_at_changed: 34,
        description_changed: 35,
        complexity_changed: 36,
        assignee_level_changed: 37,
        attachment_added: 38,
        attachment_removed: 39,
        time_entry_added: 40,
        time_entry_removed: 41,
        checklist_item_completed: 42,
        checklist_item_reopened: 43,
        resolution_changed: 44,
        observation_changed: 45,
        conversation_deleted: 46,
        phone_call_changed: 47
      )
    }
  end

  describe '#push_event_data' do
    it 'serializes with a nested user' do
      user = create(:user)
      activity = create(:ticket_activity, user: user, activity_type: :resolved)

      data = activity.push_event_data
      expect(data[:activity_type]).to eq('resolved')
      expect(data[:user]).to eq({ id: user.id, name: user.name, email: user.email })
    end

    it 'serializes a nil user as system-generated' do
      activity = create(:ticket_activity, user: nil)

      expect(activity.push_event_data[:user]).to be_nil
    end
  end
end
