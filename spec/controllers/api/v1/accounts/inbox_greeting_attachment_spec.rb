require 'rails_helper'

RSpec.describe 'Anexo da Mensagem de Saudacao da caixa', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:url) { "/api/v1/accounts/#{account.id}/inboxes/#{inbox.id}/greeting_attachment" }

  def upload(name, content_type, user: admin)
    post url, params: { greeting_attachment: fixture_file_upload(Rails.root.join('spec/assets', name), content_type) },
              headers: user.create_new_auth_token
  end

  it 'sobe o video e devolve a caixa com ele' do
    upload('sample.mp4', 'video/mp4')

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.dig('greeting_attachment', 'filename')).to eq('sample.mp4')
    expect(inbox.reload.greeting_attachment).to be_attached
  end

  it 'recusa tipo de arquivo fora da lista e mantem o anterior' do
    upload('sample.mp4', 'video/mp4')
    upload('contacts.csv', 'text/csv')

    expect(response).to have_http_status(:unprocessable_entity)
    expect(inbox.reload.greeting_attachment.filename.to_s).to eq('sample.mp4')
  end

  it 'remove o anexo' do
    upload('sample.mp4', 'video/mp4')

    delete url, headers: admin.create_new_auth_token

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['greeting_attachment']).to be_nil
    expect(inbox.reload.greeting_attachment).not_to be_attached
  end

  it 'nao deixa agente trocar o anexo' do
    upload('sample.mp4', 'video/mp4', user: agent)

    expect(response).to have_http_status(:unauthorized)
  end
end
