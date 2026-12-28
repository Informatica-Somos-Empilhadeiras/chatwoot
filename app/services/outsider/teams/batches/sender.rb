# OUTSIDER (fotos em lote): manda ao Teams o próximo lote (até 10 fotos) de um envio. Cada foto vai para o OneDrive ou para
# a pasta do canal (como o próprio Teams faz) e uma mensagem leva as 10 como anexo; a legenda vai só na primeira.
# Pode rodar de novo no meio (servidor reiniciado): a foto que já está no OneDrive não sobe outra vez e a que já foi numa
# mensagem não repete. A cópia do Chatwoot só é apagada depois que o Teams confirma a mensagem.
class Outsider::Teams::Batches::Sender
  Batches = Outsider::Teams::Batches
  GraphError = Outsider::Teams::Graph::Client::Error
  ATTEMPTS = 3

  # a cópia guardada com o jeito do arquivo enviado pela tela (é o que Files#upload espera)
  StoredFile = Data.define(:io, :original_filename, :content_type, :size) do
    delegate :read, :rewind, to: :io
  end

  def initialize(batch)
    @batch = batch
    @thread = batch.thread
    @link = @thread.link
  end

  # true: ainda tem lote para mandar
  def perform
    return false unless @batch.status == 'sending'
    return give_up('not_connected') unless @link.status == 'active'

    settle_delivered
    lot = @batch.items_in('stored').first(Outsider::TeamsBatch::LOT)
    return finish if lot.empty?

    ready = lot.filter_map { |item| upload(item) }
    deliver(ready) if ready.any?
    more = @batch.reload.items_in('stored').any?
    more ? Batches.notify(@batch) : finish
    more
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

  # foto no OneDrive/SharePoint; devolve a linha já com o anexo, ou nil (falhou: fica guardada para tentar de novo)
  def upload(item)
    return item if item['attachment'].present?

    attachment = attempt { stored_file(item) { |file| Outsider::Teams::Graph::Files.new(@link).upload(@thread, file) } }
    @batch.change_items!(item['n'], 'attachment' => attachment)
    item.merge('attachment' => attachment)
  rescue Outsider::Teams::Graph::Client::Reconnect
    raise
  rescue GraphError, ActiveStorage::FileNotFoundError, ActiveRecord::RecordNotFound => e
    failed([item], e)
    nil
  end

  def stored_file(item)
    blob = ActiveStorage::Blob.find(item['blob_id'])
    blob.open { |io| yield StoredFile.new(io, item['name'], blob.content_type, blob.byte_size) }
  end

  def deliver(lot)
    numbers = lot.pluck('n')
    message = build_message(lot)
    # a tela já sabe que esta mensagem é deste envio (mostra no cartão, não solta na conversa)
    @batch.change_items!(numbers, 'message_id' => message.id)
    Batches.notify(@batch)
    attempt { Outsider::Teams::Graph::Outbound.new(message).perform(raise_errors: true) }
    delivered(numbers)
  rescue GraphError => e
    message&.destroy
    @batch.change_items!(numbers, 'message_id' => nil)
    raise if e.is_a?(Outsider::Teams::Graph::Client::Reconnect)

    failed(lot, e)
  end

  # a legenda e a citação vão na primeira mensagem do envio
  def build_message(lot)
    first = @batch.sent_count.zero?
    @thread.messages.create!(mine: true, sender_name: @link.display_name || @batch.user.name, sender_ms_id: @link.ms_user_id,
                             content: first ? @batch.caption : nil, reply_to_graph_id: @batch.reply_to_graph_id,
                             quote: first ? @batch.quote : nil, attachments: lot.pluck('attachment'), status: 'sending',
                             sent_at: Time.current)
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

    @thread.update!(last_message_preview: "Você: 📷 #{@batch.caption.presence&.squish || "#{@batch.sent_count} fotos"}".first(160))
  end
end
