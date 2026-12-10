require 'rails_helper'

# OUTSIDER (consultores): o negócio aberto com "Orçamento no ERP" acompanha a situação do orçamento no Mais Prático
# (Outsider::Crm::ErpQuoteSync, a cada 5 minutos) e o valor dele segue o total do orçamento (Outsider::Crm::ErpValue).
RSpec.describe Outsider::Crm::ErpQuoteSync do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :agent) }
  let(:unit) { crm_unit(account) }
  let(:deal) { crm_opportunity(account, unit, owner: user) }
  let(:erp_status) { { 5001 => 'NEGOCIAÇÃO' } }
  let!(:budget) do
    Outsider::Erp::Budget.create!(account: account, user: user, contact: deal.contact, company: 'somosemp', status: :created,
                                  erp_number: 5001, opportunity_id: deal.id, crm_value: true,
                                  items: [{ 'codigo' => 1, 'quantidade' => 2, 'preco' => 150, 'desconto' => 0 }])
  end

  before do
    Outsider::Erp::Settings.new(account).update('enabled' => true, 'companies' => %w[somosemp], 'device_id' => 'abc')
    stub_request(:put, %r{/dashboard/api/query_execute}).to_return do |request|
      sql = JSON.parse(request.body)['SQL_Execute']
      rows = sql.include?('somosemp.orcamento') ? erp_status.map { |number, status| { 'numero' => number, 'status' => status } } : []
      { status: 200, body: rows.to_json }
    end
  end

  def sync
    described_class.perform_all
    deal.reload
  end

  def rules = deal.activities.automation.map { |activity| activity.metadata['rule'] }

  it 'gives the deal the quote total and keeps it in step while the deal is open' do
    expect(deal.reload.value_cents).to eq(30_000)

    budget.update!(items: [{ 'codigo' => 1, 'quantidade' => 1, 'preco' => 99.9, 'desconto' => 0 }])
    expect(deal.reload.value_cents).to eq(9990)
    expect(Outsider::Crm::Serializer.opportunity(deal)[:erp_source]).to include(kind: 'quote', number: 5001, company: 'somosemp')
  end

  it 'does not touch the value of a deal whose quote was not started from the deal' do
    deal.update!(value_cents: 12_345)
    Outsider::Erp::Budget.create!(account: account, user: user, contact: deal.contact, company: 'somosemp', status: :draft,
                                  opportunity_id: deal.id, items: [{ 'codigo' => 1, 'quantidade' => 9, 'preco' => 900 }])
    expect(deal.reload.value_cents).to eq(12_345)
  end

  it 'leaves the deal open while the quote is in negotiation' do
    expect(sync).to be_open
    expect(budget.reload.erp_result['crm_sync_seen']).to eq('NEGOCIAÇÃO')
  end

  it 'wins the deal when the quote is closed in the ERP and reopens it when the quote goes back to negotiation' do
    erp_status[5001] = 'FECHADO'
    expect(sync).to be_won
    expect(rules).to eq(['erp_quote_won'])
    expect(deal.activities.automation.last.metadata).to include('number' => 5001, 'erp_status' => 'FECHADO')

    erp_status[5001] = 'NEGOCIAÇÃO'
    expect(sync).to be_open
    expect(rules).to contain_exactly('erp_quote_won', 'erp_quote_reopened')
  end

  it 'loses the deal with a matching reason when the quote is lost or cancelled' do
    Outsider::Crm::LostReason.create!(account: account, name: 'Preço', kind: :lost)
    cancelled = Outsider::Crm::LostReason.create!(account: account, name: 'Orçamento cancelado', kind: :lost)
    erp_status[5001] = 'CANCELADO'

    expect(sync).to have_attributes(status: 'lost', lost_reason_id: cancelled.id)
    expect(rules).to eq(['erp_quote_lost'])
  end

  it 'acts only when the ERP status changes: a deal reopened by hand stays open' do
    erp_status[5001] = 'FECHADO'
    sync
    deal.update!(status: :open)

    expect(sync).to be_open
    expect(rules).to eq(['erp_quote_won'])
  end

  it 'never changes a deal closed by hand' do
    deal.update!(status: :won)
    erp_status[5001] = 'PERDIDO'

    expect(sync).to be_won
    expect(rules).to be_empty
  end

  it 'skips accounts with the CRM off' do
    crm_enable(account, enabled: false)
    erp_status[5001] = 'FECHADO'

    expect(sync).to be_open
  end
end
