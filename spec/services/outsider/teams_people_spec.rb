require 'rails_helper'

RSpec.describe 'Outsider área Teams: conversa nova com alguém da empresa', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { agent.create_new_auth_token }
  let(:json) { { 'Content-Type' => 'application/json' } }
  let(:graph) { 'https://graph.microsoft.com/v1.0' }
  let(:url) { "/api/v1/accounts/#{account.id}/outsider/teams_people" }
  let(:me) { SecureRandom.uuid }
  let(:joao) { SecureRandom.uuid }
  let!(:link) do
    Outsider::TeamsLink.create!(account: account, user: agent, ms_user_id: me, ms_tenant_id: SecureRandom.uuid, display_name: 'Agente',
                                access_token: 'token', refresh_token: 'refresh', token_expires_at: 1.hour.from_now)
  end
  let(:directory) { stub_request(:get, %r{\A#{Regexp.escape(graph)}/users\?.*accountEnabled}) }

  def person(name, email, id: SecureRandom.uuid, **extra)
    { id: id, displayName: name, mail: email, userPrincipalName: email }.merge(extra)
  end

  def reply(body, status: 200)
    { status: status, headers: json, body: body.to_json }
  end

  before do
    first = [person('Maria João Lima', 'maria@somos.test'), person('João da Silva', 'joao@somos.test', id: joao)]
    directory.to_return(reply({ 'value' => first, '@odata.nextLink' => "#{graph}/users-pagina-2" }))
    stub_request(:get, "#{graph}/users-pagina-2").to_return(
      reply({ value: [person('Agente', 'agente@somos.test', id: me),
                      person('Técnico sem e-mail', nil, userPrincipalName: 'tecnico@somos.test'),
                      person('Cliente', 'cliente@fora.test', userPrincipalName: 'cliente_fora.test#EXT#@somos.test')] })
    )
  end

  it 'lista a empresa em ordem alfabética, sem a própria pessoa nem convidados de fora' do
    get url, headers: headers
    expect(response.parsed_body['payload'].pluck('name', 'email')).to eq(
      [['João da Silva', 'joao@somos.test'], ['Maria João Lima', 'maria@somos.test'], ['Técnico sem e-mail', 'tecnico@somos.test']]
    )
    expect(response.parsed_body['more']).to be(false)
    expect(response.parsed_body['payload'][0]['photo']).to start_with('/outsider/teams/photo?t=')
  end

  it 'procura sem acento e em qualquer ordem, perguntando à Microsoft uma vez só' do
    { 'joao' => ['João da Silva', 'Maria João Lima'], 'SILVA joao' => ['João da Silva'], 'maria@' => ['Maria João Lima'],
      'ninguem' => [] }.each do |text, names|
      get url, params: { q: text }, headers: headers
      expect(response.parsed_body['payload'].pluck('name')).to eq(names)
    end
    expect(directory).to have_been_requested.once
  end

  it 'quando a Microsoft recusa o filtro de contas ativas, usa a lista inteira' do
    stub_request(:get, /accountEnabled/).to_return(reply({ error: { code: 'Authorization_RequestDenied' } }, status: 403))
    stub_request(:get, "#{graph}/users?$select=id,displayName,mail,userPrincipalName&$top=999")
      .to_return(reply({ value: [person('João da Silva', 'joao@somos.test')] }))
    get url, headers: headers
    expect(response.parsed_body['payload'].pluck('name')).to eq(['João da Silva'])
  end

  it 'avisa quando falta permissão, quando a Microsoft não responde e quando o Teams não está conectado' do
    stub_request(:get, %r{\A#{Regexp.escape(graph)}/users}).to_return(reply({ error: { code: 'x' } }, status: 403))
    get url, headers: headers
    expect(response.parsed_body['error']).to eq('people_denied')

    stub_request(:get, %r{\A#{Regexp.escape(graph)}/users}).to_return(reply({}, status: 503))
    get url, headers: headers
    expect(response.parsed_body['error']).to eq('people_failed')

    link.update!(status: 'reconnect')
    get url, headers: headers
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq('not_connected')
  end

  it 'abre o chat com quem nunca conversou, e de novo não pede à Microsoft' do
    create_chat = stub_request(:post, "#{graph}/chats").to_return(reply({ id: '19:novo', chatType: 'oneOnOne' }, status: 201))
    stub_request(:get, %r{/chats/19(:|%3A)novo/messages}).to_return(reply({ value: [] }))
    2.times do
      post "#{url}/#{joao}/chat", headers: headers
      expect(response).to have_http_status(:ok)
    end

    expect(response.parsed_body).to include('title' => 'João da Silva', 'chat_type' => 'oneOnOne', 'peer_id' => joao, 'last_message_at' => nil)
    expect(link.threads.pluck(:chat_id)).to eq(['19:novo'])
    expect(create_chat.with do |request|
      JSON.parse(request.body)['members'].pluck('user@odata.bind') == [me, joao].map { |id| "#{graph}/users('#{id}')" }
    end).to have_been_requested.once
  end

  it 'traz em silêncio o que as duas pessoas já tinham conversado no Teams' do
    stub_request(:post, "#{graph}/chats").to_return(reply({ id: '19:antigo', chatType: 'oneOnOne' }, status: 201))
    stub_request(:get, %r{/chats/19(:|%3A)antigo/messages}).to_return(
      reply({ value: [{ id: '1', messageType: 'message', createdDateTime: '2026-05-01T12:00:00Z', body: { contentType: 'text', content: 'Oi!' },
                        from: { user: { id: joao, displayName: 'João da Silva' } } }] })
    )
    post "#{url}/#{joao}/chat", headers: headers
    expect(response.parsed_body).to include('last_message_preview' => 'Oi!', 'unread_count' => 0)
    expect(link.threads.sole.messages.pluck(:content)).to eq(['Oi!'])
  end

  it 'não abre com quem não é da empresa, e avisa quando o Teams recusa' do
    post "#{url}/#{SecureRandom.uuid}/chat", headers: headers
    expect(response).to have_http_status(:not_found)

    stub_request(:post, "#{graph}/chats").to_return(reply({ error: { code: 'Forbidden' } }, status: 403))
    post "#{url}/#{joao}/chat", headers: headers
    expect(response.parsed_body['error']).to eq('chat_failed')
    expect(link.threads.count).to eq(0)
  end
end
