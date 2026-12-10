# OUTSIDER (consultores): negócio aberto com "Orçamento no ERP" (Novo negócio) fica ligado ao orçamento e à OS que vier da
# conversão dele pelo opportunity_id do rascunho (Outsider::Erp::Budget, Outsider::Erp::OrderDraft) com crm_value ligado, e o
# valor do negócio segue o total dele: muda sozinho quando o orçamento ou a OS muda. Orçamento só ligado ao negócio
# (feito pela aba CRM da conversa, sem crm_value) não mexe no valor. Vale a OS mais recente (é o que está sendo feito), senão o
# orçamento mais recente; o gravado no ERP vale antes do rascunho. OS de conversão (sem itens próprios) usa o total do
# orçamento convertido. Negócio ganho, perdido ou encaminhado não muda mais. Totais sem impostos (o ERP soma ao gravar).
class Outsider::Crm::ErpValue
  Source = Struct.new(:kind, :record, :total, keyword_init: true) do
    def as_json(*)
      { kind: kind, number: record.erp_number, company: record.company, draft: record.erp_number.nil? }
    end
  end

  def self.sync(account_id, opportunity_id) = new(account_id).sync(opportunity_id)

  # o selo da lista e do card: { opportunity_id => { kind, number, company, draft } }
  def self.json_for(list)
    list = Array(list)
    return {} if list.empty?

    new(list.first.account_id).sources(list.map(&:id)).transform_values(&:as_json)
  end

  def initialize(account_id)
    @account_id = account_id
  end

  def sync(opportunity_id)
    opportunity = Outsider::Crm::Opportunity.find_by(account_id: @account_id, id: opportunity_id)
    return unless opportunity&.open?

    cents = cents_for(opportunity_id)
    opportunity.update(value_cents: cents) if cents && opportunity.value_cents != cents
  rescue StandardError => e
    Rails.logger.warn("[outsider-crm] valor do negócio #{opportunity_id} pelo ERP: #{e.class} #{e.message}")
  end

  # { opportunity_id => Source } dos negócios que têm orçamento ou OS do ERP ligados
  def sources(ids)
    ids = Array(ids).compact.uniq
    return {} if ids.empty?

    orders = Outsider::Erp::OrderDraft.where(account_id: @account_id, opportunity_id: ids, crm_value: true).to_a.reject(&:cancelled?)
    budgets = Outsider::Erp::Budget.where(account_id: @account_id, opportunity_id: ids, crm_value: true).to_a
    ids.index_with { |id| pick(orders.select { |row| row.opportunity_id == id }, budgets.select { |row| row.opportunity_id == id }, budgets) }
       .compact
  end

  private

  def cents_for(opportunity_id)
    total = sources([opportunity_id])[opportunity_id]&.total
    (total * 100).round if total&.positive?
  end

  def pick(orders, budgets, all_budgets)
    order = latest(orders)
    return Source.new(kind: 'order', record: order, total: order_total(order, all_budgets)) if order

    budget = latest(budgets.select { |row| row.items.present? })
    budget && Source.new(kind: 'quote', record: budget, total: budget.total)
  end

  # gravado no ERP antes de rascunho; depois o mexido por último
  def latest(rows) = rows.max_by { |row| [row.in_erp? ? 1 : 0, row.updated_at] }

  def order_total(order, budgets)
    return order.total if order.items.present?

    quote = budgets.find { |row| row.company == order.company && row.erp_number.present? && row.erp_number == order.quote_number }
    quote&.total
  end
end
