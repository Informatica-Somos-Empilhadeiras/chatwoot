# OUTSIDER (consultores): orçamento aberto pelo "Orçamento no ERP" do Novo negócio do CRM e a OS da conversão dele. A OS
# ganha o negócio (o orçamento já tinha a coluna) e os dois ganham crm_value: só o documento marcado dá o valor ao
# negócio (Outsider::Crm::ErpValue); orçamento feito antes pela aba CRM da conversa continua sem mexer no valor.
# Só adiciona colunas e índices (rollback remove).
class AddOpportunityToOutsiderErpOrderDrafts < ActiveRecord::Migration[7.1]
  def change
    add_column :outsider_erp_order_drafts, :opportunity_id, :bigint
    add_column :outsider_erp_order_drafts, :crm_value, :boolean, null: false, default: false
    add_column :outsider_erp_budgets, :crm_value, :boolean, null: false, default: false
    add_index :outsider_erp_order_drafts, [:account_id, :opportunity_id], name: 'index_outsider_erp_order_drafts_on_opportunity'
    add_index :outsider_erp_budgets, [:account_id, :opportunity_id], name: 'index_outsider_erp_budgets_on_opportunity'
  end
end
