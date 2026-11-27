# OUTSIDER: os itens de uma OS já gravada no ERP, editados pelo painel (aba Itens > Editar itens). Recebe a lista inteira
# como ficou na tela e grava só a diferença: linha nova entra como o app do técnico faz (IncluidoMobile, sem imposto),
# quantidade e valor mudam na própria linha (o desconto % que ela já tinha continua) e linha tirada da lista sai. Os
# impostos e o total da OS o escritório recalcula ao abrir no Mais Prático. Só com "Nova OS pelo chat" ligada na unidade,
# com a OS em NEGOCIAÇÃO, ainda não liberada para a separação do estoque e sem ninguém com ela aberta no Mais Prático
# (EmUtilizacao recente); cada gravação confere isso de novo no próprio WHERE.
class Outsider::Erp::Orders::ItemsEditor
  S = Outsider::Erp::Sql
  class Invalid < StandardError; end
  class Disabled < StandardError; end

  IN_USE_HOURS = Outsider::Erp::Orders::Sql::IN_USE_HOURS
  MAX_ITEMS = 200

  def initialize(account, user:)
    @account = account
    @user = user
    @settings = Outsider::Erp::Settings.new(account)
    @client = Outsider::Erp::Client.new(@settings)
    @schema = Outsider::Erp::Schema.new(account, client: @client)
  end

  def call(company, number, items)
    @company = company.to_s
    @number = number.to_i
    raise Disabled unless @settings.order_create_enabled? && @settings.order_company?(@company)

    wanted = clean(items)
    check!(order_row)
    changes = plan(lines, wanted)
    apply(changes)
    log(changes)
    changes.transform_values(&:size)
  end

  # o motivo para a OS não deixar editar os itens agora ('' quando deixa), para o painel
  def self.blocked_reason(header, conference)
    return 'status' unless header['status'].to_s.strip.upcase == Outsider::Erp::Orders::Sql::NEGOTIATION
    return 'released' if conference && conference['state'] != 'none'
    return 'in_use' if Outsider::Erp::Records::Detail.in_use?(header)

    ''
  end

  private

  def clean(items)
    list = Array(items).map { |item| item.to_h.stringify_keys }
    raise Invalid, 'too_many' if list.size > MAX_ITEMS

    list.map { |item| clean_item(item) }
  end

  def clean_item(item)
    quantity = item['quantidade'].to_d
    price = item['preco'].to_d
    raise Invalid, 'quantity' unless quantity.positive?
    raise Invalid, 'price' if price.negative?

    { 'item' => item['item'].to_i, 'codigo' => item['codigo'].to_i, 'quantidade' => quantity, 'preco' => price }
  end

  def check!(order)
    raise Invalid, 'not_found' unless order
    raise Invalid, 'os_status' unless order['situacao'].to_s.strip.upcase == Outsider::Erp::Orders::Sql::NEGOTIATION
    raise Invalid, 'already_released' unless order['separacao'].to_i.zero?
    raise Invalid, 'in_use' if order['em_uso'].to_i == 1
  end

  # linha com número que existe: muda se a quantidade ou o valor mudaram; sem número: nova; a que sumiu: sai
  def plan(current, wanted)
    by_item = current.index_by { |row| row['item'].to_i }
    kept, added = wanted.partition { |item| item['item'].positive? }
    raise Invalid, 'unknown_item' unless kept.all? { |item| by_item.key?(item['item']) }
    raise Invalid, 'product' unless added.all? { |item| item['codigo'].positive? }

    { 'added' => added, 'changed' => kept.select { |item| changed?(by_item[item['item']], item) },
      'removed' => by_item.keys - kept.pluck('item') }
  end

  def changed?(row, item) = row['quantidade'].to_d != item['quantidade'] || row['preco'].to_d.round(4) != item['preco'].round(4)

  def apply(changes)
    changes['removed'].each { |item| @client.query_execute(remove_sql(item)) }
    changes['changed'].each { |item| @client.query_execute(update_sql(item)) }
    # número de linha nunca reaproveitado (nem o de uma que acabou de sair)
    position = @last_item
    changes['added'].each do |item|
      position += 1
      @client.query_execute(insert_sql(position, item))
    end
    verify!(changes)
  end

  # lê de volta: tudo o que era para sair saiu e cada linha nova entrou
  def verify!(changes)
    after = lines
    items = after.map { |row| row['item'].to_i }
    raise Invalid, 'not_saved' if changes['removed'].intersect?(items)
    raise Invalid, 'not_saved' if after.size != lines_expected(changes)
  end

  def lines_expected(changes) = @before_count - changes['removed'].size + changes['added'].size

  def lines
    rows = run('SELECT D.`CodigoItem` AS item, D.`CodigoProduto` AS produto, D.`Quantidade` AS quantidade, D.`precounitario` AS preco ' \
               "FROM #{table('detalheos')} D WHERE D.`CodigoOS` = #{S.int(@number)} ORDER BY D.`CodigoItem`")
    @before_count ||= rows.size
    @last_item ||= rows.map { |row| row['item'].to_i }.max.to_i
    rows
  end

  def order_row
    separation = os_column?('statusseparacao') ? 'IFNULL(O.`StatusSeparacao`, 0)' : '0'
    run("SELECT O.`Situacao` AS situacao, #{separation} AS separacao, #{in_use_sql} AS em_uso " \
        "FROM #{table('os')} O WHERE O.`CodigoOS` = #{S.int(@number)}").first
  end

  def in_use_sql
    return '0' unless os_column?('emutilizacao')

    recent = os_column?('dataemutilizacao') ? " AND IFNULL(O.`DataEmUtilizacao` > NOW() - INTERVAL #{IN_USE_HOURS} HOUR, 0) = 1" : ''
    "CASE WHEN IFNULL(O.`EmUtilizacao`, 0) = 1#{recent} THEN 1 ELSE 0 END"
  end

  # a OS ainda pode mudar (repetido em cada gravação: o escritório pode ter mexido entre a leitura e a escrita)
  def guard
    parts = ["O.`CodigoOS` = #{S.int(@number)}", "O.`Situacao` = #{S.str(Outsider::Erp::Orders::Sql::NEGOTIATION)}"]
    parts << 'IFNULL(O.`StatusSeparacao`, 0) = 0' if os_column?('statusseparacao')
    parts << "#{in_use_sql} = 0"
    parts.join(' AND ')
  end

  # DELETE e UPDATE de uma tabela só, com a OS conferida num EXISTS (DELETE com JOIN e apelido falha sem banco padrão)
  def remove_sql(item)
    "DELETE FROM #{table('detalheos')} WHERE `CodigoOS` = #{S.int(@number)} AND `CodigoItem` = #{S.int(item)} AND #{order_open}"
  end

  def update_sql(item)
    "UPDATE #{table('detalheos')} D SET D.`Quantidade` = #{S.dec(item['quantidade'])}, D.`precounitario` = #{S.dec(item['preco'])}, " \
      "D.`TotalLinha` = #{line_total(item, 'D')} WHERE D.`CodigoOS` = #{S.int(@number)} AND D.`CodigoItem` = #{S.int(item['item'])} " \
      "AND #{order_open}"
  end

  def order_open = "EXISTS (SELECT 1 FROM #{table('os')} O WHERE #{guard})"

  # linha nova como o app sincroniza: produto conferido no cadastro, sem imposto, marcada como incluída pelo mobile
  def insert_sql(position, item)
    values = insert_values(position, item)
    "INSERT INTO #{table('detalheos')} (#{values.keys.map { |column| S.column(column) }.join(', ')}) SELECT #{values.values.join(', ')} " \
      "FROM #{table('os')} O JOIN #{table('produtos')} P ON P.`CodigoProduto` = #{S.int(item['codigo'])} WHERE #{guard} " \
      "AND NOT EXISTS (SELECT 1 FROM #{table('detalheos')} X WHERE X.`CodigoOS` = #{S.int(@number)} AND X.`CodigoItem` = #{S.int(position)})"
  end

  def insert_values(position, item)
    values = { 'CodigoOS' => 'O.`CodigoOS`', 'CodigoItem' => S.int(position), 'Ordem' => S.int(position),
               'CodigoProduto' => 'P.`CodigoProduto`', 'Quantidade' => S.dec(item['quantidade']), 'precounitario' => S.dec(item['preco']),
               'TotalLinha' => S.dec((item['quantidade'] * item['preco']).round(2)) }
    values['IncluidoMobile'] = '1' if item_column?('incluidomobile')
    values
  end

  # o desconto % que a linha já tinha continua valendo
  def line_total(item, alias_name)
    gross = "#{S.dec(item['quantidade'])} * #{S.dec(item['preco'])}"
    percent = @schema.pick(@company, 'detalheos', %w[PercDesconto descperc])
    return "ROUND(#{gross}, 2)" unless percent

    "ROUND(#{gross} * (1 - IFNULL(#{alias_name}.#{S.column(percent)}, 0) / 100), 2)"
  end

  def log(changes)
    Rails.logger.info("[Outsider::Erp] conta #{@account.id} usuário #{@user&.id} OS #{@company}/#{@number} itens: " \
                      "#{changes['added'].size} novos, #{changes['changed'].size} alterados, #{changes['removed'].size} removidos")
  end

  def os_column?(name) = os_columns.include?(name)
  def item_column?(name) = item_columns.include?(name)
  def os_columns = @os_columns ||= @schema.columns(@company, 'os').to_set(&:downcase)
  def item_columns = @item_columns ||= @schema.columns(@company, 'detalheos').to_set(&:downcase)
  def table(name) = "#{S.ident(@company)}.#{S.ident(name)}"
  def run(sql) = Array.wrap(@client.query_execute(sql)).grep(Hash)
end
