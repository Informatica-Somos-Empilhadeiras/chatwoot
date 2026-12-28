# OUTSIDER (fotos em lote): a pasta de um envio no Teams. Cria (ou acha, se já existe uma com o mesmo nome: as fotos novas se
# juntam às que estão lá, nada é apagado), dá o nome de cada arquivo e monta o que a mensagem mostra.
#   As fotos e os vídeos são numerados na ordem escolhida, continuando de onde a pasta parou ("Foto 001.jpg"); documento
#   (o relatório em PDF) fica com o próprio nome.
class Outsider::Teams::Batches::Folder
  MAX_NAME = 120
  # o que o SharePoint não aceita em nome de pasta
  FORBIDDEN = %r{[/\\:*?"<>|\x00-\x1f]}
  PDF = 'application/pdf'.freeze

  # o nome como ele vai ficar; nil quando não sobra nada
  def self.clean(name)
    name.to_s.gsub(FORBIDDEN, '-').squish.sub(/\A[~.\s]+/, '').first(MAX_NAME).sub(/[.\s]+\z/, '').presence
  end

  def self.pdf?(item)
    item['type'] == PDF || File.extname(item['name'].to_s).casecmp?('.pdf')
  end

  def initialize(batch)
    @batch = batch
    @files = Outsider::Teams::Graph::Files.new(batch.thread.link)
  end

  # a pasta no OneDrive ou na pasta do canal, pronta para receber
  def ready!
    return if @batch.folder['item_id'].present?

    found = @files.folder(@batch.thread, @batch.folder['name'])
    # tentando de novo, a numeração continua a mesma
    @batch.update!(folder: found.merge('before' => found.delete('children')).merge(@batch.folder.compact))
  end

  def name_of(item)
    return item['name'] unless media?(item)

    number = @batch.folder['before'].to_i + @batch.items.select { |row| media?(row) }.index { |row| row['n'] == item['n'] } + 1
    extension = File.extname(item['name']).downcase.presence || '.jpg'
    "#{video?(item) ? 'Video' : 'Foto'} #{number.to_s.rjust(3, '0')}#{extension}"
  end

  # o anexo da mensagem no Chatwoot. A miniatura sai do arquivo da capa, lá na Microsoft (drive_id e item_id são os dele)
  def attachment(items)
    { 'kind' => 'folder', 'name' => @batch.folder['name'], 'summary' => summary(items), 'web_url' => @batch.folder['url'],
      'source' => Outsider::Teams::Graph::Files.source(@batch.folder['url']) }
      .merge(cover_item(items)['attachment'].to_h.slice('drive_id', 'item_id'))
  end

  # o relatório em PDF, se houver; senão a primeira foto
  def cover_item(items)
    items.find { |item| self.class.pdf?(item) } || items.find { |item| item['type'].to_s.start_with?('image/') } || items.first
  end

  private

  def video?(item) = item['type'].to_s.start_with?('video/')
  def media?(item) = item['type'].to_s.start_with?('image/', 'video/')

  # "38 fotos · 1 vídeo · 1 PDF"
  def summary(items)
    videos = items.count { |item| video?(item) }
    documents = items.count { |item| !media?(item) }
    { 'foto' => items.size - videos - documents, 'vídeo' => videos, 'PDF' => documents }
      .select { |_word, count| count.positive? }.map { |word, count| "#{count} #{count == 1 ? word : "#{word}s"}" }.join(' · ')
  end
end
