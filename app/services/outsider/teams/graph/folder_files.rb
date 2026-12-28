# OUTSIDER (fotos em lote): o que há dentro de uma pasta de fotos do Teams, para ela abrir no próprio Chatwoot e no app da
# Somos (TeamsFolderGallery.vue) em vez de uma aba do navegador. Uma pergunta só à Microsoft, com as miniaturas junto; nada
# fica gravado aqui. Cada arquivo sai no mesmo formato dos anexos de uma mensagem (Json#attachments).
class Outsider::Teams::Graph::FolderFiles
  PAGE = 200
  MAX_PAGES = 3
  FIELDS = 'id,name,size,file,folder,webUrl,parentReference'.freeze

  def initialize(link, message, index)
    @client = Outsider::Teams::Graph::Client.new(link)
    @message = message
    @index = index
  end

  # as fotos e os vídeos na ordem do nome ("Foto 001.jpg"); subpasta fica de fora
  def list
    items = children.reject { |item| item['folder'] }.sort_by { |item| item['name'].to_s.downcase }
    items.each_with_index.map { |item, position| file(item, position) }
  end

  private

  def children
    share = Outsider::Teams::Graph::Files.share_id(Outsider::Teams::Graph::FolderCard.plain_link(@message.attachments[@index]['web_url']))
    path = "/shares/#{share}/driveItem/children?$top=#{PAGE}&$select=#{FIELDS}&$expand=thumbnails($select=large)"
    items = []
    MAX_PAGES.times do
      data = @client.get(path)
      items.concat(Array(data['value']))
      path = data['@odata.nextLink'].presence
      break unless path
    end
    items
  end

  def file(item, position)
    files = Outsider::Teams::Graph::Files
    stored = { 'kind' => files.image?(item['name']) ? 'image' : 'file', 'drive_id' => item.dig('parentReference', 'driveId'), 'item_id' => item['id'],
               'name' => item['name'], 'size' => item['size'], 'mime' => item.dig('file', 'mimeType'), 'web_url' => item['webUrl'] }.compact
    url = ->(kind) { files.media_url(@message, @index, kind, file: stored) }
    kind = files.kind_of(stored)
    thumb = Array(item['thumbnails']).first&.dig('large', 'url')
    { index: position, kind: kind, name: item['name'], size: item['size'], extension: files.extension(item['name']),
      # a miniatura vem direto da Microsoft (endereço temporário dela), sem passar pelo servidor
      thumb_url: files.microsoft_url?(thumb) ? thumb : url.call('image'), download_url: url.call('download'),
      full_url: (url.call('full') if kind == 'image'), video_url: (url.call('video') if kind == 'video'), edit_url: item['webUrl'] }
  end
end
