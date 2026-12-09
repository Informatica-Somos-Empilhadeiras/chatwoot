require 'rails_helper'

# OUTSIDER (voz da URA): vozes Beatriz e Faber da central, ajustes do bloco Início e prévia
RSpec.describe 'Outsider voice: central voices for the IVR', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:start_data) { {} }
  let(:graph) do
    { 'nodes' => [{ 'id' => 'start', 'type' => 'start', 'x' => 0, 'y' => 0, 'data' => start_data },
                  { 'id' => 'hi', 'type' => 'say', 'x' => 300, 'y' => 0, 'data' => { 'prompt' => { 'text' => 'Olá! Obrigado por ligar.' } } }],
      'edges' => [{ 'id' => 'e1', 'from' => 'start', 'port' => 'next', 'to' => 'hi' }] }
  end
  let(:flow) { Outsider::Voice::IvrFlow.create!(account: account, name: 'Principal', graph: graph) }
  let(:central) { "/outsider/voice/central/#{account.id}" }
  let(:token_headers) { { 'X-Voice-Token' => 'x' * 40 } }

  around { |example| with_modified_env(OUTSIDER_VOICE_TOKEN: 'x' * 40) { example.run } }

  def central_version(version)
    Outsider::Voice::CentralStatus.new(account).report(registration: 'Registered', extensions: [], version: version, audio: true)
  end

  def text_of(line)
    Base64.strict_decode64(line.split('|')[2]).force_encoding('UTF-8')
  end

  it 'cleans the start block settings into safe steps' do
    start_data.merge!('narrator' => 'outra', 'speed' => '-1', 'expressiveness' => 9, 'pitch' => 'x', 'pause' => 2,
                      'bass' => 3, 'treble' => -3, 'volume' => '1')
    expect(flow.graph_object.start['data']).to include('narrator' => 'beatriz', 'speed' => -1, 'expressiveness' => 0, 'pitch' => 0,
                                                       'pause' => 2, 'bass' => 3, 'treble' => -3, 'volume' => 1)
    expect(Outsider::Voice::CentralVoice.params(flow.graph_object.start['data'])).to eq('beatriz|1.15|0.667|0.8|0.7|1.0|6|-6|2')
  end

  it 'keeps the espeak lines for an old central and sends local voice lines (renamed when the settings change) to the new one' do
    flow
    central_version(26)
    expect(Outsider::Voice::IvrPrompts.new(account).manifest).to match(/\A[a-f0-9]{20}\|tts\|/)

    central_version(27)
    line = Outsider::Voice::IvrPrompts.new(account).manifest
    expect(line).to match(/\A[a-f0-9]{20}\|local\|.+\|beatriz\|1.0\|0.667\|0.8\|0.2\|1.0\|0\|0\|0\z/)
    expect(text_of(line)).to eq('Olá! Obrigado por ligar.')

    flow.update!(graph: graph.tap { |g| g['nodes'][0]['data'] = { 'narrator' => 'faber', 'speed' => 1 } })
    other = Outsider::Voice::IvrPrompts.new(account).manifest
    expect(other.split('|').first).not_to eq(line.split('|').first)
    expect(other).to include('|faber|0.9|')
  end

  describe 'preview' do
    let(:base) { "/api/v1/accounts/#{account.id}/outsider/crm/ivr_flows/voice_preview" }

    before { crm_unit(account) }

    it 'needs the new central' do
      central_version(26)
      post base, params: { text: 'Oi' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'hands the job to the central once, with the text and the settings' do
      central_version(27)
      post base, params: { text: 'Bom dia!', narrator: 'faber', pitch: 2 }, headers: admin.create_new_auth_token, as: :json
      id = response.parsed_body['id']

      get "#{central}/preview_job", headers: token_headers
      expect(response.body).to start_with("#{id}|local|").and end_with('|faber|1.0|0.667|0.8|0.2|1.1|0|0|0')
      expect(text_of(response.body)).to eq('Bom dia!')
      get "#{central}/preview_job", headers: token_headers
      expect(response.body).to eq('')
    end

    it 'plays the audio once the central sends it back' do
      central_version(27)
      post base, params: { text: 'Bom dia!' }, headers: admin.create_new_auth_token, as: :json
      id = response.parsed_body['id']
      get base, params: { id: id }, headers: admin.create_new_auth_token
      expect(response).to have_http_status(:accepted)

      audio = fixture_file_upload(Rails.root.join('spec/assets/sample.ogg'), 'audio/ogg')
      post "#{central}/preview_audio", params: { id: id, file: audio }, headers: token_headers
      expect(response).to have_http_status(:ok)

      get base, params: { id: id }, headers: admin.create_new_auth_token
      expect(response.media_type).to eq('audio/wav')
    end
  end
end
