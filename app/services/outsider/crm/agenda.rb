# OUTSIDER (Agenda): CRM > Agenda (antes Tarefas). Junta numa lista só quem ligar e quando:
# - as tarefas do CRM (dos negócios que a pessoa enxerga);
# - os retornos marcados no "Registrar contato" sem negócio (Outsider::Crm::ContactLog#next_at);
# - os follow-ups abertos do ERP (Outsider::Erp::Followups) do vendedor (código do ERP da pessoa nas Configurações do ERP);
# - as ligações perdidas ainda sem retorno (Telefonia ligada, Outsider::Voice::CallAccess).
# Visões: atrasadas, hoje, 7 dias, abertas e concluídas (30 dias). Quem não é gestor nem administrador vê só o que é seu.
# O ERP é lido na hora (com a cópia de 5 minutos do Followups); se ele não responder, a Agenda mostra o resto e avisa.
class Outsider::Crm::Agenda # rubocop:disable Metrics/ClassLength
  VIEWS = %w[overdue today week open done].freeze
  LIMIT = 300
  DONE_DAYS = 30
  ZONE = 'America/Sao_Paulo'.freeze

  def initialize(account_user, access:)
    @account_user = account_user
    @account = account_user.account
    @access = access
    @erp_error = nil
  end

  # view: VIEWS; assignee: 'me' | 'all' | id de uma pessoa (só gestor e administrador)
  def build(view:, assignee:)
    view = VIEWS.include?(view.to_s) ? view.to_s : 'today'
    @people = people(assignee)
    open = open_items
    items = view == 'done' ? done_items : open.select { |item| in_view?(item, view) }
    {
      view: view, assignee: @people.nil? ? 'all' : @people.join(','), items: sort(items, view).first(LIMIT),
      counts: VIEWS.excluding('done').index_with { |key| open.count { |item| in_view?(item, key) } },
      erp: erp_meta
    }
  end

  # os itens abertos de uma pessoa, ou das pessoas e do cliente do ERP de uma empresa (a "Próxima ação" das páginas da
  # pessoa e da empresa e do painel do chat): tarefas dos negócios delas, retornos marcados para elas ou para o cliente
  # e os follow-ups abertos do ERP dos clientes
  def next_for_contact(contacts, clients)
    @people = nil
    ids = Array(contacts).map { |item| item.respond_to?(:id) ? item.id : item.to_i }
    tasks = Outsider::Crm::Task.pending.where(opportunity_id: visible_opportunities.where(contact_id: ids).select(:id))
    items = task_items(tasks) + callback_items(only: callbacks_for(ids, clients)) + (clients.any? ? erp_items(clients: clients) : [])
    sort(items, 'open')
  end

  private

  def manager? = @access.manager?
  def today = Time.current.in_time_zone(ZONE).beginning_of_day

  def people(assignee)
    me = [@account_user.user_id]
    return me unless manager?
    return nil if assignee.to_s == 'all'
    return me if assignee.blank? || assignee.to_s == 'me'

    id = assignee.to_i
    @account.account_users.exists?(user_id: id) ? [id] : me
  end

  def visible_opportunities
    @access.opportunities(Outsider::Crm::Opportunity.where(account_id: @account.id))
  end

  def open_items
    tasks = Outsider::Crm::Task.pending.where(account_id: @account.id, opportunity_id: visible_opportunities.select(:id))
    tasks = tasks.where(assignee_id: @people) if @people
    task_items(tasks) + callback_items + erp_items + call_items
  end

  def in_view?(item, view)
    due = item[:due_at]
    return view == 'open' if due.nil?

    case view
    when 'overdue' then due < today
    when 'today' then due >= today && due < today + 1.day
    when 'week' then due >= today && due < today + 8.days
    else true
    end
  end

  def sort(items, view)
    return items.sort_by { |item| item[:done_at] || Time.zone.at(0) }.reverse if view == 'done'

    items.sort_by { |item| [item[:due_at] ? 0 : 1, item[:due_at] || Time.zone.at(0), item[:key]] }
  end

  # --- tarefas do CRM
  def task_items(scope)
    scope.includes(:assignee, opportunity: :contact).order(:due_at).limit(LIMIT).map do |task|
      opportunity = task.opportunity
      { key: "task:#{task.id}", source: 'task', task_id: task.id, kind: task.kind, title: task.title, note: task.description,
        due_at: task.due_at&.in_time_zone(ZONE), done_at: task.completed_at, contact: contact_json(opportunity.contact),
        opportunity: opportunity_json(opportunity), assignee: Outsider::Crm::Serializer.user(task.assignee),
        can_complete: @access.complete_task?(task) }
    end
  end

  # --- retornos marcados sem negócio
  def callback_items(only: nil)
    scope = Outsider::Crm::ContactLog.pending_callbacks.where(account_id: @account.id).includes(:contact, :next_assignee)
    scope = scope.where(next_assignee_id: @people) if @people
    scope = scope.where(id: only.select(:id)) if only
    scope.order(:next_at).limit(LIMIT).map do |log|
      { key: "callback:#{log.id}", source: 'callback', log_id: log.id, title: log.next_note.presence, note: log.note,
        due_at: log.next_at.in_time_zone(ZONE), contact: contact_json(log.contact), client: client_json(log.erp_ref),
        assignee: Outsider::Crm::Serializer.user(log.next_assignee), can_complete: true }
    end
  end

  # retornos da pessoa (ou pessoas) e os marcados direto para o cliente do ERP (Reativar, sem pessoa)
  def callbacks_for(ids, clients)
    logs = Outsider::Crm::ContactLog.where(account_id: @account.id, contact_id: ids)
    clients.reduce(logs) do |scope, (empresa, codigo)|
      scope.or(Outsider::Crm::ContactLog.where(account_id: @account.id)
                                        .where('erp_ref @> ?::jsonb', { empresa: empresa.to_s, cliente: codigo.to_i }.to_json))
    end
  end

  # --- follow-ups do ERP
  def erp_settings = @erp_settings ||= Outsider::Erp::Settings.new(@account)

  def erp_visible?
    erp_settings.enabled? && Outsider::Access.for(@account_user).allows?('erp', 'view')
  end

  # códigos do ERP das pessoas escolhidas (nil = todos)
  def seller_codes
    return nil if @people.nil?

    map = erp_settings.data['user_erp_ids'].to_h
    @people.filter_map { |id| Integer(map[id.to_s].to_s, exception: false) }
  end

  def erp_items(view: 'open', clients: nil) # rubocop:disable Metrics/CyclomaticComplexity
    return [] unless erp_visible?

    codes = seller_codes
    return [] if codes == [] && clients.nil?

    rows = Outsider::Erp::Followups.new(@account).list(view: view, sellers: clients ? nil : codes, clients: clients)
    deals = erp_deals(rows)
    rows.map { |row| erp_item(row, deals) }
  rescue Outsider::Erp::Client::Error, Outsider::Erp::Snapshot::Loading => e
    @erp_error = e.message.presence || 'erp_unavailable'
    []
  end

  def erp_item(row, deals) # rubocop:disable Metrics/AbcSize
    done = row['status'] != Outsider::Erp::Followups::OPEN
    { key: "erp:#{row['key']}", source: 'erp', title: row['observacao'], note: row['observacao'],
      due_at: local(row['retorno']), done_at: done ? local(row['concluido'] || row['inclusao']) : nil,
      origem: row['origem'], status: row['status'], since: row['inclusao'],
      doc: { kind: row['kind'], empresa: row['empresa'], numero: row['codigo_origem'] },
      client: { empresa: row['empresa'], codigo: row['cliente_codigo'], nome: row['cliente'] },
      contact: row['contact'], person: { name: row['vendedor'], erp_code: row['vendedor_codigo'] },
      erp: row.slice('empresa', 'origem', 'codigo_origem', 'sequencia', 'serie', 'cliente_codigo', 'cliente', 'kind'),
      opportunity: deals[[row['empresa'], row['kind'], row['codigo_origem']]],
      can_write: erp_settings.followup_company?(row['empresa']), can_complete: true }
  end

  # negócio do CRM ligado ao documento do follow-up (orçamento ou OS feitos pelo chat com negócio)
  def erp_deals(rows)
    quotes = rows.select { |row| row['kind'] == 'quotes' }
    orders = rows.select { |row| row['kind'] == 'orders' }
    pairs = deal_pairs(Outsider::Erp::Budget, quotes, 'quotes') + deal_pairs(Outsider::Erp::OrderDraft, orders, 'orders')
    return {} if pairs.empty?

    visible = visible_opportunities.where(id: pairs.map(&:last)).index_by(&:id)
    pairs.each_with_object({}) do |(key, id), map|
      map[key] = opportunity_json(visible[id]) if visible[id]
    end
  end

  def deal_pairs(model, rows, kind)
    return [] if rows.empty?

    model.where(account_id: @account.id, company: rows.pluck('empresa').uniq, erp_number: rows.pluck('codigo_origem').uniq)
         .where.not(opportunity_id: nil).pluck(:company, :erp_number, :opportunity_id)
         .map { |company, number, id| [[company, kind, number], id] }
  end

  def erp_meta
    return { enabled: false } unless erp_visible?

    { enabled: true, error: @erp_error, write_companies: erp_settings.followup_companies,
      no_code: @people.present? && seller_codes.blank? }
  end

  # --- ligações perdidas sem retorno
  def call_items
    return [] unless voice_enabled? && (@people.nil? || @people == [@account_user.user_id])

    settings = Outsider::Voice::Settings.new(@account)
    calls = Outsider::Voice::CallAccess.new(@access, settings).scope(Outsider::Voice::Call.where(account_id: @account.id))
    calls.to_return.where(started_at: 7.days.ago..).includes(:contact).order(started_at: :desc).limit(50).map do |call|
      { key: "call:#{call.id}", source: 'call', call_id: call.id, title: nil, number: call.customer_number,
        due_at: call.started_at.in_time_zone(ZONE), contact: contact_json(call.contact), can_complete: false }
    end
  end

  def voice_enabled? = Outsider::Voice::Settings.new(@account).enabled?

  # --- concluídas (30 dias)
  def done_items
    since = DONE_DAYS.days.ago
    tasks = Outsider::Crm::Task.where(account_id: @account.id, opportunity_id: visible_opportunities.select(:id), completed_at: since..)
    tasks = tasks.where(completed_by_id: @people) if @people
    logs = Outsider::Crm::ContactLog.where(account_id: @account.id, created_at: since..).includes(:contact, :user, :opportunity)
    logs = logs.where(user_id: @people) if @people
    task_items(tasks) + logs.order(created_at: :desc).limit(LIMIT).map { |log| log_item(log) } + erp_items(view: 'done')
  end

  def log_item(log)
    { key: "log:#{log.id}", source: 'log', log_id: log.id, result: log.result, title: log.note, note: log.note,
      due_at: nil, done_at: log.created_at, contact: contact_json(log.contact), client: client_json(log.erp_ref),
      opportunity: log.opportunity && opportunity_json(log.opportunity), assignee: Outsider::Crm::Serializer.user(log.user),
      erp_status: log.erp_status }
  end

  # --- formatos
  def contact_json(contact)
    return if contact.nil?

    { id: contact.id, name: contact.name, phone_number: contact.phone_number, thumbnail: contact.avatar_url }
  end

  def opportunity_json(opportunity)
    return if opportunity.nil?

    { id: opportunity.id, code: opportunity.code, title: opportunity.title, status: opportunity.status }
  end

  def client_json(ref)
    ref = ref.to_h
    return if ref['cliente'].to_i.zero?

    { empresa: ref['empresa'], codigo: ref['cliente'].to_i, nome: ref['cliente_nome'] }
  end

  # "2026-12-14T14:56:00" (hora local do ERP, sem fuso) => hora de Brasília
  def local(value)
    value.present? ? ActiveSupport::TimeZone[ZONE].parse(value.to_s) : nil
  rescue ArgumentError
    nil
  end
end
