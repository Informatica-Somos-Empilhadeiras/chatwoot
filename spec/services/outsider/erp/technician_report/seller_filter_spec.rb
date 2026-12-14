require 'rails_helper'

# OUTSIDER (consultores): o vendedor vê no Desempenho dos técnicos só o que é dele (vendedor da OS primeiro, depois o do
# pedido) e o perfil escolhe à parte quem vê todos os vendedores.
RSpec.describe Outsider::Erp::TechnicianReport::SellerFilter do
  let(:raw) do
    {
      'attributed' => [
        # pedido da CRISTIANE (7) com uma OS dela e uma do JOAO (30)
        { 'pedido' => 155, 'vendedor_codigo' => 7, 'total' => 1000.0,
          'linhas' => [{ 'tecnico' => 'MARCOS', 'os' => 310, 'parte' => 600, 'vendedor_codigo' => 7 },
                       { 'tecnico' => 'PAULO', 'os' => 311, 'parte' => 400, 'vendedor_codigo' => 30 }] },
        # pedido do JOAO, mas a OS (sem vendedor) fica com o vendedor do pedido
        { 'pedido' => 156, 'vendedor_codigo' => 30, 'total' => 500.0,
          'linhas' => [{ 'tecnico' => 'MARCOS', 'os' => 312, 'parte' => 500, 'vendedor_codigo' => 0 }] },
        # pedido do JOAO com OS aberta pela CRISTIANE: é dela
        { 'pedido' => 157, 'vendedor_codigo' => 30, 'total' => 200.0,
          'linhas' => [{ 'tecnico' => 'PAULO', 'os' => 313, 'parte' => 200, 'vendedor_codigo' => 7 }] }
      ],
      'pending' => [],
      'unattributed' => [{ 'pedido' => 158, 'vendedor_codigo' => 7, 'total' => 90.0, 'linhas' => [] },
                         { 'pedido' => 159, 'vendedor_codigo' => 30, 'total' => 80.0, 'linhas' => [] }]
    }
  end

  it 'keeps only the lines of the OS seller, falling back to the sales order seller, with the share of each order' do
    mine = described_class.new(7).apply(raw)

    expect(mine['attributed'].map { |sale| [sale['pedido'], sale['linhas'].map { |line| line['os'] }, sale['peso']] })
      .to eq([[155, [310], 0.6], [157, [313], 1.0]])
    expect(mine['unattributed'].pluck('pedido')).to eq([158])

    joao = described_class.new(30).apply(raw)
    expect(joao['attributed'].map { |sale| [sale['pedido'], sale['peso']] }).to eq([[155, 0.4], [156, 1.0]])
  end

  it 'shows nothing to a person without an ERP user' do
    expect(described_class.new(0).apply(raw).values).to all(be_empty)
  end

  describe 'access profile rows' do
    let(:account) { create(:account) }

    it 'does not hand the full reports to a profile that only sees the report, and hides CRM parts on their own' do
      profile = Outsider::AccessProfile.create!(account: account, name: 'Pós-venda', kind: 'custom',
                                                permissions: { 'reports_technicians' => 'view', 'crm' => 'use',
                                                               'crm_proposals' => 'none', 'crm_catalog' => 'none' })

      expect(profile.level('reports_full')).to eq('none')
      expect(profile.level('crm_goals')).to eq('view')
      expect([profile.level('crm_proposals'), profile.level('crm_catalog')]).to eq(%w[none none])

      # OUTSIDER (Agenda): a antiga linha "todos os vendedores" sai do perfil ao salvar
      profile.update!(permissions: profile.permissions.merge('reports_technicians_all' => 'view', 'reports_full' => 'use'))
      expect(profile.reload.permissions).not_to have_key('reports_technicians_all')
      expect(profile.level('reports_full')).to eq('use')
    end
  end
end
