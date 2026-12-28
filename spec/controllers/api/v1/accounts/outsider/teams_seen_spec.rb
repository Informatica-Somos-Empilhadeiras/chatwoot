require 'rails_helper'

RSpec.describe 'Outsider área Teams: visto (✓✓)', type: :request do
  let(:account) { create(:account) }
  let(:technician) { create(:user, account: account, role: :agent) }
  let(:colleague) { create(:user, account: account, role: :agent) }
  let(:members) { [%w[ms-tec Mateus], %w[ms-ana Ana], %w[ms-fora Cliente]].map { |id, name| { 'id' => id, 'name' => name } } }
  let(:link) { teams_link(technician, 'ms-tec') }
  let(:thread) { link.threads.create!(kind: 'chat', chat_type: 'group', chat_id: 'chat-1', title: 'Oficina', members: members) }
  let(:path) { "/api/v1/accounts/#{account.id}/outsider/teams_threads/#{thread.id}/seen" }

  def teams_link(user, ms_id)
    Outsider::TeamsLink.create!(account: account, user: user, ms_user_id: ms_id, display_name: user.name, access_token: "token-#{ms_id}",
                                refresh_token: 'refresh', token_expires_at: 1.hour.from_now)
  end

  def seen
    get path, headers: technician.create_new_auth_token, as: :json
    response.parsed_body
  end

  before { Redis::Alfred.scan_each(match: 'outsider:teams:seen:*') { |key| Redis::Alfred.delete(key) } }

  it 'usa a leitura do colega conectado e deixa de fora quem não conectou' do
    teams_link(colleague, 'ms-ana')
    asked = stub_request(:get, %r{graph.microsoft.com/v1.0/me/chats}).with(headers: { 'Authorization' => 'Bearer token-ms-ana' }).to_return(
      status: 200, headers: { 'Content-Type' => 'application/json' },
      body: { value: [{ id: 'chat-1', viewpoint: { lastMessageReadDateTime: '2026-12-28T10:00:00Z' } }] }.to_json
    )

    expect(seen).to include('people' => [include('id' => 'ms-ana', 'read_at' => '2026-12-28T10:00:00.000Z')],
                            'unknown' => [{ 'id' => 'ms-fora', 'name' => 'Cliente' }])
    seen
    expect(asked).to have_been_requested.once
  end

  it 'quem respondeu leu o que veio antes, mesmo sem ter conectado' do
    thread.messages.create!(mine: false, sender_ms_id: 'ms-fora', sender_name: 'Cliente', content: 'ok', sent_at: Time.zone.parse('2026-12-28 09:00'))

    expect(seen['people'].pluck('id')).to eq(['ms-fora'])
  end

  it 'canal não tem visto' do
    thread.update!(kind: 'channel', channel_id: 'canal', team_id: 'time')

    expect(seen).to eq('people' => [], 'unknown' => [])
  end
end
