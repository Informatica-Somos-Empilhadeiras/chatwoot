# OUTSIDER (fotos em lote): as fotos de um envio reduzidas para caberem juntas dentro de uma mensagem do Teams, que aceita até
# 4 MB de imagens. Só entra quando a Microsoft não aceita todas como anexo (Sender). Devolve [{ body:, content_type: }] na
# mesma ordem, ou nil quando são tantas que ficariam ilegíveis, ou quando há vídeo ou foto que não abre.
class Outsider::Teams::Batches::SmallImages
  # em base64 as fotos crescem um terço
  LIMIT = 2.9.megabytes.to_i
  # abaixo disto, por foto, já não dá para ler uma placa
  MIN_BYTES = 45.kilobytes
  QUALITY = 65
  MAX_SIDE = 1600
  # quanto uma foto comum ocupa por ponto nesta qualidade
  BYTES_PER_PIXEL = 0.13
  TRIES = 3

  def initialize(items)
    @items = items
  end

  def perform
    return if LIMIT / @items.size < MIN_BYTES || @items.any? { |item| !item['type'].to_s.start_with?('image/') }

    side = [Math.sqrt(LIMIT / @items.size / BYTES_PER_PIXEL * 4 / 3), MAX_SIDE].min
    TRIES.times do
      bodies = @items.map { |item| shrink(item, side.to_i) }
      total = bodies.sum(&:bytesize)
      return bodies.map { |body| { body: body, content_type: 'image/jpeg' } } if total <= LIMIT

      side *= Math.sqrt(LIMIT / total.to_f) * 0.93
    end
    nil
  rescue Vips::Error, ImageProcessing::Error, ActiveStorage::FileNotFoundError, ActiveRecord::RecordNotFound => e
    Rails.logger.warn("[outsider_teams_batches] small images: #{e.class} #{e.message.to_s.first(200)}")
    nil
  end

  private

  def shrink(item, side)
    ActiveStorage::Blob.find(item['blob_id']).open do |file|
      small = ImageProcessing::Vips.source(file.path).resize_to_limit(side, side).convert('jpg').saver(quality: QUALITY, strip: true).call
      File.binread(small.path)
    ensure
      small&.close!
    end
  end
end
