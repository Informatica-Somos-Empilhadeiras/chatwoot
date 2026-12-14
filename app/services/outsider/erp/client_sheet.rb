# OUTSIDER (Contatos > Empresas): a página da empresa, que é um cliente do ERP (empresa = banco da unidade + CodigoCliente).
# Junta o cadastro (Outsider::Erp::CustomerRecord), as pessoas do chat ligadas a ele (ContactFinder), as compras (último
# pedido, total e quantidade em 12 meses), o que ele compra (ranking de produtos e serviços dos pedidos de 12 meses), os
# documentos em andamento (orçamentos em negociação, OS abertas), locação (contratos e máquinas) e os follow-ups do ERP.
# Só leitura, sempre no banco da unidade e pelo código; cada parte que falhar volta vazia com o motivo, sem derrubar a página.
class Outsider::Erp::ClientSheet
  S = Outsider::Erp::Sql
  class NotFound < StandardError; end

  RANKING = 10
  OPEN_DOCS = 6
  MONTHS = 12

  def initialize(account, user: nil, client: nil)
    @account = account
    @user = user
    @settings = Outsider::Erp::Settings.new(account)
    @client = client || Outsider::Erp::Client.new(@settings)
    @schema = Outsider::Erp::Schema.new(account, client: @client)
    @errors = []
  end

  def build(company, code) # rubocop:disable Metrics/AbcSize
    company = company.to_s
    code = code.to_i
    raise ArgumentError, 'empresa' unless @settings.companies.include?(company)

    record = Outsider::Erp::CustomerRecord.new(@account, client: @client).find(company, code)
    raise NotFound if record.blank? || record['codigo'].blank?

    people = Outsider::Erp::Records::ContactFinder.new(@account).for_client(company, code)
    {
      'empresa' => company, 'empresa_nome' => @settings.company_names[company].presence || company, 'codigo' => code,
      'cliente' => record, 'pessoas' => people['contacts'], 'conversation_id' => people['conversation_id'],
      'compras' => part { purchases(company, code) }, 'ranking' => part { ranking(company, code) },
      'abertos' => part { open_docs(company, code) }, 'locacao' => part { rentals(company, code) },
      'followups' => part { followups(company, code) }, 'erros' => @errors.uniq
    }
  end

  # o cartão da empresa (página da pessoa e painel do chat): cadastro e compras
  def brief(company, code)
    company = company.to_s
    raise ArgumentError, 'empresa' unless @settings.companies.include?(company)

    record = Outsider::Erp::CustomerRecord.new(@account, client: @client).find(company, code)
    raise NotFound if record.blank? || record['codigo'].blank?

    { 'empresa' => company, 'empresa_nome' => @settings.company_names[company].presence || company, 'codigo' => code.to_i,
      'cliente' => record, 'compras' => part { purchases(company, code.to_i) },
      'pessoas' => Outsider::Erp::Records::ContactFinder.new(@account).for_client(company, code)['contacts'].size,
      'erros' => @errors.uniq }
  end

  private

  def part
    yield
  rescue Outsider::Erp::Client::Error, ArgumentError => e
    @errors << e.message.to_s.first(120)
    nil
  end

  def since = (Time.zone.today << MONTHS).iso8601

  # último pedido, total e quantidade de pedidos nos últimos 12 meses (pedido de venda do ERP)
  def purchases(company, code) # rubocop:disable Metrics/AbcSize
    date = @schema.pick(company, 'pedido', %w[PedidoData])
    total = @schema.pick(company, 'pedido', %w[total Total])
    client = @schema.pick(company, 'pedido', %w[CodigoCliente])
    return {} unless date && client

    sum = total ? "SUM(CASE WHEN P.#{S.column(date)} >= #{S.date(since)} THEN IFNULL(P.#{S.column(total)}, 0) ELSE 0 END)" : '0'
    sql = "SELECT MAX(P.#{S.column(date)}) AS ultima, #{sum} AS total_12m, " \
          "SUM(CASE WHEN P.#{S.column(date)} >= #{S.date(since)} THEN 1 ELSE 0 END) AS pedidos_12m, COUNT(*) AS pedidos " \
          "FROM #{S.ident(company)}.pedido P WHERE P.#{S.column(client)} = #{S.int(code)}"
    row = @client.query_execute(sql).grep(Hash).first.to_h
    { 'ultima' => row['ultima'].to_s.first(10).presence, 'total_12m' => row['total_12m'].to_f.round(2),
      'pedidos_12m' => row['pedidos_12m'].to_i, 'pedidos' => row['pedidos'].to_i }
  end

  # o que o cliente compra: itens dos pedidos dos últimos 12 meses, por valor
  def ranking(company, code) # rubocop:disable Metrics/AbcSize
    picked = ranking_columns(company)
    return [] unless picked

    bank = S.ident(company)
    sql = "SELECT D.CodigoProduto AS codigo, MAX(#{product_name(company)}) AS descricao, " \
          "SUM(IFNULL(D.#{S.column(picked[:qtd])}, 0)) AS quantidade, " \
          "SUM(IFNULL(D.#{S.column(picked[:total])}, 0)) AS total, MAX(P.#{S.column(picked[:date])}) AS ultima, " \
          "MIN(D.#{S.column(picked[:unit])}) AS minimo, MAX(D.#{S.column(picked[:unit])}) AS maximo " \
          "FROM #{bank}.detalhepedido D JOIN #{bank}.pedido P ON P.CodigoPedido = D.CodigoPedido " \
          "LEFT JOIN #{bank}.produtos R ON R.CodigoProduto = D.CodigoProduto " \
          "WHERE P.#{S.column(picked[:client])} = #{S.int(code)} AND P.#{S.column(picked[:date])} >= #{S.date(since)} " \
          "GROUP BY D.CodigoProduto ORDER BY total DESC LIMIT #{RANKING}"
    @client.query_execute(sql).grep(Hash).map do |row|
      { 'codigo' => row['codigo'].to_i, 'descricao' => row['descricao'].to_s.squish, 'quantidade' => row['quantidade'].to_f,
        'total' => row['total'].to_f.round(2), 'ultima' => row['ultima'].to_s.first(10), 'minimo' => row['minimo'].to_f,
        'maximo' => row['maximo'].to_f }
    end
  end

  def ranking_columns(company)
    picked = {
      date: @schema.pick(company, 'pedido', %w[PedidoData]), client: @schema.pick(company, 'pedido', %w[CodigoCliente]),
      qtd: @schema.pick(company, 'detalhepedido', %w[Quantidade quantidade]),
      total: @schema.pick(company, 'detalhepedido', %w[TotalLinha]),
      unit: @schema.pick(company, 'detalhepedido', %w[PrecoUnitario precounitario])
    }
    picked.values.all? ? picked : nil
  end

  def product_name(company)
    column = @schema.pick(company, 'produtos', %w[Descricao DescricaoProduto Nome])
    column ? "R.#{S.column(column)}" : "''"
  end

  # orçamentos em negociação e OS em aberto (as mesmas listas da seção ERP, filtradas pelo cliente)
  def open_docs(company, code)
    clients = [[company, code]]
    docs = []
    docs += records('quotes', view: 'negotiation', clients: clients) if @settings.quotes_enabled?
    docs += records('orders', view: 'open', clients: clients) if @settings.orders_enabled?
    docs
  end

  def records(kind, view:, clients:)
    lister = Outsider::Erp::Records::Lister.new(@account, kind, user: @user, client: @client)
    lister.page(view: view, clients: clients, per: OPEN_DOCS)[:items].map do |row|
      row.slice('banco', 'numero', 'data', 'status', 'total', 'pessoa', 'substatus', 'equipamento').merge('kind' => kind)
    end
  end

  def rentals(company, code)
    Outsider::Erp::Rentals::ClientSummary.new(@account).build([{ 'empresa' => company, 'codigo' => code }])
  end

  def followups(company, code)
    reader = Outsider::Erp::Followups.new(@account, client: @client)
    { 'abertos' => reader.list(view: 'open', clients: [[company, code]], limit: 20),
      'recentes' => reader.list(view: 'done', clients: [[company, code]], limit: 10) }
  end
end
