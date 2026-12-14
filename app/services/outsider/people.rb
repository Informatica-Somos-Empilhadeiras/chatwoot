# OUTSIDER (Contatos > Pessoas): a lista só de pessoas (sem os grupos do WhatsApp; empresas ficam em Contatos > Empresas,
# que são os clientes do ERP) e a página de uma pessoa. A página segue o caminho: dados do contato no topo, 1 Próxima
# ação (Outsider::Crm::Agenda#next_for_contact), 2 Em andamento (negócios do CRM e documentos abertos do ERP dos
# clientes ligados) e 3 Últimos contatos (registros da Agenda, ligações e conversas). O que vem do CRM e do ERP só aparece
# para quem tem acesso a eles; cada parte que falhar volta vazia, sem derrubar a página.
class Outsider::People
  PER_PAGE = 25
  FILTERS = %w[all with_company without_company mine].freeze
  GROUP = '%@g.us'.freeze
  RECENT = 12
  ERP_KEY = Outsider::Erp::ContactLink::KEY

  def initialize(account_user)
    @account_user = account_user
    @account = account_user.account
    @user = account_user.user
  end

  # q (nome, telefone ou e-mail), filter (FILTERS), page, company (unidade do ERP do cliente ligado), label (etiqueta)
  def directory(query:, filter:, page:, company: nil, label: nil) # rubocop:disable Metrics/AbcSize
    base = narrowed(searched(people, query), company, label)
    filter = FILTERS.include?(filter.to_s) ? filter.to_s : 'all'
    page = [page.to_i, 1].max
    scope = filtered(base, filter).order(Arel.sql('contacts.last_activity_at DESC NULLS LAST'), :id)
    contacts = scope.offset((page - 1) * PER_PAGE).limit(PER_PAGE).to_a
    latest = latest_conversations(contacts.map(&:id))
    {
      payload: contacts.map { |contact| row(contact, latest[contact.id]) }, page: page, per_page: PER_PAGE,
      total: scope.count, counts: FILTERS.index_with { |key| filtered(base, key).count }
    }
  end

  # brief: o painel do contato no chat (sem os últimos contatos, que o chat já mostra)
  def page(contact, brief: false) # rubocop:disable Metrics/AbcSize
    conversation = latest_conversations([contact.id])[contact.id]
    links = Outsider::Erp::ContactLink.new(contact).links
    clients = erp_visible? ? links.map { |link| [link['empresa'], link['codigo'].to_i] } : []
    {
      contact: contact_json(contact), conversation: conversation_json(conversation), responsible: user_json(conversation&.assignee),
      companies: links, labels: contact.label_list, next_action: part { next_action([contact.id], clients) },
      deals: part { deals([contact.id]) }, erp_docs: part { erp_docs(links) },
      recent: brief ? [] : part { recent([contact.id], []) }, access: access_json
    }
  end

  # a parte do CRM e do chat da página da empresa (Outsider::Erp::ClientSheet traz a do ERP): próxima ação, negócios
  # e últimos contatos das pessoas ligadas ao cliente
  def company(company, code, contact_ids)
    clients = erp_visible? ? [[company.to_s, code.to_i]] : []
    { next_action: part { next_action(contact_ids, clients) }, deals: part { deals(contact_ids) },
      recent: part { recent(contact_ids, [[company.to_s, code.to_i]]) }, access: access_json }
  end

  private

  def part
    yield
  rescue Outsider::Erp::Client::Error, Outsider::Erp::Snapshot::Loading => e
    { error: e.message.presence || 'erp_unavailable' }
  end

  def people
    @account.contacts.where("COALESCE(contacts.identifier, '') NOT LIKE ?", GROUP)
  end

  def searched(scope, query)
    query = query.to_s.squish.first(80)
    return scope if query.empty?

    digits = query.delete('^0-9')
    term = "%#{Contact.sanitize_sql_like(query)}%"
    condition = scope.where('contacts.name ILIKE :t OR contacts.email ILIKE :t', t: term)
    digits.size >= 4 ? condition.or(scope.where('contacts.phone_number LIKE ?', "%#{digits}%")) : condition
  end

  def narrowed(scope, company, label)
    scope = scope.where("contacts.additional_attributes -> '#{ERP_KEY}' @> ?::jsonb", [{ empresa: company.to_s }].to_json) if company.present?
    scope = scope.tagged_with(label.to_s) if label.present?
    scope
  end

  def filtered(scope, filter)
    linked = "jsonb_array_length(COALESCE(contacts.additional_attributes -> '#{ERP_KEY}', '[]'::jsonb)) > 0"
    case filter
    when 'with_company' then scope.where(linked)
    when 'without_company' then scope.where.not(linked)
    when 'mine' then scope.where(id: @account.conversations.where(assignee_id: @user.id).select(:contact_id))
    else scope
    end
  end

  # a conversa mais recente de cada contato (com quem está)
  def latest_conversations(ids)
    return {} if ids.empty?

    @account.conversations.where(contact_id: ids).select('DISTINCT ON (conversations.contact_id) conversations.*')
            .order('conversations.contact_id', last_activity_at: :desc).includes(:assignee, :inbox).index_by(&:contact_id)
  end

  def row(contact, conversation)
    link = Outsider::Erp::ContactLink.new(contact).links.first
    contact_json(contact).merge(
      company: link ? { empresa: link['empresa'], codigo: link['codigo'], nome: link['nome'] } : nil,
      company_name: contact.additional_attributes.to_h['company_name'].presence,
      responsible: user_json(conversation&.assignee), conversation: conversation_json(conversation)
    )
  end

  def contact_json(contact)
    attributes = contact.additional_attributes.to_h
    {
      id: contact.id, name: contact.name, phone_number: contact.phone_number, email: contact.email, thumbnail: contact.avatar_url,
      identifier: contact.identifier, company_name: attributes['company_name'].presence, city: attributes['city'].presence,
      description: attributes['description'].presence, job_title: contact.custom_attributes.to_h['cargo'].presence,
      created_at: contact.created_at, last_activity_at: contact.last_activity_at
    }
  end

  def conversation_json(conversation)
    return if conversation.nil?

    { display_id: conversation.display_id, status: conversation.status, inbox: conversation.inbox&.name,
      last_activity_at: conversation.last_activity_at, assignee: user_json(conversation.assignee) }
  end

  def user_json(user) = user && { id: user.id, name: user.name, thumbnail: user.avatar_url }

  def access_json
    { crm: crm_access.enabled?, erp: erp_visible?, voice: Outsider::Voice::Settings.new(@account).enabled?,
      administrator: @account_user.administrator? }
  end

  def crm_access = @crm_access ||= Outsider::Crm::Access.new(@account_user)

  def erp_settings = @erp_settings ||= Outsider::Erp::Settings.new(@account)

  def erp_visible?
    erp_settings.enabled? && Outsider::Access.for(@account_user).allows?('erp', 'view')
  end

  def next_action(ids, clients)
    return [] unless crm_access.enabled?

    Outsider::Crm::Agenda.new(@account_user, access: crm_access).next_for_contact(ids, clients).first(3)
  end

  def deals(ids)
    return [] unless crm_access.enabled? && ids.any?

    scope = crm_access.opportunities(Outsider::Crm::Opportunity.where(account_id: @account.id, contact_id: ids)).open
    scope.includes(:stage, :owner, :business_unit).order(updated_at: :desc).limit(10).map do |deal|
      { id: deal.id, code: deal.code, title: deal.title, value_cents: deal.value_cents, stage: deal.stage&.name,
        unit: deal.business_unit&.name, owner: user_json(deal.owner) }
    end
  end

  # orçamentos em negociação e OS abertas dos clientes do ERP ligados à pessoa
  def erp_docs(links) # rubocop:disable Metrics/CyclomaticComplexity
    return [] unless erp_visible? && links.any?

    clients = links.map { |link| [link['empresa'], link['codigo'].to_i] }
    docs = []
    docs += erp_list('quotes', 'negotiation', clients) if erp_settings.quotes_enabled? && allows?('erp_quotes')
    docs += erp_list('orders', 'open', clients) if erp_settings.orders_enabled? && allows?('erp_orders')
    docs
  end

  def allows?(screen) = Outsider::Access.for(@account_user).allows?(screen, 'view')

  def erp_list(kind, view, clients)
    Outsider::Erp::Records::Lister.new(@account, kind, user: @user).page(view: view, clients: clients, per: 6)[:items].map do |row|
      row.slice('banco', 'numero', 'data', 'status', 'total', 'pessoa', 'substatus', 'equipamento').merge('kind' => kind)
    end
  end

  # registros da Agenda, ligações e conversas, do mais novo para o mais antigo (clients: registros feitos direto para o
  # cliente do ERP, sem pessoa)
  def recent(ids, clients)
    events = log_events(ids, clients) + call_events(ids) + conversation_events(ids)
    events.sort_by { |event| event[:at] }.reverse.first(RECENT)
  end

  def log_events(ids, clients) # rubocop:disable Metrics/AbcSize
    logs = Outsider::Crm::ContactLog.where(account_id: @account.id, contact_id: ids)
    logs = clients.reduce(logs) do |scope, (empresa, codigo)|
      scope.or(Outsider::Crm::ContactLog.where(account_id: @account.id)
                                        .where('erp_ref @> ?::jsonb', { empresa: empresa, cliente: codigo }.to_json))
    end
    logs.includes(:user, :contact).order(created_at: :desc).limit(RECENT).map do |log|
      { type: 'log', at: log.created_at, result: log.result, note: log.note, user: user_json(log.user), erp_status: log.erp_status,
        origem: log.erp_ref['origem'], numero: log.erp_ref['codigo_origem'], kind: log.erp_ref['kind'], person: log.contact&.name }
    end
  end

  def call_events(ids)
    return [] unless Outsider::Voice::Settings.new(@account).enabled? && ids.any?

    Outsider::Voice::Call.where(account_id: @account.id, contact_id: ids).external.includes(:user, :contact)
                         .order(started_at: :desc).limit(RECENT).map do |call|
      { type: 'call', at: call.started_at, direction: call.direction, status: call.status, talk_seconds: call.talk_seconds,
        user: user_json(call.user), recorded: call.recording.attached?, person: call.contact&.name }
    end
  end

  def conversation_events(ids)
    @account.conversations.where(contact_id: ids).includes(:inbox, :contact).order(last_activity_at: :desc).limit(4).map do |conversation|
      message = conversation.messages.where(private: false).where.not(content: [nil, '']).reorder(created_at: :desc).first
      { type: 'conversation', at: conversation.last_activity_at, display_id: conversation.display_id, inbox: conversation.inbox&.name,
        status: conversation.status, text: message&.content.to_s.squish.first(140).presence,
        incoming: message&.incoming?, person: conversation.contact&.name }
    end
  end
end
