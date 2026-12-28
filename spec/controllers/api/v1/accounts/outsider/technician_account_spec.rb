require 'rails_helper'

RSpec.describe 'Outsider: conta Técnico e favoritos do telefone', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base) { "/api/v1/accounts/#{account.id}/outsider" }
  let(:settings) { Outsider::Voice::Settings.new(account.reload) }

  before do
    Outsider::Voice::Settings.new(account).update(
      'enabled' => true, 'ws_url' => 'wss://voz.exemplo.com.br/ws', 'numbers' => [{ 'number' => '6232345678', 'state' => 'GO' }],
      'agents' => { agent.id.to_s => { 'extension' => '201', 'state' => 'GO', 'enabled' => true } }
    )
  end

  def create_technician
    person = { name: 'Mateus Souza', email: 'mateus@exemplo.com.br', type: 'technician', extension: '231', number: '6232345678', inbound: true }
    post "#{base}/access_people", headers: admin.create_new_auth_token, as: :json, params: person
    expect(response).to have_http_status(:ok)
    User.find(response.parsed_body['id'])
  end

  def outbound(extension)
    router = Outsider::Voice::Router.new(Outsider::Voice::Settings.new(account.reload))
    router.outbound(linkedid: SecureRandom.hex(4), extension: extension, number: '62999998888')
  end

  it 'nasce só com ligações internas, mesmo com um perfil guardado antes da regra' do
    Outsider::Access::Defaults.new(account).ensure!
    profile = Outsider::AccessProfile.find_by!(account_id: account.id, kind: 'technician')
    profile.update!(permissions: profile.permissions.merge('phone_outbound' => 'use'))

    technician = create_technician
    get "#{base}/access", headers: technician.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('kind' => 'technician', 'home' => 'phone')
    expect(response.parsed_body['screens']).to include('phone' => 'use', 'phone_outbound' => 'none', 'teams' => 'use', 'conversations' => 'none',
                                                       'crm' => 'none', 'erp' => 'none')

    get "#{base}/voice/me", headers: technician.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('enabled' => true, 'extension' => '231', 'outbound' => false, 'lines' => [])
    expect(outbound('231')).to eq('')
    expect(outbound('201')).to be_present
    expect(settings.agent_for(technician.id)).to include('number' => nil, 'inbound' => false)
  end

  it 'troca agente por técnico e de volta' do
    headers = admin.create_new_auth_token
    patch "#{base}/access_people/#{agent.id}", headers: headers, as: :json, params: { type: 'technician', extension: '205' }
    expect(response).to have_http_status(:no_content)
    expect(settings.agent_for(agent.id)).to include('extension' => '205', 'inbound' => false)
    expect(outbound('205')).to eq('')

    patch "#{base}/access_people/#{agent.id}", headers: headers, as: :json, params: { type: 'agent' }
    expect(Outsider::Voice::Settings.new(account.reload).agent_for(agent.id)).to include('extension' => '205', 'inbound' => true)
    expect(outbound('205')).to be_present

    patch "#{base}/access_people/#{agent.id}", headers: headers, as: :json, params: { type: 'administrator' }
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'dá os perfis para a janela de criar conta e guarda a função personalizada do agente', if: ChatwootApp.enterprise? do
    role = account.custom_roles.create!(name: 'Relatórios', permissions: ['report_manage'])
    headers = admin.create_new_auth_token
    get "#{base}/access_people", headers: headers, as: :json
    expect(response.parsed_body['profiles'].map { |row| row.values_at('kind', 'technician') }).to eq([['agent', false], ['technician', true]])

    person = { name: 'Rita Alves', email: 'rita@exemplo.com.br', type: 'agent', custom_role_id: role.id }
    post "#{base}/access_people", headers: headers, as: :json, params: person
    expect(account.account_users.find_by!(user_id: response.parsed_body['id']).custom_role).to eq(role)

    post "#{base}/access_people", headers: headers, as: :json, params: person
    expect(response.parsed_body['error']).to eq('email')
  end

  it 'guarda os favoritos por pessoa, sem repetir o mesmo número' do
    headers = agent.create_new_auth_token
    contact = create(:contact, account: account, name: 'Votorantim', phone_number: '+5562999998888')
    post "#{base}/phone_favorites", headers: headers, as: :json,
                                    params: { items: [{ number: '62 99999-8888', name: 'Marcos' }, { number: '202', name: 'Juliana' },
                                                      { number: '5562999998888', name: 'De novo' }] }
    expect(response.parsed_body['favorites'].map { |row| row.slice('number', 'name') })
      .to eq([{ 'number' => '62999998888', 'name' => contact.name }, { 'number' => '202', 'name' => 'Juliana' }])

    post "#{base}/phone_favorites", headers: headers, as: :json, params: { number: '201', name: 'x' }
    expect(response.parsed_body['favorites'].last).to include('number' => '201', 'name' => agent.name, 'extension' => true)

    delete "#{base}/phone_favorites/remove", headers: headers, params: { number: '+55 62 99999-8888' }
    expect(response.parsed_body['favorites'].pluck('number')).to eq(%w[202 201])

    get "#{base}/phone_favorites", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['favorites']).to eq([])
  end
end
