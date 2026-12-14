require 'rails_helper'

# OUTSIDER (Agenda e contatos): CRM > Agenda (tarefas, retornos, follow-ups do ERP), o "Registrar contato", a gravação
# dos follow-ups no ERP (do jeito do app Mais Prático), Contatos > Pessoas, o "Abrir conversa" e a linha "Relatórios e
# desempenho completos". O ERP é simulado pela SQL recebida.
RSpec.describe 'Outsider agenda and contacts' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account) }
  let(:unit) { crm_unit(account) }
  let(:seller) { create(:user, account: account, role: :agent) }
  let(:other) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Carlos Mendes', phone_number: '+5562996441020') }
  let(:sqls) { [] }
  let(:followup_status) { ['CONCLUÍDO'] }
  let(:followup_columns) do
    %w[Sequencia Origem CodigoOrigem SerieFatura CodigoCliente CodVendedor DataAtual DataRetorno DataConcluido Status Observacao
       meiocontato OrigemCRMMobile DataAlteracaoCRMMobile]
  end
  let(:followup_row) do
    { 'banco' => 'somosemp', 'sequencia' => 3, 'origem' => 'ORÇAMENTO', 'codigo_origem' => 2835, 'serie' => 'A', 'cliente_codigo' => 700,
      'vendedor_codigo' => 6, 'inclusao' => '2026-12-01 10:00:00',
      'retorno' => Time.current.in_time_zone('America/Sao_Paulo').strftime('%F 23:50:00'),
      'concluido' => nil, 'status' => 'ABERTO', 'observacao' => 'Negociando com o cliente', 'meio' => nil, 'cliente' => 'PRIMA FOODS SA',
      'fantasia' => nil, 'vendedor' => 'FABIANA' }
  end

  def account_user(user) = account.account_users.find_by(user: user)
  def crm_access(user) = Outsider::Crm::Access.new(account_user(user))

  def erp_settings(extra = {})
    account.update!(internal_attributes: account.reload.internal_attributes.merge('outsider_erp' => {
      'enabled' => true, 'base_url' => 'https://somos.inntegra.com.br', 'companies' => %w[somosemp somosfilial], 'quotes_enabled' => true,
      'user_erp_ids' => { seller.id.to_s => '6' }
    }.merge(extra)))
  end

  def answer(sql) # rubocop:disable Metrics/CyclomaticComplexity
    if sql.include?('information_schema')
      return [{ 'tamanho' => 500 }] if sql.include?('CHARACTER_MAXIMUM_LENGTH')

      table = sql[/LOWER\(TABLE_NAME\) = '(\w+)'/, 1]
      names = { 'followup' => followup_columns, 'clientes' => %w[CodigoCliente Nome Apelido], 'funcionarios' => %w[CodigoFuncionario Nome] }
      return names.fetch(table, []).map { |name| { 'COLUMN_NAME' => name } }
    end
    return [{ 'status' => followup_status.shift || 'CONCLUÍDO' }] if sql.include?(' AS status FROM')
    return [{ 'seq' => 4 }] if sql.include?(' AS seq FROM')
    return [followup_row] if sql.start_with?('SELECT X.*')

    []
  end

  before do
    unit.members.create!(account: account, user: seller, role: :seller)
    unit.members.create!(account: account, user: other, role: :seller)
    stub_request(:put, %r{/dashboard/api/query_execute}).to_return do |request|
      sql = JSON.parse(request.body)['SQL_Execute']
      sqls << sql
      { status: 200, body: answer(sql).to_json }
    end
  end

  describe Outsider::Erp::FollowupWriter do
    let(:ref) { { 'empresa' => 'somosemp', 'origem' => 'ORÇAMENTO', 'codigo_origem' => 2835, 'sequencia' => 3, 'serie' => 'A' } }

    it 'refuses to write while the key is off or the unit is not checked' do
      erp_settings
      expect { described_class.new(account, seller).conclude(ref) }.to raise_error(described_class::Blocked, 'disabled')
      erp_settings('followup_write_enabled' => true, 'followup_companies' => %w[somosfilial])
      expect { described_class.new(account, seller).conclude(ref) }.to raise_error(described_class::Blocked, 'disabled')
      expect(sqls.grep(/UPDATE|INSERT/)).to be_empty
    end

    it 'concludes only an open follow-up of that document and creates the next one like the app does' do
      erp_settings('followup_write_enabled' => true, 'followup_companies' => %w[somosemp])
      writer = described_class.new(account, seller)
      writer.conclude(ref, note: "Falou com o cliente: vai aprovar'")
      sequence = writer.create(ref.merge('cliente' => 700, 'seller' => 9), retorno: '2026-12-17T09:00:00-03:00', note: 'Retorno')

      update = sqls.grep(/\AUPDATE/).first
      expect(update).to start_with('UPDATE somosemp.followup F SET')
      expect(update).to include("UPPER(TRIM(F.`Status`)) = 'ABERTO'", 'F.`Sequencia` = 3', "F.`Origem` = 'ORÇAMENTO'", 'F.`CodigoOrigem` = 2835')
      expect(update).to include("vai aprovar\\'") # aspas escapadas
      insert = sqls.grep(/\AINSERT/).first
      expect(insert).to start_with('INSERT INTO somosemp.followup (`Sequencia`')
      expect(insert).to include('IFNULL(MAX(N.`Sequencia`), 0) + 1', "'2026-12-17 09:00:00'", 'OrigemCRMMobile')
      expect(insert).to include("'ABERTO'", ' 6') # vendedor = código do ERP de quem registrou
      expect(sequence).to eq(4)
    end

    it 'reports when the ERP did not conclude it (already closed by someone else)' do
      erp_settings('followup_write_enabled' => true, 'followup_companies' => %w[somosemp])
      followup_status.replace(['ABERTO'])
      expect { described_class.new(account, seller).conclude(ref) }.to raise_error(described_class::Blocked, 'not_concluded')
    end
  end

  describe Outsider::Crm::ContactRecorder do
    let(:deal) { crm_opportunity(account, unit, contact: contact, owner: seller) }

    it 'completes the task, schedules the next call as a deal task and logs it on the timeline' do
      task = deal.tasks.create!(account: account, title: 'Ligar', kind: :call, due_at: 1.hour.ago, assignee: seller)
      Current.user = seller
      log = described_class.new(account_user(seller), access: crm_access(seller)).record(
        task_id: task.id, opportunity_id: deal.id, result: 'answered', note: 'Vai aprovar',
        next: { at: 2.days.from_now.iso8601, note: 'Confirmar aprovação' }
      )

      expect(task.reload).to be_completed
      expect(log.next_task).to have_attributes(kind: 'call', title: 'Confirmar aprovação', assignee_id: seller.id)
      expect(deal.activities.where(kind: :contact_logged).count).to eq(1)
      expect(log.erp_status).to eq('none')
    end

    it 'keeps a callback on the contact when there is no deal and closes it on the next record' do
      recorder = described_class.new(account_user(seller), access: crm_access(seller))
      first = recorder.record(contact_id: contact.id, result: 'no_answer', next: { at: 1.day.from_now.iso8601 })
      expect(first).to be_callback_pending

      recorder.record(contact_id: contact.id, callback_log_id: first.id, result: 'answered')
      expect(first.reload.next_done_at).to be_present
    end

    it 'does not let a seller close somebody else callback' do
      log = described_class.new(account_user(other), access: crm_access(other))
                           .record(contact_id: contact.id, result: 'no_answer', next: { at: 1.day.from_now.iso8601 })
      expect do
        described_class.new(account_user(seller), access: crm_access(seller)).record(contact_id: contact.id, callback_log_id: log.id,
                                                                                     result: 'answered')
      end.to raise_error(described_class::Forbidden)
    end

    it 'concludes the ERP follow-up and creates the next there when the key is on' do
      erp_settings('followup_write_enabled' => true, 'followup_companies' => %w[somosemp])
      log = described_class.new(account_user(seller), access: crm_access(seller)).record(
        contact_id: contact.id, result: 'answered', conclude_erp: true, next: { at: 3.days.from_now.iso8601 },
        erp: { empresa: 'somosemp', origem: 'ORÇAMENTO', codigo_origem: 2835, sequencia: 3, serie: 'A', cliente_codigo: 700 }
      )

      expect(log.erp_status).to eq('created')
      expect(log.erp_ref).to include('proxima_sequencia' => 4, 'cliente' => 700)
      expect(log.next_done_at).to be_present # o próximo ficou no ERP, não vira retorno aqui
    end

    it 'keeps the record with a warning when the ERP write is off' do
      erp_settings
      log = described_class.new(account_user(seller), access: crm_access(seller)).record(
        contact_id: contact.id, result: 'answered', conclude_erp: true,
        erp: { empresa: 'somosemp', origem: 'ORÇAMENTO', codigo_origem: 2835, sequencia: 3 }
      )
      expect(log).to be_persisted
      expect(log).to have_attributes(erp_status: 'failed', erp_message: 'disabled')
    end
  end

  describe Outsider::Crm::Agenda do
    it 'joins deal tasks, callbacks and the seller ERP follow-ups, each person seeing only their own' do
      erp_settings
      deal = crm_opportunity(account, unit, contact: contact, owner: seller)
      deal.tasks.create!(account: account, title: 'Ligar ontem', kind: :call, due_at: 1.day.ago, assignee: seller)
      deal.tasks.create!(account: account, title: 'Do outro', kind: :call, due_at: 1.hour.from_now, assignee: other)
      Outsider::Crm::ContactLog.create!(account: account, contact: contact, user: seller, result: 'no_answer', next_at: 2.hours.from_now,
                                        next_assignee: seller)

      result = described_class.new(account_user(seller), access: crm_access(seller)).build(view: 'open', assignee: 'all')

      expect(result[:items].pluck(:source)).to contain_exactly('task', 'callback', 'erp')
      expect(result[:counts]['overdue']).to eq(1)
      expect(sqls.grep(/\ASELECT X\.\*/).first).to include('X.vendedor_codigo IN (6)')
      erp = result[:items].find { |item| item[:source] == 'erp' }
      expect(erp).to include(can_write: false, doc: { kind: 'quotes', empresa: 'somosemp', numero: 2835 })
    end

    it 'finds the next action of a company: its people tasks, client callbacks and ERP follow-ups' do
      erp_settings
      deal = crm_opportunity(account, unit, contact: contact, owner: seller)
      deal.tasks.create!(account: account, title: 'Ligar', kind: :call, due_at: 1.hour.from_now, assignee: seller)
      Outsider::Crm::ContactLog.create!(account: account, user: seller, result: 'scheduled', next_at: 3.hours.from_now, next_assignee: seller,
                                        erp_ref: { 'empresa' => 'somosemp', 'cliente' => 700, 'cliente_nome' => 'PRIMA' })
      Outsider::Crm::ContactLog.create!(account: account, user: seller, result: 'scheduled', next_at: 3.hours.from_now, next_assignee: seller,
                                        erp_ref: { 'empresa' => 'somosemp', 'cliente' => 701 })

      items = described_class.new(account_user(seller), access: crm_access(seller)).next_for_contact([contact.id], [['somosemp', 700]])

      expect(items.pluck(:source)).to contain_exactly('task', 'callback', 'erp')
      expect(items.find { |item| item[:source] == 'callback' }[:client]).to include(codigo: 700)
    end

    it 'shows the agenda without the ERP part when the ERP is down' do
      erp_settings
      stub_request(:put, %r{/dashboard/api/query_execute}).to_return(status: 500, body: 'erro')
      result = described_class.new(account_user(seller), access: crm_access(seller)).build(view: 'today', assignee: 'me')
      expect(result[:erp][:error]).to be_present
      expect(result[:items]).to eq([])
    end
  end

  describe Outsider::People do
    it 'lists only people (no WhatsApp groups) and filters by ERP company link' do
      contact.update!(additional_attributes: { 'outsider_erp_clients' => [{ 'empresa' => 'somosemp', 'codigo' => 700, 'nome' => 'PRIMA' }] })
      create(:contact, account: account, name: 'Sem empresa')
      create(:contact, account: account, name: 'Grupo', identifier: '1203630@g.us')

      service = described_class.new(account_user(seller))
      all = service.directory(query: nil, filter: 'all', page: 1)
      expect(all[:payload].pluck(:name)).to contain_exactly('Carlos Mendes', 'Sem empresa')
      expect(all[:counts]).to include('with_company' => 1, 'without_company' => 1)
      expect(service.directory(query: '99644', filter: 'all', page: 1)[:payload].pluck(:name)).to eq(['Carlos Mendes'])
      expect(service.directory(query: nil, filter: 'with_company', page: 1)[:payload].first[:company]).to include(codigo: 700)
      expect(service.directory(query: nil, filter: 'all', page: 1, company: 'somosfilial')[:total]).to eq(0)
      expect(service.directory(query: nil, filter: 'all', page: 1, company: 'somosemp')[:total]).to eq(1)
      contact.update!(label_list: ['pos-venda'])
      expect(service.directory(query: nil, filter: 'all', page: 1, label: 'pos-venda')[:payload].pluck(:name)).to eq(['Carlos Mendes'])
    end

    it 'gives the company page its CRM part from the people linked to the client' do
      erp_settings
      crm_opportunity(account, unit, contact: contact, owner: seller)
      part = described_class.new(account_user(seller)).company('somosemp', 700, [contact.id])
      expect(part[:deals].size).to eq(1)
      expect(part[:next_action].pluck(:source)).to include('erp')
      expect(part[:recent]).to eq([])
    end

    it 'builds the person page with the path parts' do
      page = described_class.new(account_user(seller)).page(contact)
      expect(page[:contact][:name]).to eq('Carlos Mendes')
      expect(page.keys).to include(:next_action, :deals, :erp_docs, :recent, :access)
      expect(described_class.new(account_user(seller)).page(contact, brief: true)[:recent]).to eq([])
    end
  end

  describe Outsider::ContactConversation do
    let(:inbox) { create(:inbox, account: account) }

    before { create(:inbox_member, inbox: inbox, user: seller) }

    it 'opens, reopens or creates the contact conversation' do
      contact_inbox = create(:contact_inbox, contact: contact, inbox: inbox)
      service = described_class.new(account_user(seller), contact)
      conversation = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox, status: :resolved)

      expect(service.open(inbox_id: nil)).to include(action: 'reopened', display_id: conversation.display_id)
      expect(conversation.reload).to be_open
      expect(service.open(inbox_id: nil)).to include(action: 'opened')

      conversation.update!(status: :resolved)
      conversation.destroy!
      created = service.open(inbox_id: nil)
      expect(created[:action]).to eq('created')
      expect(account.conversations.find_by(display_id: created[:display_id]).assignee).to eq(seller)
    end
  end

  describe 'Relatórios e desempenho completos' do
    it 'opens the report rows and every seller numbers for whoever uses it' do
      profile = Outsider::AccessProfile.create!(account: account, name: 'Gestor', permissions: { 'reports_full' => 'use', 'erp' => 'use' })
      Outsider::AccessMember.create!(account: account, user: seller, profile: profile)
      access = Outsider::Access.for(account_user(seller))
      expect(access.allows?('reports_technicians', 'view')).to be(true)
      expect(access.allows?('crm_goals', 'view')).to be(true)
      expect(Outsider::Access.for(account_user(other)).allows?('reports_technicians', 'view')).to be(false)
    end
  end
end
