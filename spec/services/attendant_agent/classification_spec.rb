require 'rails_helper'

RSpec.describe AttendantAgent::Classification do
  let(:account) { create(:account, locale: 'pt_BR') }
  let(:bot) { create(:agent_bot, account: account, name: 'Duda', bot_type: :attendant, outgoing_url: 'http://agente.test') }
  let(:conversation) { create(:conversation, account: account, priority: :low).reload }

  it 'signs the priority activity with the bot name and translated priorities' do
    I18n.with_locale(:pt_BR) do
      described_class.new(conversation: conversation, bot: bot, data: { 'priority' => 'high' }).apply
    end

    expect(Conversations::ActivityMessageJob).to have_been_enqueued.with(
      conversation, hash_including(content: 'Duda mudou a prioridade de Baixa para Alta')
    )
  end
end
