# OUTSIDER (fotos em lote): a pasta de fotos dentro de uma mensagem do Teams. Vai como cartão (Adaptive Card): a capa, o nome,
# quantas fotos e os botões. Se a Microsoft não aceitar o cartão, vai como texto com a capa e os links.
#   Pasta de um canal, dois botões: "Abrir no computador" mostra a pasta em uma janela dentro do Teams (inside_teams). O Teams do
#   celular não abre essa janela ("este aplicativo não foi adicionado"), e o cartão não sabe em que aparelho está: "Abrir no
#   celular" é o endereço da pasta. A capa não é um link, porque só um dos dois funcionaria; tocar nela mostra a imagem grande.
#   Pasta do OneDrive (conversa direta): um botão, "Abrir pasta", com o endereço.
#   parts: o que entra na mensagem, { html:, attachments:, hosted: } (Outbound).
#   parse: o anexo do Chatwoot a partir do cartão de uma mensagem que chegou do Teams (nil: não é uma pasta).
module Outsider::Teams::Graph::FolderCard
  TYPE = 'application/vnd.microsoft.card.adaptive'.freeze
  OPEN = 'Abrir pasta'.freeze
  COMPUTER = 'Abrir no computador'.freeze
  PHONE = 'Abrir no celular'.freeze
  # o aplicativo SharePoint, que já vem no Teams: é ele que mostra a pasta na janela
  SHAREPOINT_APP = '2a527703-1f6f-4559-a332-d8a7d288cd88'.freeze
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
    actions = links(folder).map { |title, url| { type: 'Action.OpenUrl', title: title, url: url } }
    tap = { selectAction: actions.first } if actions.one?
    title = [{ type: 'TextBlock', text: "#{ICON} #{plain(folder['name'])}", weight: 'Bolder', size: 'Medium', wrap: true },
             { type: 'TextBlock', text: folder['summary'], isSubtle: true, spacing: 'None', wrap: true }]
    columns = [{ type: 'Column', width: 'stretch', verticalContentAlignment: 'Center', items: title }]
    if cover
      image = { type: 'Image', url: COVER, altText: 'Capa da pasta', width: '160px', msTeams: { allowExpand: true } }.merge(tap.to_h)
      columns.unshift({ type: 'Column', width: 'auto', items: [image] })
    end
    { '$schema': 'http://adaptivecards.io/schemas/adaptive-card.json', type: 'AdaptiveCard', version: '1.4',
      body: [{ type: 'ColumnSet', columns: columns }.merge(tap.to_h)], actions: actions }
  end

  def links(folder)
    inside = inside_teams(folder)
    inside ? { COMPUTER => inside, PHONE => folder['web_url'] } : { OPEN => folder['web_url'] }
  end

  # o link que abre a pasta sem sair do Teams (nil: a pasta não é de um canal). A Microsoft não tem um link próprio para pasta;
  # este mostra, em uma janela do Teams, a página da biblioteca já dentro da pasta.
  def inside_teams(folder)
    return unless Outsider::Teams::Graph::Files.source(folder['web_url']) == 'sharepoint'

    uri = URI.parse(folder['web_url'])
    library = uri.path[%r{\A/(?:sites|teams)/[^/]+/[^/]+(?=/.)}]
    return unless library

    page = "https://#{uri.host}#{library}/Forms/AllItems.aspx?id=#{ERB::Util.url_encode(URI.decode_uri_component(uri.path))}"
    context = { contentUrl: page, websiteUrl: folder['web_url'], name: folder['name'], openMode: 'modal' }
    "https://teams.microsoft.com/l/stage/#{SHAREPOINT_APP}/0?context=#{ERB::Util.url_encode(context.to_json)}"
  end

  # no cartão, *, _ e [ ] mudam a letra ou viram link
  def plain(name)
    name.to_s.gsub(/([\\*_\[\]])/) { "\\#{Regexp.last_match(1)}" }
  end

  def text(folder, cover)
    escape = ERB::Util.method(:html_escape)
    ["<b>#{ICON} #{escape.call(folder['name'])}</b>", escape.call(folder['summary']), (%(<img src="#{COVER}" width="320">) if cover),
     links(folder).map { |title, url| %(<a href="#{escape.call(url)}">#{title}</a>) }.join(' · ')].compact.join('<br>')
  end

  def parse(attachment)
    return unless attachment['contentType'] == TYPE

    card = JSON.parse(attachment['content'].to_s)
    urls = Array(card['actions']).select { |action| action['type'] == 'Action.OpenUrl' }.to_h { |action| action.values_at('title', 'url') }
    url = urls[PHONE] || urls[OPEN]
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
