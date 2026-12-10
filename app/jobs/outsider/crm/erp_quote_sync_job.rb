# OUTSIDER (consultores): o negócio do CRM acompanha o orçamento do ERP ligado a ele (Outsider::Crm::ErpQuoteSync), a cada
# 5 minutos. Agendado no config/initializers/outsider_crm.rb.
class Outsider::Crm::ErpQuoteSyncJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Outsider::Crm::ErpQuoteSync.perform_all
  end
end
