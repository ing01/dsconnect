require 'rails_helper'

# Contato que atua em mais de uma Empresa: tirar uma (ou todas) pela tela do contato.
RSpec.describe 'Contato: remover Empresa', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let!(:metaldomado) { create(:company, name: 'Metaldomado', account: account) }
  let!(:outra) { create(:company, name: 'Outra', account: account) }
  let!(:contact) { create(:contact, account: account, company_id: metaldomado.id) }

  before do
    account.enable_features!(:companies)
    contact.sync_companies!([metaldomado.id, outra.id])
  end

  def update_contact(params)
    patch "/api/v1/accounts/#{account.id}/contacts/#{contact.id}", params: params, headers: admin.create_new_auth_token
  end

  it 'remove uma Empresa e a outra vira a principal' do
    update_contact(company_ids: [outra.id])

    expect(response).to have_http_status(:success)
    expect(contact.reload.company_ids).to eq([outra.id])
    expect(contact.company_id).to eq(outra.id)
  end

  it 'remove todas as Empresas (envio em branco, como a tela faz)' do
    update_contact(company_ids: [''])

    expect(response).to have_http_status(:success)
    expect(contact.reload.company_ids).to be_empty
    expect(contact.company_id).to be_nil
  end
end
