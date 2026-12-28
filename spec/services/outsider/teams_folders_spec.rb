require 'rails_helper'

RSpec.describe 'Outsider área Teams: a pasta de fotos aberta no Chatwoot', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other) { create(:user, account: account, role: :agent) }
  let(:json_headers) { { 'Content-Type' => 'application/json' } }
  let(:link) do
    Outsider::TeamsLink.create!(account: account, user: agent, ms_user_id: 'ms-agent', display_name: 'Agente Teams',
                                access_token: 'token-agente', refresh_token: 'refresh-agente', token_expires_at: 1.hour.from_now)
  end
  let(:thread) { link.threads.create!(kind: 'channel', team_id: 'time-1', channel_id: 'canal-1', title: 'Entrega técnica') }
  let(:web_url) { 'https://empresa.sharepoint.com/sites/campo/Shared%20Documents/OS%20123' }
  # o cartão que chega do Teams traz o endereço no formato do "Copiar link"
  let(:folder) { { 'kind' => 'folder', 'name' => 'OS 123', 'web_url' => web_url.sub('.com/', '.com/:f:/r/') } }
  let(:message) { thread.messages.create!(graph_id: '1', sender_name: 'Ana', sent_at: 1.minute.ago, attachments: [folder]) }
  let(:url) { "/api/v1/accounts/#{account.id}/outsider/teams_threads/#{thread.id}/messages/#{message.id}/attachments/0/folder" }
  let(:share) { %r{\Ahttps://graph\.microsoft\.com/v1\.0/shares/([^/]+)/driveItem/children\?} }

  def item(name, extra = {})
    { id: "id-#{name}", name: name, size: 9, webUrl: "#{web_url}/#{name}", file: { mimeType: Marcel::MimeType.for(name: name) },
      parentReference: { driveId: 'drive-1' },
      thumbnails: [{ large: { url: "https://empresa.sharepoint.com/t/#{name.parameterize}" } }] }.merge(extra)
  end

  before do
    first = [item('Foto 002.jpg'), item('Relatorio.pdf', thumbnails: []), { id: 'sub', name: 'antigas', folder: { childCount: 1 } }]
    stub_request(:get, share).to_return(status: 200, headers: json_headers, body: {
      value: first, '@odata.nextLink': 'https://graph.microsoft.com/v1.0/shares/pagina-2'
    }.to_json)
    stub_request(:get, 'https://graph.microsoft.com/v1.0/shares/pagina-2')
      .to_return(status: 200, headers: json_headers, body: { value: [item('Foto 001.jpg'), item('Video 003.mp4')] }.to_json)
  end

  it 'mostra os arquivos em ordem, com a miniatura da Microsoft, sem as subpastas' do
    get url, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    items = response.parsed_body['payload']
    expect(items.pluck('name')).to eq(['Foto 001.jpg', 'Foto 002.jpg', 'Relatorio.pdf', 'Video 003.mp4'])
    expect(items.pluck('kind')).to eq(%w[image image file video])
    expect(items[0]['thumb_url']).to eq('https://empresa.sharepoint.com/t/foto-001-jpg')
    expect(items[2]['thumb_url']).to start_with('/outsider/teams/media?t=')
    # pergunta pelo endereço comum da pasta, não pelo do cartão
    expect(WebMock).to(have_requested(:get, share).with do |request|
      Base64.urlsafe_decode64(request.uri.path[%r{/shares/u!([^/]+)}, 1]) == web_url
    end)
  end

  it 'a foto inteira e o Baixar funcionam para os arquivos de dentro da pasta' do
    get url, headers: agent.create_new_auth_token
    photo, _second, report = response.parsed_body['payload']
    stub_request(:get, %r{/drives/drive-1/items/id-.+/content}).to_return(status: 302, headers: { 'Location' => 'https://empresa.sharepoint.com/d' })
    stub_request(:get, 'https://empresa.sharepoint.com/d').to_return(status: 200, body: 'conteudo!')

    get photo['full_url']
    expect(response).to redirect_to('https://empresa.sharepoint.com/d')
    get report['download_url']
    expect(response.body).to eq('conteudo!')
    expect(response.headers['Content-Type']).to include('application/pdf')
    expect(response.headers['Content-Disposition']).to include('Relatorio.pdf')

    stub_request(:post, %r{/drives/drive-1/items/id-Relatorio.pdf/preview})
      .to_return(status: 200, headers: json_headers, body: { getUrl: 'https://empresa.sharepoint.com/ver' }.to_json)
    token = CGI.unescape(report['download_url'].split('t=').last)
    post "#{url}/preview", params: { t: token }, headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body).to eq('kind' => 'preview', 'view_url' => 'https://empresa.sharepoint.com/ver?nb=true')
    post "#{url}/preview", params: { t: 'outro' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it 'só abre para o dono da área, e diz quando não há acesso ou a pasta sumiu' do
    get url, headers: other.create_new_auth_token
    expect(response).to have_http_status(:not_found)

    { 403 => 'forbidden', 404 => 'gone', 400 => 'graph' }.each do |status, code|
      stub_request(:get, share).to_return(status: status, headers: json_headers, body: { error: { code: 'x', message: 'x' } }.to_json)
      get url, headers: agent.create_new_auth_token
      expect(response.parsed_body['error']).to eq(code)
    end
  end
end
