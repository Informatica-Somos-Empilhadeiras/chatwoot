require 'rails_helper'

RSpec.describe 'Outsider announcements (Novidades)', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/outsider/announcements" }
  let(:profiles) { Outsider::Access::Defaults.new(account).ensure! }
  let(:technician_profile) { profiles.find_by(kind: 'technician') }
  let(:agent_profile) { profiles.find_by(kind: 'agent') }

  def create_item(attrs = {})
    post url, params: { announcement: { title: 'ERP em páginas', body: 'Cada ajuste na sua página.', status: 'published',
                                        steps: [{ title: 'Abra o ERP', text: 'No menu', route: 'erp/orcamentos',
                                                  anchor: { selector: '[data-nav-module="OutsiderErp"] > :first-child', label: 'ERP' } }] }
      .merge(attrs) },
              headers: admin.create_new_auth_token, as: :json
    response.parsed_body['item']
  end

  it 'lets only the administrator create' do
    post url, params: { announcement: { title: 'x' } }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)

    item = create_item
    expect(response).to have_http_status(:ok)
    expect(item['steps'].first).to include('title' => 'Abra o ERP', 'route' => 'erp/orcamentos')
    expect(item['steps'].first['anchor']).to include('label' => 'ERP')
  end

  it 'shows a published item to the agent as new until seen, then not again' do
    item = create_item
    get url, headers: agent.create_new_auth_token
    body = response.parsed_body
    expect(body['unseen']).to eq(1)
    expect(body['items'].first).to include('id' => item['id'], 'fresh' => true, 'popup' => true)

    post "#{url}/#{item['id']}/seen", headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['item']).to include('seen' => true, 'fresh' => false, 'popup' => false)

    get url, headers: agent.create_new_auth_token
    expect(response.parsed_body['unseen']).to eq(0)
  end

  it 'keeps drafts and other profiles out of the agent list' do
    create_item(status: 'draft')
    create_item(title: 'Só técnicos', audience_profile_ids: [technician_profile.id])
    create_item(title: 'Para agentes', audience_profile_ids: [agent_profile.id])

    get url, headers: agent.create_new_auth_token
    expect(response.parsed_body['items'].pluck('title')).to eq(['Para agentes'])

    get url, params: { manage: true }, headers: admin.create_new_auth_token
    expect(response.parsed_body['items'].size).to eq(3)
  end

  it 'stops the popup after the period but keeps the item on the page' do
    create_item(starts_on: 10.days.ago.to_date, ends_on: 2.days.ago.to_date)
    get url, headers: agent.create_new_auth_token
    row = response.parsed_body['items'].first
    expect(row).to include('popup' => false, 'fresh' => false)
  end

  it 'counts who saw and shows it again for everyone after reset' do
    item = create_item
    post "#{url}/#{item['id']}/seen", params: { tour: true }, headers: agent.create_new_auth_token, as: :json

    get "#{url}/#{item['id']}", headers: admin.create_new_auth_token
    people = response.parsed_body['item']['people']
    expect(people.find { |row| row['id'] == agent.id }).to include('seen' => true, 'tour_done' => true)
    expect(people.find { |row| row['id'] == admin.id }).to include('seen' => false)

    post "#{url}/#{item['id']}/reset", headers: admin.create_new_auth_token, as: :json
    get url, headers: agent.create_new_auth_token
    expect(response.parsed_body['items'].first).to include('fresh' => true, 'popup' => true)
  end

  it 'accepts an image with steps sent as multipart' do
    file = Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/avatar.png'), 'image/png')
    post url, params: { announcement: { title: 'Com imagem', status: 'published', steps: '[{"title":"Um"}]',
                                        audience_profile_ids: "[#{agent_profile.id}]" }, media: file },
              headers: admin.create_new_auth_token
    item = response.parsed_body['item']
    expect(item['media_kind']).to eq('image')
    expect(item['media_url']).to be_present
    expect(item['steps']).to eq([{ 'title' => 'Um', 'text' => '' }])
    expect(item['audience_profile_ids']).to eq([agent_profile.id])
  end

  it 'refuses a text file as media' do
    file = Rack::Test::UploadedFile.new(StringIO.new('oi'), 'text/plain', original_filename: 'a.txt')
    post url, params: { announcement: { title: 'x' }, media: file }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
  end
end
