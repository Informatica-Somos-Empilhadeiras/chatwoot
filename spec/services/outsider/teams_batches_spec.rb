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
  let(:max_attachments) { 100 }
  let(:hosts_images) { true }
  let(:keeps) { 100 }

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
      body = JSON.parse(request.body)
      count = body['attachments'].to_a.size
      # o Teams de mentira: aceita qualquer tamanho, ou só até max_attachments; e pode recusar as fotos dentro da mensagem
      next { status: 400, body: { error: { code: 'BadRequest' } }.to_json, headers: json_headers } if count > max_attachments
      next { status: 413, body: { error: { code: 'big' } }.to_json, headers: json_headers } if body['hostedContents'] && !hosts_images

      posts << body
      { status: 201, headers: json_headers,
        body: { id: "msg-#{posts.size}", createdDateTime: Time.current.iso8601, attachments: body['attachments'].to_a.first(keeps) }.to_json }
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

  it 'manda 23 fotos num bloco só, em ordem, e apaga as cópias do Chatwoot' do
    batch = create_batch(23)
    send_photos(batch, (0..22).to_a.shuffle)
    expect(response.parsed_body).to include('stored' => 23, 'total' => 23, 'status' => 'uploading')
    expect(ActiveStorage::Blob.count).to eq(23)

    perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) do
      post "#{base}/teams_batches/#{batch.id}/finish", headers: headers, as: :json
    end

    batch.reload
    expect(batch).to have_attributes(status: 'done', sent_count: 23)
    expect(posts.size).to eq(1)
    expect(posts.flat_map { |body| body['attachments'].pluck('name') }).to eq((1..23).map { |n| "foto-#{n}.jpg" })
    expect(posts.first.dig('body', 'content')).to include('Entrega Votorantim')
    expect(ActiveStorage::Blob.count).to eq(0)
    expect(thread.messages.where(status: 'sent').count).to eq(1)
    expect(thread.reload.last_message_preview).to eq('Você: 📷 Entrega Votorantim')

    get "#{base}/teams_threads/#{thread.id}/batches", headers: headers, as: :json
    row = response.parsed_body['payload'].first
    expect(row).to include('sent' => 23, 'moved' => 23)
    expect(row['message_ids'].size).to eq(1)
  end

  describe 'quando o Teams não aceita todas como anexo' do
    let(:max_attachments) { 10 }
    let(:picture) { Rails.root.join('spec/assets/avatar.png').binread }

    def send_pictures(count)
      batch = create_batch(count)
      allow_any_instance_of(ActiveStorage::Blob).to receive(:open).and_wrap_original do |_original, &block| # rubocop:disable RSpec/AnyInstance
        Tempfile.create(['foto', '.png'], binmode: true) { |file| file.write(picture) && file.rewind && block.call(file) }
      end
      send_photos(batch, (0...count).to_a)
      perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) { Outsider::Teams::Batches.start(batch) }
      batch.reload
    end

    it 'vão reduzidas dentro de uma mensagem só, e o Chatwoot fica com as inteiras' do
      expect(send_pictures(12)).to have_attributes(status: 'done', sent_count: 12)
      expect(posts.sole['hostedContents'].size).to eq(12)
      expect(posts.sole).not_to have_key('attachments')
      expect(posts.sole['hostedContents'].sum { |image| image['contentBytes'].size }).to be < 4.megabytes
      expect(thread.messages.sole.attachments.pluck('item_id').uniq.size).to eq(12)
    end

    context 'when nem assim cabem' do
      let(:hosts_images) { false }

      it 'vão de 10 em 10, em ordem e sem repetir' do
        expect(send_pictures(23)).to have_attributes(status: 'done', sent_count: 23)
        expect(posts.map { |body| body['attachments'].size }).to eq([10, 10, 3])
        expect(posts.flat_map { |body| body['attachments'].pluck('name') }).to eq((1..23).map { |n| "foto-#{n}.jpg" })
        expect(thread.messages.count).to eq(3)
      end
    end

    context 'when aceita a mensagem mas fica só com 10' do
      let(:max_attachments) { 100 }
      let(:keeps) { 10 }

      it 'manda as outras em seguida' do
        expect(send_pictures(13)).to have_attributes(status: 'done', sent_count: 13)
        expect(posts.map { |body| body['attachments'].size }).to eq([13, 3])
        expect(thread.messages.order(:id).map { |message| message.attachments.size }).to eq([10, 3])
      end
    end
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

  it 'espera o celular que parou de mandar, acordando o app, e só depois de um dia segue com as que chegaram' do
    wake = instance_double(Outsider::Push::PhotosWake, perform: 1)
    allow(Outsider::Push::PhotosWake).to receive(:new).with(technician).and_return(wake)
    batch = create_batch(8)
    send_photos(batch, (0..5).to_a)
    batch.reload.update!(uploaded_at: 5.minutes.ago)
    expect { Outsider::Teams::Batches::CheckJob.perform_now(batch.id) }
      .to have_enqueued_job(Outsider::Teams::Batches::CheckJob).at(be_within(5.seconds).of(5.minutes.from_now))
    expect(wake).to have_received(:perform).once
    expect(batch.reload.status).to eq('uploading')

    batch.update!(uploaded_at: 25.hours.ago)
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
    allow_any_instance_of(Outsider::Teams::Graph::Files).to receive(:upload).and_wrap_original do |original, *args, **options| # rubocop:disable RSpec/AnyInstance
      calls += 1
      raise Outsider::Teams::Graph::Client::Error.new('graph 429', 429) if calls == 1

      original.call(*args, **options)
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

  describe 'poucas fotos num pedido só' do
    let(:thread) { link.threads.create!(kind: 'chat', chat_id: 'chat-1', chat_type: 'oneOnOne', title: 'Ana', members: [{ 'id' => 'ms-ana' }]) }
    let(:hosted) { 'https://graph.microsoft.com/v1.0/chats/chat-1/messages/m/hostedContents' }

    before do
      stub_request(:post, 'https://graph.microsoft.com/v1.0/chats/chat-1/messages').to_return do |request|
        body = JSON.parse(request.body)
        posts << body
        images = Array(body['hostedContents'])
        next { status: 413, body: { error: { code: 'big' } }.to_json, headers: json_headers } if images.any? && @too_big

        content = images.each_index.map { |n| %(<img src="#{hosted}/#{n}/$value">) }.join
        { status: 201, headers: json_headers, body: { id: 'm', createdDateTime: Time.current.iso8601, body: { content: content } }.to_json }
      end
      stub_request(:put, %r{\Ahttps://graph.microsoft.com/v1.0/me/drive/root:/.+:/content})
        .to_return(status: 201, headers: json_headers, body: {
          id: 'item', name: 'foto-1.jpg', size: 5, webUrl: 'https://empresa-my.sharepoint.com/foto-1.jpg', file: { mimeType: 'image/jpeg' },
          eTag: '"{00000000-0000-0000-0000-000000000001},1"', parentReference: { driveId: 'drive' }
        }.to_json)
      stub_request(:post, %r{/items/item/invite}).to_return(status: 200, body: '{}', headers: json_headers)
    end

    def send_now(count, key: 'agora-123')
      files = (1..count).map { |n| { name: "foto-#{n}.jpg", size: 5, type: 'image/jpeg' } }
      photos = (0...count).to_h { |n| ["photo_#{n}", photo(n + 1)] }
      perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) do
        payload = { client_key: key, caption: 'Placa', files: files }.to_json
        post "#{base}/teams_threads/#{thread.id}/batches/now", headers: headers, params: { payload: payload, **photos }
      end
    end

    it 'uma foto vai dentro da mensagem, numa chamada só à Microsoft, e repetir o pedido não manda de novo' do
      2.times { send_now(1) }

      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to include('status' => 'done', 'sent' => 1)
      expect(Base64.decode64(posts.sole['hostedContents'].sole['contentBytes'])).to eq('jpg-1')
      expect(posts.sole.dig('body', 'content')).to include('Placa')
      expect(thread.messages.sole).to have_attributes(status: 'sent', content: 'Placa')
      expect(thread.messages.sole.attachments).to eq([{ 'kind' => 'image', 'name' => 'foto-1.jpg', 'size' => 5, 'hosted' => "#{hosted}/0/$value" }])
      expect(ActiveStorage::Blob.count).to eq(0)
    end

    it 'duas ou mais vão juntas, como anexos de uma mensagem' do
      send_now(3)

      expect(posts.sole['attachments'].size).to eq(3)
      expect(Outsider::TeamsBatch.sole).to have_attributes(status: 'done', sent_count: 3)
    end

    it 'a foto segue pelo OneDrive quando a Microsoft não aceita dentro da mensagem' do
      @too_big = true
      send_now(1)

      expect(Outsider::TeamsBatch.sole).to have_attributes(status: 'done', sent_count: 1)
      expect(posts.last['attachments'].pluck('name')).to eq(['foto-1.jpg'])
      expect(thread.messages.where(status: 'sent').count).to eq(1)
    end

    it 'passam na frente dos envios grandes, e mais de 4 não vêm num pedido só' do
      batch = Outsider::TeamsBatch.new(id: 1, items: [{}] * 4)
      expect { Outsider::Teams::Batches::SendJob.start(batch) }.to have_enqueued_job.on_queue('high')
      batch.items = [{}] * 5
      expect { Outsider::Teams::Batches::SendJob.start(batch) }.to have_enqueued_job.on_queue('default')

      send_now(5)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(Outsider::TeamsBatch.count).to eq(0)
    end
  end

  describe 'com nome de pasta' do
    let(:drive) { 'https://graph.microsoft.com/v1.0/drives/drive/items' }
    let(:web_url) { 'https://empresa.sharepoint.com/sites/campo/Shared%20Documents/Entrega%20t%C3%A9cnica/OS%20123' }
    # o formato do "Copiar link", que o app do OneDrive abre
    let(:app_link) { 'https://empresa.sharepoint.com/:f:/r/sites/campo/Shared%20Documents/Entrega%20t%C3%A9cnica/OS%20123' }
    let(:existing) { nil }
    let(:refuses) { ->(_body) { false } }
    let(:picture) { Rails.root.join('spec/assets/avatar.png').binread }
    let(:uploaded) { [] }

    def folder_json(count)
      { id: 'os-123', name: 'OS 123', webUrl: web_url, folder: { childCount: count },
        parentReference: { driveId: 'drive' } }.to_json
    end

    before do
      stub_request(:get, %r{\A#{drive}/pasta:/OS}).to_return do
        existing ? { status: 200, body: folder_json(existing), headers: json_headers } : { status: 404, body: '{}', headers: json_headers }
      end
      stub_request(:post, "#{drive}/pasta/children").to_return(status: 201, body: folder_json(0), headers: json_headers)
      stub_request(:put, %r{\A#{drive}/os-123:/.+:/content}).to_return do |request|
        name = CGI.unescape(request.uri.path[%r{os-123:/(.+):/content}, 1])
        next { status: 400, body: '{}', headers: json_headers } if name == 'Foto 003.jpg' && @broken

        uploaded << name
        { status: 201, headers: json_headers,
          body: { id: "item-#{name}", name: name, size: 5, webUrl: "#{web_url}/1", file: {}, parentReference: { driveId: 'drive' } }.to_json }
      end
      stub_request(:get, %r{\A#{drive}/item-.+/thumbnails})
        .to_return(status: 200, body: { value: [{ large: { url: 'https://empresa.sharepoint.com/capa' } }] }.to_json, headers: json_headers)
      stub_request(:get, 'https://empresa.sharepoint.com/capa').to_return(status: 200, body: picture)
      stub_request(:post, 'https://graph.microsoft.com/v1.0/teams/time-1/channels/canal-1/messages').to_return do |request|
        body = JSON.parse(request.body)
        next { status: 400, body: '{}', headers: json_headers } if refuses.call(body)

        posts << body
        { status: 201, headers: json_headers, body: { id: "msg-#{posts.size}", createdDateTime: Time.current.iso8601 }.to_json }
      end
    end

    # 5 fotos e o relatório em PDF, na pasta "OS 123"
    def send_to_folder(name: 'OS 123', pdf: true)
      files = (1..5).map { |n| { name: "foto-#{n}.jpg", size: 5, type: 'image/jpeg' } }
      files << { name: 'Checklist 123.pdf', size: 5, type: 'application/pdf' } if pdf
      post "#{base}/teams_threads/#{thread.id}/batches", headers: headers, as: :json,
                                                         params: { client_key: 'chave-pasta', caption: 'Entrega pronta', folder: name, files: files }
      return unless response.successful?

      batch = Outsider::TeamsBatch.find(response.parsed_body['id'])
      files.each_index do |n|
        file = Tempfile.new(['arquivo', '.png'], binmode: true).tap { |temp| temp.write(picture) && temp.rewind }
        post "#{base}/teams_batches/#{batch.id}/files", headers: headers,
                                                        params: { number: n, file: Rack::Test::UploadedFile.new(file.path, files[n][:type]) }
      end
      perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) { Outsider::Teams::Batches.start(batch) }
      batch.reload
    end

    it 'os arquivos vão para a pasta e sai uma mensagem só, com o texto, a capa e o link' do
      expect(send_to_folder).to have_attributes(status: 'done', sent_count: 6)
      expect(uploaded).to contain_exactly('Foto 001.jpg', 'Foto 002.jpg', 'Foto 003.jpg', 'Foto 004.jpg', 'Foto 005.jpg', 'Checklist 123.pdf')
      expect(posts.sole.dig('body', 'content')).to start_with('Entrega pronta<br><attachment id=')
      card = posts.sole['attachments'].sole
      expect(card['contentType']).to eq('application/vnd.microsoft.card.adaptive')
      expect(card['content']).to include('📁 OS 123', '5 fotos · 1 PDF', app_link, 'Abrir no celular')
      expect(Base64.decode64(posts.sole['hostedContents'].sole['contentBytes'])[0, 2].bytes).to eq([0xFF, 0xD8])
      # a capa é a primeira página do relatório
      expect(WebMock).to have_requested(:get, %r{Checklist.*/thumbnails})
      expect(thread.messages.sole.attachments.sole)
        .to include('kind' => 'folder', 'name' => 'OS 123', 'web_url' => web_url, 'item_id' => 'item-Checklist 123.pdf')
      expect(thread.reload.last_message_preview).to eq('Você: 📁 OS 123')
      expect(ActiveStorage::Blob.count).to eq(0)
    end

    context 'when a pasta já existe' do
      let(:existing) { 12 }

      it 'as fotos se juntam às que estão lá, continuando a numeração' do
        send_to_folder(pdf: false)

        expect(uploaded).to match_array((13..17).map { |n| "Foto 0#{n}.jpg" })
        expect(WebMock).not_to have_requested(:post, "#{drive}/pasta/children")
        expect(WebMock).not_to have_requested(:get, /thumbnails/)
        expect(posts.sole['hostedContents'].size).to eq(1)
      end
    end

    context 'when a Microsoft não aceita o cartão' do
      let(:refuses) { ->(body) { body['attachments'].present? } }

      it 'vai como texto, com a capa e o link' do
        expect(send_to_folder).to have_attributes(status: 'done')
        expect(posts.sole.dig('body', 'content'))
          .to include('Entrega pronta', '<b>📁 OS 123</b>', '<img', '<a href="https://teams.microsoft.com/l/stage/',
                      %( · <a href="#{app_link}">Abrir no celular</a>))
        expect(thread.messages.sole).to have_attributes(status: 'sent', content: 'Entrega pronta')
      end
    end

    it 'a que falhou entra na mesma pasta depois, sem repetir a mensagem' do
      @broken = true
      batch = send_to_folder
      expect(batch).to have_attributes(status: 'failed', sent_count: 5)

      @broken = false
      perform_enqueued_jobs(only: Outsider::Teams::Batches::SendJob) { Outsider::Teams::Batches.retry(batch) }
      expect(batch.reload).to have_attributes(status: 'done', sent_count: 6)
      expect(uploaded).to include('Foto 003.jpg')
      expect(posts.size).to eq(1)
    end

    it 'acerta o nome que o Teams não aceita, e recusa o que não sobra nada' do
      expect(Outsider::Teams::Batches::Folder.clean(' OS 12/34: Cliente  A. ')).to eq('OS 12-34- Cliente A')
      send_to_folder(name: ' ... ')
      expect(response.parsed_body['error']).to eq('folder_name')
    end

    it 'quem recebe a mensagem no Chatwoot também vê a pasta' do
      send_to_folder
      card = posts.sole['attachments'].sole
      hosted = 'https://graph.microsoft.com/v1.0/teams/time-1/channels/canal-1/messages/msg-1/hostedContents/a/$value'
      card = card.merge('content' => card['content'].sub('../hostedContents/1/$value', hosted))

      expect(Outsider::Teams::Graph::FolderCard.parse(card))
        .to eq('kind' => 'folder', 'name' => 'OS 123', 'summary' => '5 fotos · 1 PDF', 'web_url' => app_link, 'hosted' => hosted,
               'source' => 'sharepoint')
      expect(Outsider::Teams::Graph::FolderCard.parse(card.merge('content' => '{"body":["x"]}'))).to be_nil

      # cartão de antes: os botões no rodapé
      before = JSON.parse(card['content'])
      before['body'] = before['body'].first(1)
      before['actions'] = [{ type: 'Action.OpenUrl', title: 'Abrir pasta', url: web_url }]
      expect(Outsider::Teams::Graph::FolderCard.parse(card.merge('content' => before.to_json))).to include('web_url' => web_url)
    end

    it 'no canal: um botão para o computador (dentro do Teams, já na pasta) e outro para o celular' do
      send_to_folder
      card = JSON.parse(posts.sole['attachments'].sole['content'])
      expect(card['body'].filter_map { |part| part['targetWidth'] }).to eq(['atLeast:standard', 'atMost:narrow'])
      inside, phone = card['body'].flat_map { |part| part['actions'].to_a }
      expect([inside['title'], phone['title'], phone['url']]).to eq(['Abrir no computador', 'Abrir no celular', app_link])
      # a capa não pode levar para um link que não abre no outro aparelho
      expect(card['body'].to_json).not_to include('selectAction')

      expect(inside['url']).to start_with('https://teams.microsoft.com/l/stage/2a527703-1f6f-4559-a332-d8a7d288cd88/0?context=%7B%22')
      context = JSON.parse(CGI.unescape(inside['url'].split('context=').last))
      expect(context).to include('websiteUrl' => web_url, 'name' => 'OS 123', 'openMode' => 'modal')
      page, id = context['contentUrl'].split('?id=')
      expect(page).to eq('https://empresa.sharepoint.com/sites/campo/Shared%20Documents/Forms/AllItems.aspx')
      expect(CGI.unescape(id)).to eq('/sites/campo/Shared Documents/Entrega técnica/OS 123')
    end

    it 'na conversa direta (OneDrive), ou em um endereço diferente, é um botão só' do
      { 'https://empresa-my.sharepoint.com/personal/ana_empresa_com/Documents/OS%201' =>
          'https://empresa-my.sharepoint.com/:f:/r/personal/ana_empresa_com/Documents/OS%201',
        'https://empresa.sharepoint.com/sites/campo/OS' => 'https://empresa.sharepoint.com/:f:/r/sites/campo/OS',
        'https://empresa.sharepoint.com/OS' => 'https://empresa.sharepoint.com/OS',
        'https://1drv.com/f/abc' => 'https://1drv.com/f/abc' }.each do |url, link|
        expect(Outsider::Teams::Graph::FolderCard.links('name' => 'OS 1', 'web_url' => url)).to eq('Abrir pasta' => link)
        card = Outsider::Teams::Graph::FolderCard.card({ 'name' => 'OS 1', 'web_url' => url }, true)
        expect(card.dig(:body, 0, :selectAction, :url)).to eq(link)
        expect(card.to_json).not_to include('targetWidth')
      end
    end
  end
end
