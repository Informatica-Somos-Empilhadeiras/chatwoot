# OUTSIDER (Agenda): os follow-ups do ERP (tabela followup, a "Agenda de Ligações / Relação de Follow-Up" do Mais Prático).
# Ler é sempre permitido com a integração ligada. Gravar ("Gravar follow-ups no ERP": concluir o follow-up e criar o
# próximo, do mesmo jeito que o app Mais Prático faz) começa desligado e só vale nas unidades marcadas em
# followup_companies (piloto: comece pela Matriz). Nada é apagado no ERP. reactivate_days: quantos dias sem comprar
# põem o cliente na aba Reativar da Agenda. Parte do Outsider::Erp::Settings.
module Outsider::Erp::Settings::Followups
  FOLLOWUPS_DEFAULTS = { 'followup_write_enabled' => false, 'followup_companies' => [], 'reactivate_days' => 90 }.freeze

  def followup_write_enabled? = enabled? && data['followup_write_enabled'] == true
  def followup_companies = Array(data['followup_companies']).map(&:to_s) & companies
  def followup_company?(company) = followup_write_enabled? && followup_companies.include?(company.to_s)
  def reactivate_days = data['reactivate_days'].to_i.clamp(30, 730)

  private

  # unidade que saiu da lista de unidades sai daqui também (vale a lista que está sendo salva agora)
  def clean_followups(params)
    units = Array(params.fetch('companies', companies)).map { |item| item.to_s.strip.downcase }
    list = Array(params.fetch('followup_companies', data['followup_companies'])).map { |item| item.to_s.strip.downcase }
    {
      'followup_write_enabled' => flag(params, 'followup_write_enabled'), 'followup_companies' => (list & units).uniq,
      'reactivate_days' => clamp(params, 'reactivate_days', 30, 730)
    }
  end
end
