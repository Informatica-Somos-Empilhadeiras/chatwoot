# OUTSIDER (fotos em lote): manda ao Teams as fotos de um envio, todas num bloco só (uma mensagem), que é como quem está no
# Teams oficial consegue ver o conjunto. Cada foto vai para o OneDrive ou para a pasta do canal (como o próprio Teams faz) e a
# mensagem leva todas como anexo, com a legenda. A Microsoft documenta 10 anexos por mensagem para o aplicativo do Teams; se
# ela recusar mais que isso, as fotos vão dentro de uma mensagem só, reduzidas (as inteiras ficam no OneDrive e no Chatwoot),
# e só se nem assim couber vão de 10 em 10.
# Envio com pasta (batch.folder): os arquivos vão para ela e sai uma mensagem só, com a capa e o link (deliver_folder).
# Uma foto só vai direto dentro da mensagem, como no Teams do celular: uma chamada à Microsoft em vez de três.
# Pode rodar de novo no meio (servidor reiniciado): a foto que já está no OneDrive não sobe outra vez e a que já foi numa
# mensagem não repete. A cópia do Chatwoot só é apagada depois que o Teams confirma a mensagem.
class Outsider::Teams::Batches::Sender
  Batches = Outsider::Teams::Batches
  GraphError = Outsider::Teams::Graph::Client::Error
  ATTEMPTS = 3
  # fotos subindo ao mesmo tempo para o OneDrive, e quantas por trabalho da fila (um envio grande não segura os outros)
  PARALLEL = 3
  CHUNK = 12
  INLINE_TYPES = %w[image/jpeg image/png image/gif].freeze
  # a mensagem, daquele jeito, não coube
  REFUSED = [400, 413].freeze

  # a cópia guardada com o jeito do arquivo enviado pela tela (é o que Files#upload espera)
  StoredFile = Data.define(:io, :original_filename, :content_type, :size) do
    delegate :read, :rewind, to: :io
  end

  def initialize(batch)
    @batch = batch
    @thread = batch.thread
    @link = @thread.link
  end

  # true: ainda tem foto para levar ao OneDrive
  def perform
    return false unless @batch.status == 'sending'
    return give_up('not_connected') unless @link.status == 'active'

    settle_delivered
    unless single_photo
      return finish unless folder_ready

      upload_next
      if @batch.reload.items_in('stored').any? { |item| item['attachment'].blank? }
        Batches.notify(@batch)
        return true
      end
      @batch.folder ? deliver_folder : deliver_block
    end
    finish
  rescue Outsider::Teams::Graph::Client::Reconnect
    give_up('reconnect')
  end

  private

  # servidor reiniciado entre o Teams confirmar e o Chatwoot anotar: a mensagem já foi, não manda de novo
  def settle_delivered
    ids = @batch.items_in('stored').filter_map { |item| item['message_id'] }.uniq
    return if ids.empty?

    sent = @thread.messages.where(id: ids, status: 'sent').pluck(:id)
    @thread.messages.where(id: ids - sent).destroy_all
    delivered(@batch.items_in('stored').select { |item| sent.include?(item['message_id']) }.pluck('n'))
    @batch.change_items!(@batch.items_in('stored').pluck('n'), 'message_id' => nil)
  end

  def delivered(numbers)
    return if numbers.empty?

    @batch.change_items!(numbers, 'state' => 'sent', 'attachment' => nil, 'error' => nil)
    @batch.purge_files(numbers)
  end

  # true: a foto foi dentro da mensagem
  def single_photo
    item = @batch.items_in('stored').first
    return false unless @batch.items.one? && @batch.folder.nil? && item && item['attachment'].blank? && INLINE_TYPES.include?(item['type'])
    return false if item['size'].to_i > Outsider::Teams::Batches::SmallImages::LIMIT

    deliver([item], inline: [{ body: ActiveStorage::Blob.find(item['blob_id']).download, content_type: item['type'] }])
  rescue ActiveStorage::FileNotFoundError, ActiveRecord::RecordNotFound
    false
  end

  # false: não deu para criar a pasta; as fotos ficam guardadas para tentar de novo
  def folder_ready
    return true if @batch.folder.nil?

    attempt { folder.ready! }
    true
  rescue Outsider::Teams::Graph::Client::Reconnect
    raise
  rescue GraphError => e
    failed(@batch.items_in('stored'), e)
    false
  end

  def folder
    @folder ||= Outsider::Teams::Batches::Folder.new(@batch)
  end

  def upload_next
    @batch.items_in('stored').select { |item| item['attachment'].blank? }.first(CHUNK).each_slice(PARALLEL) { |items| upload(items) }
  end

  def deliver_block
    ready = @batch.items_in('stored')
    if ready.size > Outsider::TeamsBatch::LOT && !deliver(ready)
      images = Outsider::Teams::Batches::SmallImages.new(ready).perform
      deliver(ready, inline: images) if images
    end
    @batch.reload.items_in('stored').each_slice(Outsider::TeamsBatch::LOT) { |lot| deliver(lot) }
  end

  # tudo na pasta: uma mensagem com o texto, a capa e o link. As que entram depois ("Tentar de novo") não repetem a mensagem
  def deliver_folder
    ready = @batch.reload.items_in('stored')
    return if ready.empty?

    published = @batch.items_in('sent').filter_map { |item| item['message_id'] }.first
    if published
      @batch.change_items!(ready.pluck('n'), 'message_id' => published)
      return delivered(ready.pluck('n'))
    end
    cover = Outsider::Teams::Batches::Cover.new(@batch, ready).perform
    # se a Microsoft não aceitar o cartão, vai como texto com a capa e, por último, só com o link
    [{ cover: cover, style: :card }, { cover: cover, style: :text }, { cover: nil, style: :text }].uniq.each_with_index do |form, index|
      break if deliver(ready, folder: form, last: index == 2 || (cover.nil? && index == 1))
    end
  end

  # para o OneDrive/SharePoint; a que falhou fica guardada para tentar de novo
  def upload(items)
    # renova o acesso antes, para as que sobem juntas não renovarem cada uma por si
    Outsider::Teams::Graph::Client.new(@link).token
    blobs = ActiveStorage::Blob.where(id: items.pluck('blob_id')).index_by(&:id)
    results = together(items) { |item| upload_one(item, blobs[item['blob_id']]) }
    raise results.grep(Outsider::Teams::Graph::Client::Reconnect).first if results.grep(Outsider::Teams::Graph::Client::Reconnect).any?

    items.zip(results).each do |item, result|
      result.is_a?(StandardError) ? failed([item], result) : @batch.change_items!(item['n'], 'attachment' => result)
    end
  end

  # o anexo, ou o erro
  def upload_one(item, blob)
    raise ActiveStorage::FileNotFoundError if blob.nil?

    attempt do
      blob.open do |io|
        name = @batch.folder ? folder.name_of(item) : item['name']
        Outsider::Teams::Graph::Files.new(@link).upload(@thread, StoredFile.new(io, name, blob.content_type, blob.byte_size), folder: @batch.folder)
      end
    end
  rescue GraphError, ActiveStorage::FileNotFoundError => e
    e
  end

  # só as chamadas à Microsoft vão em paralelo; o banco fica com quem chamou
  def together(items)
    threads = items.map { |item| Thread.new { Rails.application.executor.wrap { yield(item) } } }
    ActiveSupport::Dependencies.interlock.permit_concurrent_loads { threads.map(&:value) }
  end

  # inline: os bytes das fotos que vão dentro da mensagem, em vez de como anexo. Devolve false quando a Microsoft não aceita a
  # mensagem deste jeito e ainda há outro para tentar. folder: a pasta em que elas estão, no lugar dos anexos
  def deliver(lot, inline: [], folder: nil, last: false)
    numbers = lot.pluck('n')
    message = build_message(lot, folder: folder)
    # a tela já sabe que esta mensagem é deste envio (mostra no cartão, não solta na conversa)
    @batch.change_items!(numbers, 'message_id' => message.id)
    Batches.notify(@batch)
    response = attempt do
      Outsider::Teams::Graph::Outbound.new(message).perform(inline: inline, references: inline.empty?, raise_errors: true, folder: folder)
    end
    delivered(numbers - left_out(lot, message, inline.any? || folder ? nil : response['attachments']))
    true
  rescue GraphError => e
    message&.destroy
    @batch.change_items!(numbers, 'message_id' => nil)
    raise if e.is_a?(Outsider::Teams::Graph::Client::Reconnect)

    another = folder ? !last : inline.any? || lot.size > Outsider::TeamsBatch::LOT
    refused = REFUSED.include?(e.status) && another
    refused ? Rails.logger.info("[outsider_teams_batches] batch=#{@batch.id} block of #{lot.size} refused: #{e.message}") : failed(lot, e)
    !refused
  end

  # a Microsoft aceitou a mensagem, mas ficou só com parte dos anexos: os outros vão na próxima. Devolve os números deles
  def left_out(lot, message, kept)
    ids = Array(kept).filter_map { |attachment| attachment['id']&.downcase }
    missing = lot.reject { |item| ids.include?(item.dig('attachment', 'ref_id')) }
    return [] if ids.empty? || missing.size == lot.size || missing.empty?

    message.update!(attachments: (lot - missing).pluck('attachment'))
    @batch.change_items!(missing.pluck('n'), 'message_id' => nil)
    missing.pluck('n')
  end

  # a legenda e a citação vão na primeira mensagem do envio
  def build_message(lot, folder: nil)
    first = @batch.sent_count.zero?
    @thread.messages.create!(mine: true, sender_name: @link.display_name || @batch.user.name, sender_ms_id: @link.ms_user_id,
                             content: first ? @batch.caption : nil, reply_to_graph_id: @batch.reply_to_graph_id,
                             quote: first ? @batch.quote : nil, status: 'sending', sent_at: Time.current,
                             attachments: folder ? [self.folder.attachment(lot)] : lot.map { |item| item['attachment'] || pending_image(item) })
  end

  # foto que vai direto dentro da mensagem: o endereço dela vem na resposta do Teams (Outbound)
  def pending_image(item)
    { 'kind' => 'image', 'name' => item['name'], 'size' => item['size'], 'pending' => true }
  end

  # a Microsoft às vezes pede para esperar (429) ou cai um instante: tenta de novo antes de dar como falha
  def attempt
    tries = 0
    begin
      tries += 1
      yield
    rescue Outsider::Teams::Graph::Client::Reconnect
      raise
    rescue GraphError => e
      raise if tries >= ATTEMPTS || !temporary?(e)

      pause(tries * 3)
      retry
    end
  end

  def temporary?(error)
    error.status.nil? || error.status == 429 || error.status >= 500
  end

  def pause(seconds)
    sleep(seconds)
  end

  def failed(items, error)
    Rails.logger.warn("[outsider_teams_batches] batch=#{@batch.id} items=#{items.pluck('n')} #{error.class}: #{error.message}")
    @batch.change_items!(items.pluck('n'), 'state' => 'failed', 'error' => error.message.to_s.first(200))
  end

  def give_up(reason)
    @batch.change_items!(@batch.items_in('stored').pluck('n'), 'state' => 'failed', 'error' => reason)
    @batch.update!(error: reason)
    finish
  end

  def finish
    @batch.reload
    left = @batch.items_in('failed').any?
    error = left ? @batch.error || @batch.items_in('failed').first['error'] : nil
    @batch.update!(status: left ? 'failed' : 'done', error: error&.first(255), finished_at: Time.current)
    update_preview
    Batches.notify(@batch)
    Outsider::Push::PhotosFailed.new(@batch).perform if left
    false
  end

  # na lista de conversas: "Você: 📷 34 fotos" (e não só as do último lote)
  def update_preview
    return if @batch.sent_count.zero? || @thread.reload.last_message_at.nil?

    last = @thread.messages.where(id: @batch.message_ids).maximum(:sent_at)
    return if last.nil? || @thread.last_message_at > last

    text = @batch.folder ? "📁 #{@batch.folder['name']}" : "📷 #{@batch.caption.presence&.squish || "#{@batch.sent_count} fotos"}"
    @thread.update!(last_message_preview: "Você: #{text}".first(160))
  end
end
