# OUTSIDER: "Cancelar orçamento" e "Marcar como perdido" pelo painel da seção ERP (as duas situações de encerramento do
# Mais Prático além de FECHADO, que a conversão em OS ou pedido põe) e, desde 2026-12, o FECHADO que o negócio do CRM
# ganho pede para confirmar (ErpDealCloseDialog). O Mais Prático não tem função nem rota para mudar a
# situação de um orçamento da Somos, então a gravação é a mesma que o desktop deixa na tabela (como a conversão em OS faz
# ao fechar): Status CANCELADO ou PERDIDO, o dia do status e o CodigoStatus que os orçamentos da unidade nessa situação usam. Só com a gravação de
# orçamentos ligada, com o orçamento em NEGOCIAÇÃO, sem OS nem pedido e sem ninguém com ele aberto no Mais Prático; o
# próprio UPDATE confere tudo de novo e a situação é lida de volta. Nada é apagado.
class Outsider::Erp::QuoteCanceller
  S = Outsider::Erp::Sql
  class Invalid < StandardError; end
  class Disabled < StandardError; end

  CANCELLED = 'CANCELADO'.freeze
  # FECHADO: o negócio do CRM ganho pede para confirmar o fechamento no ERP (o orçamento não vai virar OS nem pedido)
  CLOSED = 'FECHADO'.freeze
  STATUSES = [CANCELLED, 'PERDIDO', CLOSED].freeze
  NEGOTIATION = Outsider::Erp::Orders::Sql::NEGOTIATION
  IN_USE_HOURS = Outsider::Erp::Orders::Sql::IN_USE_HOURS

  def initialize(account, user:)
    @account = account
    @user = user
    @settings = Outsider::Erp::Settings.new(account)
    @client = Outsider::Erp::Client.new(@settings)
  end

  def call(company, number, status = CANCELLED)
    @company = company.to_s
    @number = number.to_i
    @status = status.to_s.strip.upcase
    raise Disabled unless @settings.quote_write_enabled?
    raise ArgumentError, 'empresa' unless @settings.companies.include?(@company)
    raise ArgumentError, 'status' unless STATUSES.include?(@status)

    check!(current)
    @client.query_execute(update_sql)
    raise Invalid, 'not_saved' unless current&.dig('status').to_s.strip.upcase == @status

    record
  end

  private

  def check!(quote)
    raise Invalid, 'not_found' unless quote
    raise Invalid, 'status' unless quote['status'].to_s.strip.upcase == NEGOTIATION
    raise Invalid, 'linked' if quote['os'].to_i.positive? || quote['pedido'].to_i.positive?
    raise Invalid, 'in_use' if quote['em_uso'].to_i == 1
  end

  def current
    run("SELECT Q.`Status` AS status, Q.`OrdemServico` AS os, Q.`Pedido` AS pedido, #{in_use_sql} AS em_uso " \
        "FROM #{table} Q WHERE Q.`codigoorcamento` = #{S.int(@number)}").first
  end

  def in_use_sql
    "CASE WHEN IFNULL(Q.`OrcamentoEmUtilizacao`, 0) = 1 AND IFNULL(Q.`DataEmUtilizacao` > NOW() - INTERVAL #{IN_USE_HOURS} HOUR, 0) = 1 " \
      'THEN 1 ELSE 0 END'
  end

  def update_sql
    sets = ["Q.`Status` = #{S.str(@status)}", 'Q.`DataStatus` = CURDATE()']
    sets << "Q.`CodigoStatus` = #{S.int(status_code)}" if status_code
    "UPDATE #{table} Q SET #{sets.join(', ')} WHERE Q.`codigoorcamento` = #{S.int(@number)} AND Q.`Status` = #{S.str(NEGOTIATION)} " \
      "AND IFNULL(Q.`OrdemServico`, 0) = 0 AND IFNULL(Q.`Pedido`, 0) = 0 AND #{in_use_sql} = 0"
  end

  # o código que o próprio Mais Prático põe nessa situação nesta unidade (o mais usado); sem nenhum, a coluna fica como está
  def status_code
    return @status_code if defined?(@status_code)

    row = run("SELECT Q.`CodigoStatus` AS codigo FROM #{table} Q WHERE Q.`Status` = #{S.str(@status)} AND Q.`CodigoStatus` IS NOT NULL " \
              'GROUP BY Q.`CodigoStatus` ORDER BY COUNT(*) DESC LIMIT 1').first
    @status_code = row && row['codigo'].to_i
  end

  # o rascunho do chat desse orçamento (se houver) guarda quem encerrou, como e quando
  def record
    budget = Outsider::Erp::Budget.where(account_id: @account.id, company: @company, erp_number: @number).order(:id).last
    closed = { 'cancelled_at' => Time.current.iso8601, 'cancelled_by' => @user&.id, 'cancelled_status' => @status }
    budget&.update_columns(erp_result: budget.erp_result.to_h.merge(closed), updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    Rails.logger.info("[Outsider::Erp] conta #{@account.id} usuário #{@user&.id} orçamento #{@company}/#{@number} #{@status}")
    true
  end

  def table = "#{S.ident(@company)}.orcamento"
  def run(sql) = Array.wrap(@client.query_execute(sql)).grep(Hash)
end
