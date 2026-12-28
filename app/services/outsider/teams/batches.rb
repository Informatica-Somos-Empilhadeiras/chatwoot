# OUTSIDER (fotos em lote): o técnico manda dezenas de fotos de uma vez e elas chegam ao Teams num bloco só. As fotos ficam no
# Chatwoot só até o Teams confirmar e depois são apagadas (o espaço do servidor é pouco):
#   1. create: o celular avisa quantas são (nome, tamanho e tipo); 2. store: manda uma por uma; 3. start: acabou de mandar
#   (se o celular parar no meio, o CheckJob espera e acorda o app); 4. Sender leva todas ao Teams (SendJob);
#   5. o que o Teams confirmou é apagado; o que falhou fica guardado até "Tentar de novo" ou "Descartar" (no máximo 7
#   dias, CleanupJob).
# Com nome de pasta (folder), as fotos ficam numa pasta da aba "Compartilhado" e a mensagem leva só a capa e o link (Folder).
# Poucas fotos (QUICK) vêm num pedido só, já com as fotos (send_now), passam na frente dos envios grandes e vão dentro da
# mensagem do Teams (Sender), para chegar logo como no WhatsApp.
module Outsider::Teams::Batches
  class Invalid < StandardError; end

  # o envio ao Teams parou no servidor (reinício no meio): retoma
  STALLED = 10.minutes
  # o celular parou de mandar: espera por ele, para as fotos irem num bloco só, e depois disto segue com as que chegaram
  WAIT_FOR_PHONE = 24.hours
  # até quantas fotos o envio é tratado como uma mensagem comum (TeamsBatchCard e batchStore usam o mesmo número)
  QUICK = 4
  KEEP_FILES = 7.days
  KEEP_ROWS = 30.days
  # envios ao mesmo tempo por pessoa, e quanto eles podem ocupar no servidor
  MAX_ACTIVE = 20
  MAX_HELD = 500.megabytes

  module_function

  # files: [{ name, size, type }]
  def create(user:, thread:, client_key:, files:, **options)
    existing = Outsider::TeamsBatch.find_by(user_id: user.id, client_key: client_key)
    return existing if existing

    items = build_items(files)
    check_room(user, items)
    batch = Outsider::TeamsBatch.create!(account_id: thread.link.account_id, user: user, thread: thread, client_key: client_key,
                                         caption: options[:caption].to_s.strip.first(20_000).presence, items: items,
                                         reply_to_graph_id: options[:reply_to_graph_id].presence, quote: options[:quote],
                                         folder: folder_named(options[:folder]))
    CheckJob.set(wait: CheckJob::FIRST).perform_later(batch.id)
    batch
  rescue ActiveRecord::RecordNotUnique
    Outsider::TeamsBatch.find_by!(user_id: user.id, client_key: client_key)
  end

  # poucas fotos num pedido só: guarda e já começa a mandar. Repetir o mesmo pedido (a resposta se perdeu) não manda de novo
  # photos: { número => arquivo }
  def send_now(photos:, **)
    batch = create(**)
    photos.each { |number, file| store(batch, number, file) } if batch.status == 'uploading'
    start(batch)
  rescue Invalid => e
    raise unless e.message == 'closed' && batch

    # o mesmo pedido chegou duas vezes ao mesmo tempo e o outro já começou
    batch.reload
  end

  def folder_named(name)
    return if name.blank?

    clean = Folder.clean(name)
    clean ? { 'name' => clean } : raise(Invalid, 'folder_name')
  end

  def check_room(user, items)
    active = Outsider::TeamsBatch.where(user_id: user.id).active.limit(MAX_ACTIVE).to_a
    held = active.sum { |batch| size_of(batch.items_in('waiting', 'stored', 'failed')) }
    raise Invalid, 'too_many_batches' if active.size >= MAX_ACTIVE || held + size_of(items) > MAX_HELD
  end

  def size_of(items) = items.sum { |item| item['size'].to_i }

  def build_items(files)
    max = Outsider::TeamsBatch
    raise Invalid, 'empty' if files.empty?
    raise Invalid, 'too_many_files' if files.size > max::MAX_ITEMS
    raise Invalid, 'file_too_big' if files.any? { |file| file['size'].to_i > max::MAX_FILE }
    raise Invalid, 'too_big' if size_of(files) > max::MAX_TOTAL

    files.each_with_index.map do |file, index|
      { 'n' => index, 'name' => file['name'].to_s.strip.first(180).presence || "foto-#{index + 1}.jpg", 'size' => file['size'].to_i,
        'type' => file['type'].to_s.first(100).presence, 'state' => 'waiting' }.compact
    end
  end

  # uma foto chegou do celular (repetir a mesma não guarda duas vezes)
  def store(batch, number, file)
    raise Invalid, 'file_too_big' if file.size > Outsider::TeamsBatch::MAX_FILE

    item = batch.items.find { |row| row['n'] == number }
    raise Invalid, 'not_found' unless item
    raise Invalid, 'closed' unless batch.status == 'uploading' || (batch.status == 'failed' && item['state'] == 'failed')
    return batch if item['state'].in?(%w[stored sent])

    # sem analisar nem criar miniatura: é uma cópia de passagem
    blob = ActiveStorage::Blob.create_and_upload!(io: file, filename: item['name'], content_type: file.content_type, identify: false,
                                                  metadata: { analyzed: true })
    unused = true
    batch.change_items!(number) do |row|
      # a mesma foto chegou duas vezes (sinal ruim) ou o envio foi cancelado no meio
      next row if row['state'].in?(%w[stored sent]) || !batch.status.in?(%w[uploading failed])

      unused = false
      row.merge('blob_id' => blob.id, 'size' => blob.byte_size, 'type' => blob.content_type, 'state' => 'stored', 'error' => nil)
    end
    unused ? blob.purge : batch.update!(uploaded_at: Time.current)
    batch
  end

  # as fotos chegaram (ou pararam de chegar): começa a mandar. As que ficaram no celular entram como falha
  def start(batch)
    started = batch.with_lock do
      next false unless batch.status == 'uploading'

      items = batch.items.map { |item| item['state'] == 'waiting' ? item.merge('state' => 'failed', 'error' => 'not_uploaded') : item }
      any = items.any? { |item| item['state'] == 'stored' }
      batch.update!(items: items, status: any ? 'sending' : 'cancelled', finished_at: any ? nil : Time.current)
    end
    return batch unless started

    SendJob.start(batch) if batch.status == 'sending'
    notify(batch)
    batch
  end

  # "Tentar de novo": as que falharam e ainda têm a cópia guardada (ou acabaram de subir de novo) voltam para a fila
  def retry(batch)
    batch.with_lock do
      raise Invalid, 'closed' unless batch.status == 'failed'

      items = batch.items.map { |item| retryable?(item) ? item.merge('state' => 'stored').except('error') : item }
      raise Invalid, 'not_uploaded' if items.none? { |item| item['state'] == 'stored' }

      # a pasta é procurada de novo: ela pode ter sido apagada ou mudado de lugar
      batch.update!(items: items, status: 'sending', error: nil, finished_at: nil, folder: batch.folder&.except('item_id', 'drive_id', 'url'))
    end
    SendJob.start(batch)
    CheckJob.set(wait: STALLED).perform_later(batch.id)
    notify(batch)
    batch
  end

  def retryable?(item)
    item['state'] == 'failed' && (item['blob_id'].present? || item['attachment'].present?)
  end

  # "Descartar" as que falharam, ou "Cancelar" enquanto as fotos ainda estão subindo
  def discard(batch)
    batch.with_lock do
      raise Invalid, 'closed' if batch.status.in?(%w[sending done])

      batch.purge_files
      items = batch.items.map { |item| item['state'] == 'sent' ? item : item.merge('state' => 'discarded') }
      batch.update!(items: items, status: items.any? { |item| item['state'] == 'sent' } ? 'done' : 'cancelled', finished_at: Time.current)
    end
    notify(batch)
    batch
  end

  def notify(batch)
    Outsider::Teams::Graph::Notifier.broadcast(batch.thread.link, action: 'batch', batch: json(batch))
  end

  def json(batch)
    pending = batch.items_in('failed')
    {
      id: batch.id, thread_id: batch.thread_id, client_key: batch.client_key, status: batch.status, caption: batch.caption,
      folder: batch.folder&.dig('name'),
      reply_to_graph_id: batch.reply_to_graph_id, total: batch.total, sent: batch.sent_count, failed: pending.size,
      stored: batch.items.count { |item| item['state'].in?(%w[stored sent]) }, can_retry: pending.any? { |item| retryable?(item) },
      # as que já estão no OneDrive ou na pasta do canal, para a barra andar antes de a mensagem sair
      moved: batch.items.count { |item| item['state'] == 'sent' || (item['state'] == 'stored' && item['attachment'].present?) },
      error: batch.error, failed_items: pending.pluck('n'), message_ids: batch.message_ids,
      thumbs: thumbs(batch), created_at: batch.created_at.iso8601, finished_at: batch.finished_at&.iso8601,
      # para a tela não voltar no tempo quando um aviso chega atrasado
      updated_at: batch.updated_at.iso8601(6)
    }
  end

  # as 4 primeiras fotos, para o cartão do envio quando a tela é aberta de novo (na hora do envio vêm do próprio celular)
  def thumbs(batch)
    batch.items.reject { |item| item['state'] == 'discarded' }.first(4).filter_map do |item|
      next unless item['type'].to_s.start_with?('image/') && item['blob_id'].present?

      blob = ActiveStorage::Blob.find_by(id: item['blob_id'])
      blob && { n: item['n'], url: Rails.application.routes.url_helpers.rails_blob_path(blob, only_path: true) }
    end
  end
end
