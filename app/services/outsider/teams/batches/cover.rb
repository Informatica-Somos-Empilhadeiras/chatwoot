# OUTSIDER (fotos em lote): a capa da pasta que vai na mensagem do Teams: a primeira página do relatório em PDF, se houver, ou
# a primeira foto. A página do PDF é a miniatura que a Microsoft faz (demora um pouco depois que o arquivo chega lá); se ela não
# vier, fica a primeira foto. Devolve { body:, content_type: } ou nil: sem capa a pasta vai do mesmo jeito.
class Outsider::Teams::Batches::Cover
  TRIES = 4
  WAIT = 2
  WIDTH = 480
  PHOTO_HEIGHT = 360
  MAX = 1.megabyte

  def initialize(batch, items)
    @files = Outsider::Teams::Graph::Files.new(batch.thread.link)
    @items = items
  end

  def perform
    pdf = @items.find { |item| Outsider::Teams::Batches::Folder.pdf?(item) }
    (pdf && first_page(pdf)) || photo
  end

  private

  def first_page(item)
    TRIES.times do |try|
      pause(WAIT) if try.positive?
      url = @files.thumbnail_url(item['attachment'], 'large')
      next unless url

      body = +''.b
      Outsider::Teams::Graph::Files.stream(url) { |chunk| body << chunk }
      return jpeg(body) { |image| image.resize_to_limit(WIDTH, nil) } if body.bytesize.between?(1, MAX * 5)
    rescue Outsider::Teams::Graph::Client::Reconnect
      raise
    rescue Outsider::Teams::Graph::Client::Error
      next
    end
    nil
  rescue Vips::Error, ImageProcessing::Error
    nil
  end

  def photo
    @items.lazy.select { |item| item['type'].to_s.start_with?('image/') && item['blob_id'].present? }.first(3).each do |item|
      ActiveStorage::Blob.find(item['blob_id']).open do |file|
        return jpeg(File.binread(file.path)) { |image| image.resize_to_fill(WIDTH, PHOTO_HEIGHT) }
      end
    rescue Vips::Error, ImageProcessing::Error, ActiveStorage::FileNotFoundError, ActiveRecord::RecordNotFound
      # formato que o servidor não abre: a próxima
      next
    end
    nil
  end

  def jpeg(body)
    source = Tempfile.new('capa', binmode: true)
    source.write(body)
    source.flush
    result = yield(ImageProcessing::Vips.source(source.path)).convert('jpg').saver(quality: 78, strip: true, background: 255).call
    { body: File.binread(result.path), content_type: 'image/jpeg' }
  ensure
    source&.close!
    result&.close!
  end

  def pause(seconds)
    sleep(seconds)
  end
end
