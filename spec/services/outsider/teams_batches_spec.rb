require 'rails_helper'

RSpec.describe 'Outsider área Teams: fotos em lote', type: :request do
  let(:account) { create(:account) }
  let(:technician) { create(:user, account: account, role: :agent) }
  let(:headers) { technician.create_new_auth_token }
  let(:json_headers) { { 'Content-Type' => 'application/json' } }
  let(:link) do
    Outsider::TeamsLink.create!(account: account, user: technician, ms_user_id: 'ms-tec', display_name: 'Mateus', access_token: 'token',
                                refresh_token: 'refresh', token_expires_at: 1.hour.from_now)
  end
  let(:thread) { link.threads.create!(kind: 'channel', team_id: 'time-1', channel_id: 'canal-1', title: 'Entrega técnica', team_name: 'Campo') }
  let(:base) { "/api/v1/accounts/#{account.id}/outsider" }
  let(:sender) { Outsider::Teams::Batches::Sender }
  let(:posts) { [] }

  before do
    stub_request(:get, 'https://graph.microsoft.com/v1.0/teams/time-1/channels/canal-1/filesFolder')
      .to_return(status: 200, body: { id: 'pasta', parentReference: { driveId: 'drive' } }.to_json, headers: json_headers)
    stub_request(:put, %r{\Ahttps://graph.microsoft.com/v1.0/drives/drive/items/pasta:/.+:/content}).to_return do |request|
      name = CGI.unescape(request.uri.path[%r{pasta:/(.+):/content}, 1])
      # a foto 3 nunca passa
      next { status: 400, body: { error: { code: 'bad', message: 'x' } }.to_json, headers: json_headers } if name == 'foto-3.jpg' && @broken

      number = name[/\d+/].rjust(12, '0')
      { status: 201, headers: json_headers,
        body: { id: "item-#{number}", name: name, size: 5, webUrl: "https://empresa.sharepoint.com/#{name}", file: { mimeType: 'image/jpeg' },
                eTag: "\"{00000000-0000-0000-0000-#{number}},1\"", parentReference: { driveId: 'drive' } }.to_json }
    end
    stub_request(:post, 'https://graph.microsoft.com/v1.0/teams/time-1/channels/canal-1/messages').to_return do |request|
      posts << JSON.parse(request.body)
      { status: 201, headers: json_headers, body: { id: "msg-#{posts.size}", createdDateTime: Time.current.iso8601 }.to_json }
    end
  end

  def photo(number)
    path = Rails.root.join('tmp', "foto-#{number}.jpg")
    File.binwrite(path, "jpg-#{number}")
    Rack::Test::UploadedFile.new(path.to_s, 'image/jpeg')
  end

  def create_batch(count, caption: 'Entrega Votorantim')
    files = (1..count).map { |n| { name: "foto-#{n}.jpg", size: 5, type: 'image/jpeg' } }
    post "#{base}/teams_threads/#{thread.id}/batches", headers: headers, as: :json,
                                                       params: { client_key: "chave-#{count}", caption: caption, files: files }
    expect(response).to have_http_status(:created)
    Outsider::TeamsBatch.find(response.parsed_body['id'])
  end

  def send_photos(batch, numbers)
    numbers.each { |n| post "#{base}/teams_batches/#{batch.id}/files", headers: headers, params: { number: n, file: photo(n + 1) } }
  end

  it 'manda 23 fotos em 3 mensagens de até 10, em ordem, e apaga as cópias do Chatwoot' do
    batch = create_batch(23)
    send_photos(batch, (0..22).to_a.shuffle)
    expect(response.parsed_body).to include('stored' => 23, 'total' => 23, 'status' => 'uploading')
    expect(ActiveStorage::Blob.count).to eq(23)

    perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) do
      post "#{base}/teams_batches/#{batch.id}/finish", headers: headers, as: :json
    end

    batch.reload
    expect(batch).to have_attributes(status: 'done', sent_count: 23)
    expect(posts.map { |body| body['attachments'].size }).to eq([10, 10, 3])
    expect(posts.flat_map { |body| body['attachments'].pluck('name') }).to eq((1..23).map { |n| "foto-#{n}.jpg" })
    expect(posts.map { |body| body.dig('body', 'content').include?('Entrega Votorantim') }).to eq([true, false, false])
    expect(ActiveStorage::Blob.count).to eq(0)
    expect(thread.messages.where(status: 'sent').count).to eq(3)
    expect(thread.reload.last_message_preview).to eq('Você: 📷 Entrega Votorantim')

    get "#{base}/teams_threads/#{thread.id}/batches", headers: headers, as: :json
    row = response.parsed_body['payload'].first
    expect(row['lots']).to eq([{ 'from' => 1, 'to' => 10, 'state' => 'sent' }, { 'from' => 11, 'to' => 20, 'state' => 'sent' },
                               { 'from' => 21, 'to' => 23, 'state' => 'sent' }])
    expect(row['message_ids'].size).to eq(3)
  end

  it 'guarda só a que falhou, manda as outras, avisa quem mandou e deixa tentar de novo ou descartar' do
    @broken = true
    push = instance_double(Outsider::Push::Sender, deliver: 1)
    allow(Outsider::Push::Sender).to receive(:new).with(technician).and_return(push)
    batch = create_batch(12, caption: '')
    send_photos(batch, (0..11).to_a)
    ClimateControl.modify(OUTSIDER_PUSH: 'on') do
      perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) { Outsider::Teams::Batches.start(batch) }
    end

    expect(push).to have_received(:deliver).once.with(
      include(title: '⚠️ Fotos não enviadas · Entrega técnica', body: '1 de 12 não foi para o Teams. Toque para tentar de novo.',
              url: end_with("/app/accounts/#{account.id}/teams/channels/#{thread.id}"))
    )
    expect(batch.reload).to have_attributes(status: 'failed', sent_count: 11)
    expect(ActiveStorage::Blob.count).to eq(1)
    expect(Outsider::Teams::Batches.json(batch)).to include(failed: 1, can_retry: true, failed_items: [2])

    @broken = false
    perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) do
      post "#{base}/teams_batches/#{batch.id}/retry", headers: headers, as: :json
    end
    expect(batch.reload).to have_attributes(status: 'done', sent_count: 12)
    expect(posts.last['attachments'].pluck('name')).to eq(['foto-3.jpg'])
    expect(ActiveStorage::Blob.count).to eq(0)
  end

  it 'descarta as que falharam e cancela um envio que ainda está subindo' do
    @broken = true
    batch = create_batch(6)
    send_photos(batch, (0..5).to_a)
    perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) { Outsider::Teams::Batches.start(batch) }
    delete "#{base}/teams_batches/#{batch.id}", headers: headers, as: :json
    expect(response.parsed_body).to include('status' => 'done', 'total' => 5, 'sent' => 5, 'failed' => 0)

    other = create_batch(7)
    send_photos(other, [0, 1])
    delete "#{base}/teams_batches/#{other.id}", headers: headers, as: :json
    expect(response.parsed_body['status']).to eq('cancelled')
    expect(ActiveStorage::Blob.count).to eq(0)
    post "#{base}/teams_batches/#{other.id}/files", headers: headers, params: { number: 2, file: photo(3) }
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'segue com as fotos que chegaram quando o celular para de mandar, e retoma um envio parado' do
    batch = create_batch(8)
    send_photos(batch, (0..5).to_a)
    batch.update_columns(updated_at: 11.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
    perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) { Outsider::Teams::Batches::CheckJob.perform_now(batch.id) }
    expect(batch.reload).to have_attributes(status: 'failed', sent_count: 6)
    expect(Outsider::Teams::Batches.json(batch)).to include(failed: 2, can_retry: false)

    # as 2 que ficaram no celular sobem depois
    send_photos(batch, [6, 7])
    perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) do
      post "#{base}/teams_batches/#{batch.id}/retry", headers: headers, as: :json
    end
    expect(batch.reload).to have_attributes(status: 'done', sent_count: 8)
  end

  it 'não repete a mensagem que o Teams já confirmou antes de o servidor reiniciar' do
    batch = create_batch(6)
    send_photos(batch, (0..5).to_a)
    sent = thread.messages.create!(mine: true, status: 'sent', graph_id: 'ja-foi', sent_at: Time.current)
    batch.reload.change_items!((0..5).to_a, 'message_id' => sent.id)
    batch.update!(status: 'sending')
    sender.new(batch).perform
    expect(posts).to be_empty
    expect(batch.reload).to have_attributes(status: 'done', sent_count: 6)
    expect(ActiveStorage::Blob.count).to eq(0)
  end

  it 'tenta de novo quando a Microsoft pede para esperar e para tudo quando a pessoa precisa entrar de novo' do
    batch = create_batch(6)
    send_photos(batch, (0..5).to_a)
    batch.reload.update!(status: 'sending')
    calls = 0
    allow_any_instance_of(Outsider::Teams::Graph::Files).to receive(:upload).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
      calls += 1
      raise Outsider::Teams::Graph::Client::Error.new('graph 429', 429) if calls == 1

      original.call(*args)
    end
    service = sender.new(batch)
    allow(service).to receive(:pause)
    service.perform
    expect(service).to have_received(:pause).once
    expect(batch.reload.status).to eq('done')

    other = create_batch(7)
    send_photos(other, (0..6).to_a)
    other.reload.update!(status: 'sending')
    link.update!(status: 'reconnect')
    sender.new(other.reload).perform
    expect(other.reload).to have_attributes(status: 'failed', error: 'not_connected')
    expect(ActiveStorage::Blob.count).to eq(7)
  end

  it 'recusa envio de outra pessoa, fotos demais e arquivo grande demais' do
    batch = create_batch(6)
    other = create(:user, account: account, role: :agent)
    get "#{base}/teams_batches/#{batch.id}", headers: other.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)

    post "#{base}/teams_threads/#{thread.id}/batches", headers: headers, as: :json,
                                                       params: { client_key: 'x', files: Array.new(101) { { name: 'a.jpg', size: 1 } } }
    expect(response.parsed_body['error']).to eq('too_many_files')
    post "#{base}/teams_threads/#{thread.id}/batches", headers: headers, as: :json,
                                                       params: { client_key: 'y', files: [{ name: 'a.mp4', size: 26.megabytes }] }
    expect(response.parsed_body['error']).to eq('file_too_big')
  end

  it 'apaga depois de 7 dias as fotos que ninguém reenviou e as de um Teams desligado' do
    @broken = true
    batch = create_batch(6)
    send_photos(batch, (0..5).to_a)
    perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) { Outsider::Teams::Batches.start(batch) }
    batch.update_columns(updated_at: 8.days.ago) # rubocop:disable Rails/SkipsModelValidations
    Outsider::Teams::Batches::CleanupJob.perform_now
    expect(ActiveStorage::Blob.count).to eq(0)
    expect(batch.reload.status).to eq('done')

    send_photos(create_batch(7), [0, 1])
    expect(ActiveStorage::Blob.count).to eq(2)
    thread.reload.destroy!
    expect(ActiveStorage::Blob.count).to eq(0)
  end
end
