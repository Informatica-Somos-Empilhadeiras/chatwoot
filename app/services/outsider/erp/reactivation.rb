# OUTSIDER (Agenda > Reativar): clientes que compraram nos últimos 2 anos e estão há N dias sem pedido (N nas
# Configurações do ERP, aba Follow-ups; padrão 90). Lê os pedidos de venda de cada unidade agrupados por cliente, com o
# total e a quantidade de pedidos, os que mais compraram primeiro. "Minhas" = os clientes em que a pessoa foi a vendedora
# do último pedido. Só leitura; fica 30 minutos no Redis.
class Outsider::Erp::Reactivation
  S = Outsider::Erp::Sql
  LIMIT = 100
  YEARS = 2
  TTL = 30.minutes

  def initialize(account, client: nil)
    @account = account
    @settings = Outsider::Erp::Settings.new(account)
    @client = client || Outsider::Erp::Client.new(@settings)
    @schema = Outsider::Erp::Schema.new(account, client: @client)
  end

  # seller: código do vendedor no ERP (nil = todos)
  def list(seller: nil, days: nil)
    days = (days || @settings.reactivate_days).to_i.clamp(30, 730)
    selects = @settings.companies.filter_map { |company| bank_select(company, days, seller) }
    return { 'days' => days, 'items' => [] } if selects.empty?

    sql = "SELECT X.* FROM (#{selects.join(' UNION ALL ')}) X ORDER BY X.total DESC LIMIT #{LIMIT}"
    { 'days' => days, 'items' => enrich(cached(sql) { @client.query_execute(sql, read_timeout: 25).grep(Hash) }.map { |row| item(row) }) }
  end

  private

  def bank_select(company, days, seller) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    picked = { date: %w[PedidoData], client: %w[CodigoCliente], total: %w[total Total], seller: %w[Vendedor] }
             .transform_values { |names| @schema.pick(company, 'pedido', names) }
    return unless picked[:date] && picked[:client]

    bank = S.ident(company)
    date = "P.#{S.column(picked[:date])}"
    total = picked[:total] ? "SUM(IFNULL(P.#{S.column(picked[:total])}, 0))" : '0'
    seller_sql = seller && picked[:seller] ? " AND P.#{S.column(picked[:seller])} = #{S.int(seller)}" : ''
    return if seller && !picked[:seller]

    "SELECT #{S.str(company)} AS banco, P.#{S.column(picked[:client])} AS cliente_codigo, MAX(#{date}) AS ultima, " \
      "COUNT(*) AS pedidos, #{total} AS total, MAX(#{client_name(company)}) AS cliente, MAX(#{client_city(company)}) AS cidade " \
      "FROM #{bank}.pedido P LEFT JOIN #{bank}.clientes C ON C.CodigoCliente = P.#{S.column(picked[:client])} " \
      "WHERE P.#{S.column(picked[:client])} > 0 AND #{date} >= DATE_SUB(CURDATE(), INTERVAL #{YEARS} YEAR)#{seller_sql} " \
      "GROUP BY P.#{S.column(picked[:client])} HAVING MAX(#{date}) < DATE_SUB(CURDATE(), INTERVAL #{Integer(days)} DAY)"
  end

  def client_name(company)
    column = @schema.pick(company, 'clientes', %w[Nome RazaoSocial])
    column ? "C.#{S.column(column)}" : "''"
  end

  def client_city(company)
    city = @schema.pick(company, 'clientes', %w[Cidade])
    uf = @schema.pick(company, 'clientes', %w[UF Estado])
    return "''" unless city

    uf ? "CONCAT(IFNULL(C.#{S.column(city)}, ''), '/', IFNULL(C.#{S.column(uf)}, ''))" : "C.#{S.column(city)}"
  end

  def cached(sql)
    key = "outsider_erp:#{@account.id}:reactivation:#{Digest::SHA256.hexdigest(sql)}"
    raw = Redis::Alfred.get(key)
    return JSON.parse(raw) if raw

    rows = yield
    Redis::Alfred.set(key, rows.to_json, ex: TTL.to_i)
    rows
  end

  def item(row)
    last = row['ultima'].to_s.first(10)
    { 'empresa' => row['banco'], 'cliente_codigo' => row['cliente_codigo'].to_i, 'cliente' => row['cliente'].to_s.squish,
      'cidade' => row['cidade'].to_s.squish.delete_suffix('/').presence, 'ultima' => last, 'pedidos' => row['pedidos'].to_i,
      'total' => row['total'].to_f.round(2), 'dias' => days_since(last) }
  end

  def days_since(value)
    (Time.zone.today - Date.iso8601(value)).to_i
  rescue ArgumentError
    nil
  end

  def enrich(rows)
    links = Outsider::Erp::Records::ContactFinder.new(@account).for_clients(rows.map { |row| [row['empresa'], row['cliente_codigo']] })
    contacts = @account.contacts.where(id: links.values.pluck('contact_id').uniq).index_by(&:id)
    rows.map do |row|
      link = links[[row['empresa'], row['cliente_codigo']]]
      contact = link && contacts[link['contact_id']]
      row.merge('contact' => contact && { 'id' => contact.id, 'name' => contact.name, 'phone_number' => contact.phone_number,
                                          'thumbnail' => contact.avatar_url, 'conversation_id' => link['conversation_id'] })
    end
  end
end
