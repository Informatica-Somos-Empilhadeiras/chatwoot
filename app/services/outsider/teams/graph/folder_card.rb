# OUTSIDER (fotos em lote): a pasta de fotos dentro de uma mensagem do Teams. Vai como cartão (Adaptive Card): a capa, o nome,
# quantas fotos e os botões. Se a Microsoft não aceitar o cartão, vai como texto com a capa e os links.
#   Pasta de um canal, dois botões: "Abrir no computador" mostra a pasta em uma janela dentro do Teams (inside_teams). O Teams do
#   celular não abre essa janela ("este aplicativo não foi adicionado"): lá é "Abrir no celular", com o link que o app do
#   OneDrive abre (app_link). Quem escolhe é a largura do cartão (targetWidth), porque ele não sabe em que aparelho está; o
#   Teams do iPhone ignora a largura e mostra os dois. Por isso cada botão diz de quem é, e a capa não é um link.
#   Pasta do OneDrive (conversa direta): um botão, "Abrir pasta", com o mesmo tipo de link do celular.
#   parts: o que entra na mensagem, { html:, attachments:, hosted: } (Outbound).
#   parse: o anexo do Chatwoot a partir do cartão de uma mensagem que chegou do Teams (nil: não é uma pasta).
module Outsider::Teams::Graph::FolderCard
  TYPE = 'application/vnd.microsoft.card.adaptive'.freeze
  OPEN = 'Abrir pasta'.freeze
  COMPUTER = 'Abrir no computador'.freeze
  PHONE = 'Abrir no celular'.freeze
  # celular em pé é "narrow"; a conversa no computador é "standard" ou "wide"
  WIDTHS = { COMPUTER => 'atLeast:standard', PHONE => 'atMost:narrow' }.freeze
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
    buttons = links(folder).map do |title, url|
      { type: 'ActionSet', targetWidth: WIDTHS[title], actions: [{ type: 'Action.OpenUrl', title: title, url: url }] }.compact
    end
    tap = { selectAction: buttons.first[:actions].first } if buttons.one?
    title = [{ type: 'TextBlock', text: "#{ICON} #{plain(folder['name'])}", weight: 'Bolder', size: 'Medium', wrap: true },
             { type: 'TextBlock', text: folder['summary'], isSubtle: true, spacing: 'None', wrap: true }]
    columns = [{ type: 'Column', width: 'stretch', verticalContentAlignment: 'Center', items: title }]
    if cover
      image = { type: 'Image', url: COVER, altText: 'Capa da pasta', width: '160px', msTeams: { allowExpand: true } }.merge(tap.to_h)
      columns.unshift({ type: 'Column', width: 'auto', items: [image] })
    end
    { '$schema': 'http://adaptivecards.io/schemas/adaptive-card.json', type: 'AdaptiveCard', version: '1.5',
      body: [{ type: 'ColumnSet', columns: columns }.merge(tap.to_h), *buttons] }
  end

  def links(folder)
    inside = inside_teams(folder)
    inside ? { COMPUTER => inside, PHONE => app_link(folder['web_url']) } : { OPEN => app_link(folder['web_url']) }
  end

  # o endereço da pasta no formato do "Copiar link" da Microsoft (:f: pasta, /r/ para quem já tem acesso: não muda permissão).
  # É o que o app do OneDrive reconhece no celular; sem o app, e no computador, abre a mesma pasta no navegador.
  def app_link(url)
    return url if Outsider::Teams::Graph::Files.source(url) == 'link'

    url.sub(%r{\A(https://[^/]+\.sharepoint\.com)/(?=(?:sites|teams|personal)/)}, '\1/:f:/r/')
  end

  # o contrário de app_link: o endereço que a API da Microsoft entende
  def plain_link(url)
    url.to_s.sub(%r{\A(https://[^/]+)/:f:/r/}, '\1/')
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
    urls = buttons(card).to_h { |action| action.values_at('title', 'url') }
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

  # os do corpo do cartão (ActionSet) e, nos cartões de antes, os do rodapé
  def buttons(card)
    [*Array(card['body']).flat_map { |part| part['actions'] }, *card['actions']].compact.select { |action| action['type'] == 'Action.OpenUrl' }
  end
end
