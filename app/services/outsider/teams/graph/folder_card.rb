# OUTSIDER (fotos em lote): a pasta de fotos dentro de uma mensagem do Teams. Vai como cartão (Adaptive Card): a capa, o nome,
# quantas fotos e o botão "Abrir pasta". Se a Microsoft não aceitar o cartão, vai como texto com a capa e o link.
#   parts: o que entra na mensagem, { html:, attachments:, hosted: } (Outbound).
#   parse: o anexo do Chatwoot a partir do cartão de uma mensagem que chegou do Teams (nil: não é uma pasta).
module Outsider::Teams::Graph::FolderCard
  TYPE = 'application/vnd.microsoft.card.adaptive'.freeze
  OPEN = 'Abrir pasta'.freeze
  ICON = '📁'.freeze
  COVER = '../hostedContents/1/$value'.freeze

  module_function

  # folder: o anexo guardado na mensagem; cover: { body:, content_type: } ou nil; style: :card ou :text
  def parts(folder, cover, style)
    hosted = [cover].compact.map do |image|
      { '@microsoft.graph.temporaryId' => '1', 'contentBytes' => Base64.strict_encode64(image[:body]), 'contentType' => image[:content_type] }
    end
    return { html: text(folder, cover), attachments: [], hosted: hosted } if style == :text

    # um id novo por mensagem: repetido, o Teams do celular mostra o cartão de outra
    id = SecureRandom.hex(16)
    { html: %(<attachment id="#{id}"></attachment>), hosted: hosted,
      attachments: [{ id: id, contentType: TYPE, contentUrl: nil, content: card(folder, cover).to_json, name: nil, thumbnailUrl: nil }] }
  end

  def card(folder, cover)
    open = { type: 'Action.OpenUrl', title: OPEN, url: folder['web_url'] }
    title = [{ type: 'TextBlock', text: "#{ICON} #{plain(folder['name'])}", weight: 'Bolder', size: 'Medium', wrap: true },
             { type: 'TextBlock', text: folder['summary'], isSubtle: true, spacing: 'None', wrap: true }]
    columns = [{ type: 'Column', width: 'stretch', verticalContentAlignment: 'Center', items: title }]
    if cover
      image = { type: 'Image', url: COVER, altText: 'Capa da pasta', width: '160px', selectAction: open }
      columns.unshift({ type: 'Column', width: 'auto', items: [image] })
    end
    { '$schema': 'http://adaptivecards.io/schemas/adaptive-card.json', type: 'AdaptiveCard', version: '1.4',
      body: [{ type: 'ColumnSet', columns: columns, selectAction: open }], actions: [open] }
  end

  # no cartão, *, _ e [ ] mudam a letra ou viram link
  def plain(name)
    name.to_s.gsub(/([\\*_\[\]])/) { "\\#{Regexp.last_match(1)}" }
  end

  def text(folder, cover)
    escape = ERB::Util.method(:html_escape)
    ["<b>#{ICON} #{escape.call(folder['name'])}</b>", escape.call(folder['summary']), (%(<img src="#{COVER}" width="320">) if cover),
     %(<a href="#{escape.call(folder['web_url'])}">#{OPEN}</a>)].compact.join('<br>')
  end

  def parse(attachment)
    return unless attachment['contentType'] == TYPE

    card = JSON.parse(attachment['content'].to_s)
    url = Array(card['actions']).find { |action| action['type'] == 'Action.OpenUrl' && action['title'] == OPEN }.to_h['url']
    items = Array(card['body']).flat_map { |part| Array(part['columns']) }.flat_map { |column| Array(column['items']) }
    name, summary = items.select { |item| item['type'] == 'TextBlock' }.pluck('text')
    return unless name.to_s.start_with?(ICON) && Outsider::Teams::Graph::Files.microsoft_url?(url)

    cover = items.find { |item| item['type'] == 'Image' }.to_h['url']
    { 'kind' => 'folder', 'name' => name.delete_prefix(ICON).strip.gsub(/\\([\\*_\[\]])/, '\1'), 'summary' => summary, 'web_url' => url,
      'hosted' => (cover if Outsider::Teams::Graph::Client.graph_url?(cover)), 'source' => Outsider::Teams::Graph::Files.source(url) }.compact
  rescue JSON::ParserError, TypeError, NoMethodError
    # cartão de outro aplicativo, com outro formato
    nil
  end
end
