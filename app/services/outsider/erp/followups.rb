# OUTSIDER (Agenda): os follow-ups do ERP (tabela followup de cada unidade, a "Agenda de Ligações / Relação de
# Follow-Up" do Mais Prático). Um follow-up é de um documento (Origem + CodigoOrigem: orçamento, OS, pedido, contrato,
# fatura...) e tem a data de retorno, a situação (ABERTO, CONCLUÍDO, CANCELADO), o vendedor e a observação. Só leitura
# aqui (a gravação é do Outsider::Erp::FollowupWriter), sempre com o nome do banco da unidade na frente e todo valor
# passando por Outsider::Erp::Sql. As colunas são conferidas no information_schema (Outsider::Erp::Schema). A resposta
# fica 5 minutos no Redis (a gravação limpa).
class Outsider::Erp::Followups # rubocop:disable Metrics/ClassLength
  S = Outsider::Erp::Sql
  TABLE = 'followup'.freeze
  COLUMNS = {
    sequencia: %w[Sequencia], origem: %w[Origem], codigo_origem: %w[CodigoOrigem], serie: %w[SerieFatura],
    cliente_codigo: %w[CodigoCliente], vendedor_codigo: %w[CodVendedor], inclusao: %w[DataAtual], retorno: %w[DataRetorno],
    concluido: %w[DataConcluido], status: %w[Status], observacao: %w[Observacao], meio: %w[meiocontato MeioContato]
  }.freeze
  REQUIRED = %i[sequencia origem codigo_origem status retorno].freeze
  OPEN = 'ABERTO'.freeze
  DONE = %w[CONCLUÍDO CONCLUIDO].freeze
  CANCELED = 'CANCELADO'.freeze
  # Origem do ERP => lista da seção ERP que abre o documento (as outras origens, como PAGAMENTOS e VALE, não abrem painel)
  KINDS = {
    'ORÇAMENTO' => 'quotes', 'ORCAMENTO' => 'quotes', 'OS' => 'orders', 'ORDEM DE SERVIÇO' => 'orders', 'ORDEM DE SERVICO' => 'orders',
    'PEDIDO DE VENDA' => 'sales', 'PEDIDO' => 'sales', 'CONTRATO' => 'contracts', 'FATURA DE CONTRATOS' => 'rental_invoices',
    'FATURA DE CONTRATO' => 'rental_invoices'
  }.freeze
  ORIGINS = KINDS.group_by(&:last).transform_values { |pairs| pairs.map(&:first) }.freeze
  VIEWS = %w[overdue today week open done all].freeze
  LIMIT = 400
  DONE_DAYS = 30
  TTL = 5.minutes
  READ_TIMEOUT = 20

  def self.kind_of(origem) = KINDS[origem.to_s.strip.upcase]

  def initialize(account, client: nil)
    @account = account
    @settings = Outsider::Erp::Settings.new(account)
    @client = client || Outsider::Erp::Client.new(@settings)
    @schema = Outsider::Erp::Schema.new(account, client: @client)
  end

  # filtros: view (VIEWS), sellers ([códigos do vendedor no ERP] ou nil = todos), clients ([[empresa, código]]),
  # docs ([[empresa, kind, número]]), company (só uma unidade), limit
  def list(filters)
    sql = list_sql(filters)
    return [] unless sql

    rows = cached(sql) { run(sql) }.map { |row| item(row) }
    enrich(rows)
  end

  # quantos abertos em cada visão (atrasados, hoje, próximos 7 dias, todos os abertos), com os mesmos filtros
  def counts(filters)
    union = union(filters[:company])
    return { 'overdue' => 0, 'today' => 0, 'week' => 0, 'open' => 0 } unless union

    sql = "SELECT SUM(#{view_sql('overdue')}) AS overdue, SUM(#{view_sql('today')}) AS today, SUM(#{view_sql('week')}) AS week, " \
          "SUM(#{view_sql('open')}) AS open FROM (#{union}) X WHERE #{scope_sql(filters)}"
    row = cached(sql) { run(sql) }.first.to_h
    %w[overdue today week open].index_with { |key| row[key].to_i }
  end

  # limpa a cópia de 5 minutos (depois de gravar um follow-up)
  def self.expire(account)
    Redis::Alfred.incr(version_key(account.id))
  end

  def self.version_key(account_id) = "outsider_erp:#{account_id}:followups:version"

  private

  def list_sql(filters)
    union = union(filters[:company])
    return unless union

    view = VIEWS.include?(filters[:view].to_s) ? filters[:view].to_s : 'open'
    limit = filters[:limit].to_i.between?(1, LIMIT) ? filters[:limit].to_i : LIMIT
    "SELECT X.* FROM (#{union}) X WHERE #{scope_sql(filters)} AND #{view_sql(view)} ORDER BY #{order(view)} LIMIT #{limit}"
  end

  def order(view)
    return 'COALESCE(X.concluido, X.inclusao) DESC, X.sequencia DESC' if view == 'done'
    return 'X.retorno DESC, X.sequencia DESC' if view == 'all'

    'X.retorno ASC, X.banco, X.sequencia'
  end

  def companies(only)
    list = @settings.companies
    only.present? ? list & [only.to_s] : list
  end

  def union(only)
    selects = companies(only).filter_map { |company| bank_select(company) }
    selects.empty? ? nil : selects.join(' UNION ALL ')
  end

  def bank_select(company)
    picked = COLUMNS.transform_values { |candidates| @schema.pick(company, TABLE, candidates) }
    return if REQUIRED.any? { |key| picked[key].nil? }

    bank = S.ident(company)
    fields = COLUMNS.keys.map { |key| picked[key] ? "F.#{S.column(picked[key])} AS #{key}" : "NULL AS #{key}" }
    "SELECT #{S.str(company)} AS banco, #{fields.join(', ')}, #{client_fields(company)}, #{seller_field(company)} " \
      "FROM #{bank}.#{TABLE} F#{client_join(company, picked)}#{seller_join(company, picked)}"
  end

  def client_code(company) = @schema.pick(company, 'clientes', %w[CodigoCliente Codigo])

  def client_fields(company)
    { cliente: %w[Nome RazaoSocial], fantasia: %w[Apelido Fantasia NomeFantasia] }.map do |key, candidates|
      column = client_code(company) && @schema.pick(company, 'clientes', candidates)
      column ? "C.#{S.column(column)} AS #{key}" : "NULL AS #{key}"
    end.join(', ')
  end

  def client_join(company, picked)
    code = client_code(company)
    return '' unless code && picked[:cliente_codigo]

    " LEFT JOIN #{S.ident(company)}.clientes C ON C.#{S.column(code)} = F.#{S.column(picked[:cliente_codigo])}"
  end

  def person_code(company) = @schema.pick(company, 'funcionarios', Outsider::Erp::SellerName::CODE)

  def seller_field(company)
    name = person_code(company) && @schema.pick(company, 'funcionarios', Outsider::Erp::SellerName::NAME)
    name ? "P.#{S.column(name)} AS vendedor" : 'NULL AS vendedor'
  end

  def seller_join(company, picked)
    code = person_code(company)
    return '' unless code && picked[:vendedor_codigo]

    " LEFT JOIN #{S.ident(company)}.funcionarios P ON P.#{S.column(code)} = F.#{S.column(picked[:vendedor_codigo])}"
  end

  def status_expr = 'UPPER(TRIM(X.status))'

  def view_sql(view)
    open = "#{status_expr} = #{S.str(OPEN)}"
    case view
    when 'overdue' then "(#{open} AND X.retorno < CURDATE())"
    when 'today' then "(#{open} AND X.retorno >= CURDATE() AND X.retorno < DATE_ADD(CURDATE(), INTERVAL 1 DAY))"
    when 'week' then "(#{open} AND X.retorno >= CURDATE() AND X.retorno < DATE_ADD(CURDATE(), INTERVAL 8 DAY))"
    when 'open' then "(#{open})"
    when 'done'
      "(#{status_expr} IN (#{(DONE + [CANCELED]).map { |item| S.str(item) }.join(', ')}) AND " \
      "COALESCE(X.concluido, X.inclusao) >= DATE_SUB(CURDATE(), INTERVAL #{DONE_DAYS} DAY))"
    else '1 = 1'
    end
  end

  # vendedores, clientes e documentos (cada um só quando veio)
  def scope_sql(filters)
    parts = [sellers_sql(filters[:sellers]), clients_sql(filters[:clients]), docs_sql(filters[:docs])]
    parts.compact.presence&.join(' AND ') || '1 = 1'
  end

  def sellers_sql(codes)
    return if codes.nil?

    codes = Array(codes).map(&:to_i).select(&:positive?)
    codes.empty? ? '1 = 0' : "X.vendedor_codigo IN (#{codes.map { |code| S.int(code) }.join(', ')})"
  end

  def clients_sql(list) # rubocop:disable Metrics/CyclomaticComplexity
    return if list.nil?

    pairs = Array(list).select { |company, code| @settings.companies.include?(company.to_s) && code.to_i.positive? }
    return '1 = 0' if pairs.empty?

    parts = pairs.group_by(&:first).map do |company, rows|
      "(X.banco = #{S.str(company)} AND X.cliente_codigo IN (#{rows.map { |row| S.int(row.last) }.join(', ')}))"
    end
    "(#{parts.join(' OR ')})"
  end

  def docs_sql(list) # rubocop:disable Metrics/CyclomaticComplexity
    return if list.nil?

    parts = Array(list).filter_map do |company, kind, number|
      origins = ORIGINS[kind.to_s]
      next unless origins && @settings.companies.include?(company.to_s) && number.to_i.positive?

      "(X.banco = #{S.str(company)} AND UPPER(TRIM(X.origem)) IN (#{origins.map { |item| S.str(item) }.join(', ')}) " \
        "AND X.codigo_origem = #{S.int(number)})"
    end
    parts.empty? ? '1 = 0' : "(#{parts.join(' OR ')})"
  end

  def run(sql)
    @client.query_execute(sql, read_timeout: READ_TIMEOUT).grep(Hash)
  end

  def cached(sql)
    key = "outsider_erp:#{@account.id}:followups:#{Redis::Alfred.get(self.class.version_key(@account.id)).to_i}:" \
          "#{Digest::SHA256.hexdigest(sql)}"
    raw = Redis::Alfred.get(key)
    return JSON.parse(raw) if raw

    rows = yield
    Redis::Alfred.set(key, rows.to_json, ex: TTL.to_i)
    rows
  end

  def item(row) # rubocop:disable Metrics/AbcSize
    row = row.transform_values { |value| value.is_a?(String) ? value.squish : value }
    origem = row['origem'].to_s.upcase
    {
      'key' => [row['banco'], origem, row['codigo_origem'].to_i, row['sequencia'].to_i, row['serie']].join(':'),
      'empresa' => row['banco'], 'sequencia' => row['sequencia'].to_i, 'serie' => row['serie'].presence,
      'origem' => origem, 'codigo_origem' => row['codigo_origem'].to_i, 'kind' => self.class.kind_of(origem),
      'cliente_codigo' => row['cliente_codigo'].to_i, 'cliente' => row['cliente'].presence || row['fantasia'].presence,
      'vendedor_codigo' => row['vendedor_codigo'].to_i, 'vendedor' => row['vendedor'].presence,
      'inclusao' => local_time(row['inclusao']), 'retorno' => local_time(row['retorno']), 'concluido' => local_time(row['concluido']),
      'status' => row['status'].to_s.upcase, 'observacao' => row['observacao'].presence, 'meio' => row['meio'].presence
    }
  end

  # o ERP grava a hora local sem fuso: a tela recebe "AAAA-MM-DDTHH:MM:SS" e mostra como está
  def local_time(value)
    text = value.to_s.strip
    return if text.empty? || text.start_with?('0000')

    text.first(19).tr(' ', 'T')
  end

  # o contato do chat ligado ao cliente (Outsider::Erp::ContactLink), para Ligar, WhatsApp e a página da pessoa
  def enrich(rows)
    pairs = rows.map { |row| [row['empresa'], row['cliente_codigo']] }
    links = Outsider::Erp::Records::ContactFinder.new(@account).for_clients(pairs)
    contacts = @account.contacts.where(id: links.values.pluck('contact_id').uniq).index_by(&:id)
    rows.map do |row|
      link = links[[row['empresa'], row['cliente_codigo']]]
      contact = link && contacts[link['contact_id']]
      row.merge('contact' => contact && { 'id' => contact.id, 'name' => contact.name, 'phone_number' => contact.phone_number,
                                          'thumbnail' => contact.avatar_url, 'conversation_id' => link['conversation_id'] })
    end
  end
end
