# OUTSIDER (Agenda): "Gravar follow-ups no ERP". Conclui um follow-up aberto e cria o próximo, do mesmo jeito que o app
# Mais Prático grava (o ERP não tem função para isso; o app manda o mesmo UPDATE/INSERT): o próximo número de sequência
# do documento, o vendedor, OrigemCRMMobile = 1 e a hora da alteração. Regras:
# - só com a chave ligada e só nas unidades marcadas (Outsider::Erp::Settings::Followups);
# - concluir só muda um follow-up que ainda está ABERTO (o próprio UPDATE confere) e lê a situação de volta;
# - a observação do concluído ganha o resultado no fim, só se couber na coluna (nunca corta o que já estava);
# - nada é apagado. Todo valor passa por Outsider::Erp::Sql e a tabela vai sempre com o banco da unidade na frente.
class Outsider::Erp::FollowupWriter
  S = Outsider::Erp::Sql
  TABLE = 'followup'.freeze
  OPEN = Outsider::Erp::Followups::OPEN
  DONE = 'CONCLUÍDO'.freeze
  NOTE_MAX = 1000

  class Blocked < StandardError; end

  def initialize(account, user, client: nil)
    @account = account
    @user = user
    @settings = Outsider::Erp::Settings.new(account)
    @client = client || Outsider::Erp::Client.new(@settings)
    @schema = Outsider::Erp::Schema.new(account, client: @client)
  end

  def allowed?(company) = @settings.followup_company?(company)

  # ref: { 'empresa', 'origem', 'codigo_origem', 'sequencia', 'serie' }; note: o que foi feito (vai no fim da observação)
  def conclude(ref, note: nil)
    company = check(ref['empresa'])
    columns = columns(company)
    @client.query_execute("UPDATE #{table(company)} F SET #{conclude_sets(company, columns, note).join(', ')} " \
                          "WHERE #{row_where(columns, ref)} AND UPPER(TRIM(F.#{S.column(columns[:status])})) = #{S.str(OPEN)}")
    status = read_status(company, columns, ref)
    raise Blocked, 'not_concluded' unless Outsider::Erp::Followups::DONE.include?(status)

    Outsider::Erp::Followups.expire(@account)
    true
  end

  # o próximo follow-up do mesmo documento; doc: { 'empresa', 'origem', 'codigo_origem', 'serie', 'cliente', 'seller' }
  # (seller: vendedor do anterior, usado quando a pessoa não tem código do ERP). Devolve a sequência criada.
  def create(doc, retorno:, note:)
    doc = doc.to_h.stringify_keys
    company = check(doc['empresa'])
    columns = columns(company)
    raise Blocked, 'missing_columns' unless columns.values_at(:origem, :codigo_origem, :sequencia, :retorno).all?

    values = insert_values(company, columns, doc, retorno, note)
    names = [columns[:sequencia]] + values.keys
    @client.query_execute("INSERT INTO #{table(company)} (#{names.map { |name| S.column(name) }.join(', ')}) " \
                          "SELECT #{([next_sequence(company, columns, doc)] + values.values).join(', ')}")
    Outsider::Erp::Followups.expire(@account)
    latest_sequence(company, columns, doc['origem'], doc['codigo_origem'])
  end

  private

  def check(company)
    company = company.to_s
    raise Blocked, 'company' unless @settings.companies.include?(company)
    raise Blocked, 'disabled' unless allowed?(company)

    company
  end

  def table(company) = "#{S.ident(company)}.#{TABLE}"

  CANDIDATES = {
    sequencia: %w[Sequencia], origem: %w[Origem], codigo_origem: %w[CodigoOrigem], serie: %w[SerieFatura], status: %w[Status],
    cliente: %w[CodigoCliente], vendedor: %w[CodVendedor], inclusao: %w[DataAtual], retorno: %w[DataRetorno],
    concluido: %w[DataConcluido], observacao: %w[Observacao], mobile: %w[OrigemCRMMobile], alteracao: %w[DataAlteracaoCRMMobile]
  }.freeze

  def columns(company)
    @columns ||= {}
    @columns[company] ||= begin
      picked = CANDIDATES.transform_values { |names| @schema.pick(company, TABLE, names) }
      raise Blocked, 'missing_columns' unless picked.values_at(:sequencia, :origem, :codigo_origem, :status).all?

      picked
    end
  end

  def row_where(columns, ref)
    parts = ["F.#{S.column(columns[:sequencia])} = #{S.int(ref['sequencia'])}",
             "F.#{S.column(columns[:origem])} = #{S.str(ref['origem'])}",
             "F.#{S.column(columns[:codigo_origem])} = #{S.int(ref['codigo_origem'])}"]
    parts << "F.#{S.column(columns[:serie])} = #{S.str(ref['serie'])}" if columns[:serie] && ref['serie'].present?
    parts.join(' AND ')
  end

  # " | 14/12 Fabiana: <resultado>" no fim da observação, só se o total couber na coluna
  def append_note(company, columns, note)
    column = "F.#{S.column(columns[:observacao])}"
    suffix = " | #{Time.current.in_time_zone(ZONE).strftime('%d/%m')} #{@user&.name.to_s.split.first}: #{note.to_s.squish}".first(400)
    joined = "CONCAT(IFNULL(#{column}, ''), #{S.str(suffix)})"
    max = note_max(company, columns)
    "#{column} = IF(CHAR_LENGTH(#{joined}) <= #{max}, #{joined}, #{column})"
  end

  # tamanho da coluna Observacao (texto sem limite conhecido: NOTE_MAX)
  def note_max(company, columns)
    sql = "SELECT CHARACTER_MAXIMUM_LENGTH AS tamanho FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = #{S.str(company)} " \
          "AND LOWER(TABLE_NAME) = #{S.str(TABLE)} AND COLUMN_NAME = #{S.str(columns[:observacao])}"
    size = @client.query_execute(sql).grep(Hash).first.to_h['tamanho'].to_i
    size.positive? ? [size, 60_000].min : NOTE_MAX
  rescue Outsider::Erp::Client::Error
    255
  end

  def conclude_sets(company, columns, note)
    sets = ["F.#{S.column(columns[:status])} = #{S.str(DONE)}"]
    sets << "F.#{S.column(columns[:concluido])} = NOW()" if columns[:concluido]
    sets << "F.#{S.column(columns[:alteracao])} = NOW()" if columns[:alteracao]
    sets << append_note(company, columns, note) if note.present? && columns[:observacao]
    sets
  end

  def next_sequence(company, columns, doc)
    "(SELECT IFNULL(MAX(N.#{S.column(columns[:sequencia])}), 0) + 1 FROM #{table(company)} N " \
      "WHERE N.#{S.column(columns[:origem])} = #{S.str(doc['origem'])} AND N.#{S.column(columns[:codigo_origem])} = #{S.int(doc['codigo_origem'])})"
  end

  def insert_values(company, columns, doc, retorno, note) # rubocop:disable Metrics/AbcSize
    values = { columns[:origem] => S.str(doc['origem']), columns[:codigo_origem] => S.int(doc['codigo_origem']),
               columns[:status] => S.str(OPEN), columns[:retorno] => datetime(retorno) }
    optional = { serie: S.str(doc['serie'].presence || 'A'), cliente: S.int(doc['cliente']), vendedor: S.int(seller_code(doc['seller'])),
                 inclusao: 'NOW()', mobile: '1', alteracao: 'NOW()',
                 observacao: columns[:observacao] && "LEFT(#{S.str(note.to_s.squish)}, #{note_max(company, columns)})" }
    optional.each { |key, sql| values[columns[key]] = sql if columns[key] }
    values
  end

  # o código do ERP de quem registrou (Configurações > pessoas do chat x código do ERP); sem ele, o vendedor do anterior
  def seller_code(fallback)
    Integer(@settings.data['user_erp_ids'].to_h[@user&.id.to_s].to_s, exception: false) || fallback.to_i
  end

  # 'AAAA-MM-DD HH:MM:SS' na hora de Brasília (o ERP grava a hora local, sem fuso)
  ZONE = 'America/Sao_Paulo'.freeze

  def datetime(value)
    time = value.is_a?(String) ? Time.zone.parse(value) : value
    raise Blocked, 'retorno' unless time

    S.str(time.in_time_zone(ZONE).strftime('%Y-%m-%d %H:%M:%S'))
  rescue ArgumentError
    raise Blocked, 'retorno'
  end

  def read_status(company, columns, ref)
    sql = "SELECT F.#{S.column(columns[:status])} AS status FROM #{table(company)} F WHERE #{row_where(columns, ref)} LIMIT 1"
    @client.query_execute(sql).grep(Hash).first.to_h['status'].to_s.strip.upcase
  end

  def latest_sequence(company, columns, origem, codigo_origem)
    sql = "SELECT MAX(F.#{S.column(columns[:sequencia])}) AS seq FROM #{table(company)} F " \
          "WHERE F.#{S.column(columns[:origem])} = #{S.str(origem)} AND F.#{S.column(columns[:codigo_origem])} = #{S.int(codigo_origem)}"
    @client.query_execute(sql).grep(Hash).first.to_h['seq'].to_i
  end
end
