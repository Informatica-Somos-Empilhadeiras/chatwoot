# OUTSIDER (consultores): o negócio do CRM acompanha a situação do orçamento do ERP que dá o valor a ele (crm_value,
# Outsider::Crm::ErpValue). Roda a cada 5 minutos no Sidekiq e é leve: só contas com o CRM e o ERP ligados, só negócios
# com orçamento já gravado no ERP e uma consulta por unidade do ERP (só a coluna Status, pela lista de números).
# - FECHADO (convertido em OS ou pedido, ou fechado pelo chat): o negócio aberto vira ganho;
# - PERDIDO ou CANCELADO: o negócio aberto vira perdido (motivo de nome parecido, senão o primeiro ativo);
# - de volta a NEGOCIAÇÃO (reaberto no Mais Prático): reabre só o negócio que esta rotina fechou (fechado à mão fica).
# Só age quando a situação no ERP MUDA (a última vista fica no rascunho): negócio reaberto à mão com o orçamento ainda
# FECHADO não é fechado de novo a cada 5 minutos.
# Cada mudança fica na linha do tempo do negócio como automação. Erro numa unidade não para as outras.
class Outsider::Crm::ErpQuoteSync
  S = Outsider::Erp::Sql
  WON = /FECHAD/i
  LOST = /PERDID|CANCEL/i
  OPEN = /NEGOC/i
  BATCH = 500

  def self.perform_all
    ids = Outsider::Erp::Budget.where(crm_value: true).where.not(erp_number: nil).where.not(opportunity_id: nil).distinct.pluck(:account_id)
    Account.where(id: ids).find_each do |account|
      new(account).perform
    rescue StandardError => e
      Rails.logger.warn("[outsider-crm] orçamentos do ERP da conta #{account.id}: #{e.class} #{e.message}")
    end
  end

  def initialize(account)
    @account = account
    @settings = Outsider::Erp::Settings.new(account)
  end

  def perform
    return unless @settings.enabled? && Outsider::Crm::Switch.new(@account).account_enabled?

    links = candidates
    return if links.empty?

    statuses = read_statuses(links.keys)
    links.each { |budget, opportunity| apply(budget, opportunity, statuses[[budget.company, budget.erp_number]]) }
  end

  private

  # { orçamento => negócio }: o orçamento gravado mais recente de cada negócio aberto, ou do negócio que esta rotina fechou
  def candidates
    budgets = Outsider::Erp::Budget.where(account_id: @account.id, crm_value: true).where.not(erp_number: nil).where.not(opportunity_id: nil)
                                   .order(updated_at: :desc).to_a.uniq(&:opportunity_id)
    deals = Outsider::Crm::Opportunity.where(account_id: @account.id, id: budgets.map(&:opportunity_id)).index_by(&:id)
    budgets.filter_map do |budget|
      deal = deals[budget.opportunity_id]
      [budget, deal] if deal && (deal.open? || closed_here?(budget, deal))
    end.to_h
  end

  def closed_here?(budget, deal) = budget.erp_result.to_h.dig('crm_sync', 'status') == deal.status

  def read_statuses(budgets)
    budgets.group_by(&:company).each_with_object({}) do |(company, rows), found|
      next unless @settings.companies.include?(company)

      rows.map(&:erp_number).each_slice(BATCH) { |numbers| found.merge!(statuses_in(company, numbers)) }
    rescue Outsider::Erp::Client::Error => e
      Rails.logger.warn("[outsider-crm] orçamentos do ERP #{company}: #{e.message}")
    end
  end

  def statuses_in(company, numbers)
    sql = "SELECT Q.`codigoorcamento` AS numero, Q.`Status` AS status FROM #{S.ident(company)}.orcamento Q " \
          "WHERE Q.`codigoorcamento` IN (#{numbers.map { |number| S.int(number) }.join(', ')})"
    client.query_execute(sql).grep(Hash).to_h { |row| [[company, row['numero'].to_i], row['status'].to_s.strip.upcase] }
  end

  def apply(budget, deal, status)
    return if status.blank? || budget.erp_result.to_h['crm_sync_seen'] == status

    target = target_for(deal, status)
    sync = budget.erp_result.to_h['crm_sync']
    sync = target == :open ? reopen(deal, budget, status) : close(deal, budget, target, status) if target
    budget.update_columns(erp_result: budget.erp_result.to_h.merge('crm_sync' => sync, 'crm_sync_seen' => status).compact) # rubocop:disable Rails/SkipsModelValidations
  end

  def target_for(deal, status)
    return (:open if status.match?(OPEN)) unless deal.open?
    return :won if status.match?(WON)

    :lost if status.match?(LOST)
  end

  # devolvem o que fica em crm_sync: quem fechou (esta rotina) e como; nil depois de reabrir
  def close(deal, budget, result, status)
    attributes = { status: result }
    attributes[:lost_reason_id] = lost_reason_id(status) if result == :lost
    return budget.erp_result.to_h['crm_sync'] unless system { deal.update(attributes) }

    log(deal, "erp_quote_#{result}", budget, status)
    { 'status' => result.to_s, 'at' => Time.current.iso8601 }
  end

  def reopen(deal, budget, status)
    return budget.erp_result.to_h['crm_sync'] unless system { deal.update(status: :open) }

    log(deal, 'erp_quote_reopened', budget, status)
    nil
  end

  def system(&)
    Outsider::Crm::Automations.as_system('erp_quote_sync', &)
  end

  def log(deal, rule, budget, status)
    Outsider::Crm::Automations.log(deal, rule, number: budget.erp_number, erp_status: status)
  end

  def lost_reason_id(status)
    reasons = Outsider::Crm::LostReason.active.where(account_id: @account.id, kind: [:lost, :both]).order(:position, :id)
    word = status.match?(/CANCEL/i) ? 'CANCEL' : 'PERD'
    reasons.find { |reason| Outsider::Erp::ServiceOrders.normalize(reason.name).include?(word) }&.id || reasons.first&.id
  end

  def client = @client ||= Outsider::Erp::Client.new(@settings)
end
