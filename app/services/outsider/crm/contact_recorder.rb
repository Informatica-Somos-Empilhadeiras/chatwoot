# OUTSIDER (Agenda): "Registrar contato" (depois de ligar, ou a qualquer hora pela Agenda, pela página da pessoa e pelo
# painel do chat). Numa ida só:
# 1. conclui o que estava agendado: a tarefa do negócio, o retorno marcado antes (ContactLog#next_at) e, com a chave
#    "Gravar follow-ups no ERP" ligada na unidade e a pessoa pedindo, o follow-up do ERP (Outsider::Erp::FollowupWriter);
# 2. guarda o registro (resultado, observação, a ligação que acabou de acontecer, o negócio) e põe na linha do tempo;
# 3. marca o próximo retorno: no ERP (quando concluiu lá), senão como tarefa do negócio, senão como retorno do contato.
# O ERP vem antes de gravar aqui; se ele falhar, o registro continua no Chatwoot com o aviso (erp_status failed).
class Outsider::Crm::ContactRecorder
  class Forbidden < StandardError; end

  CALL_WINDOW = 3.hours
  TASK_TITLE_MAX = 120

  def initialize(account_user, access:)
    @account_user = account_user
    @account = account_user.account
    @user = account_user.user
    @access = access
  end

  # params: contact_id, opportunity_id, task_id, callback_log_id, call_id, result, note,
  #         erp: { empresa, origem, codigo_origem, sequencia, serie, cliente_codigo, cliente, kind }, conclude_erp,
  #         next: { at, note, assignee_id }
  def record(params) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    params = params.to_h.deep_stringify_keys
    contact = find_contact(params['contact_id'])
    opportunity = find_opportunity(params['opportunity_id'])
    task = find_task(params['task_id'], opportunity)
    opportunity ||= task&.opportunity
    callback = find_callback(params['callback_log_id'])
    erp = erp_ref(params['erp'])
    log = build_log(params, contact || opportunity&.contact || callback&.contact, opportunity, task, erp)
    write_erp(log, params, erp)

    ActiveRecord::Base.transaction do
      task&.complete!(@user) unless task&.completed?
      callback&.update!(next_done_at: Time.current)
      schedule_next(log, params['next'].to_h, opportunity)
      log.save!
      log_activity(log, opportunity)
    end
    log
  end

  private

  def find_contact(id)
    id.present? ? @account.contacts.find(id) : nil
  end

  def find_opportunity(id)
    return if id.blank?

    opportunity = @access.opportunities(Outsider::Crm::Opportunity.where(account_id: @account.id)).find(id)
    raise Forbidden unless @access.view_opportunity?(opportunity)

    opportunity
  end

  def find_task(id, opportunity)
    return if id.blank?

    task = Outsider::Crm::Task.where(account_id: @account.id).find(id)
    raise Forbidden if opportunity && task.opportunity_id != opportunity.id
    raise Forbidden unless @access.complete_task?(task)

    task
  end

  def find_callback(id)
    return if id.blank?

    log = Outsider::Crm::ContactLog.where(account_id: @account.id).find(id)
    raise Forbidden unless @access.manager? || [log.next_assignee_id, log.user_id].include?(@user.id)

    log
  end

  def erp_ref(value) # rubocop:disable Metrics/AbcSize
    ref = value.to_h.stringify_keys.slice('empresa', 'origem', 'codigo_origem', 'sequencia', 'serie', 'cliente_codigo', 'cliente', 'kind')
    return {} if ref['empresa'].blank?

    { 'empresa' => ref['empresa'].to_s, 'origem' => ref['origem'].to_s.first(40), 'codigo_origem' => ref['codigo_origem'].to_i,
      'sequencia' => ref['sequencia'].to_i, 'serie' => ref['serie'].to_s.first(5).presence, 'cliente' => ref['cliente_codigo'].to_i,
      'cliente_nome' => ref['cliente'].to_s.squish.first(120), 'kind' => ref['kind'].to_s.first(20).presence }.compact
  end

  def build_log(params, contact, opportunity, task, erp)
    Outsider::Crm::ContactLog.new(
      account_id: @account.id, contact: contact, opportunity: opportunity, task: task, user: @user, erp_ref: erp,
      result: params['result'].to_s, note: params['note'].to_s.strip.first(5000).presence,
      call: find_call(params['call_id'], contact)
    )
  end

  # a ligação que acabou de acontecer com esse contato (a da tela, ou a mais recente da pessoa para o número dele)
  def find_call(id, contact)
    calls = Outsider::Voice::Call.where(account_id: @account.id)
    return calls.find_by(id: id) if id.present?
    return if contact.nil?

    digits = contact.phone_number.to_s.gsub(/\D/, '').last(8)
    recent = calls.where(started_at: CALL_WINDOW.ago..).order(started_at: :desc)
    recent.where(contact_id: contact.id).where(user_id: @user.id).first ||
      (digits.size == 8 && recent.where(user_id: @user.id).where('to_number LIKE :d OR from_number LIKE :d', d: "%#{digits}").first)
  end

  # conclui no ERP e, com o próximo retorno, cria o próximo follow-up lá (o mesmo documento)
  def write_erp(log, params, erp)
    return unless erp.present? && ActiveModel::Type::Boolean.new.cast(params['conclude_erp'])
    return log.assign_attributes(erp_status: 'failed', erp_message: 'no_access') unless erp_allowed?

    writer = Outsider::Erp::FollowupWriter.new(@account, @user)
    writer.conclude({ 'empresa' => erp['empresa'], 'origem' => erp['origem'], 'codigo_origem' => erp['codigo_origem'],
                      'sequencia' => erp['sequencia'], 'serie' => erp['serie'] }, note: erp_note(log))
    log.erp_status = 'concluded'
    create_next_erp(writer, log, params['next'].to_h, erp)
  rescue Outsider::Erp::FollowupWriter::Blocked, Outsider::Erp::Client::Error => e
    log.assign_attributes(erp_status: log.erp_status == 'concluded' ? 'concluded' : 'failed', erp_message: e.message.to_s.first(255))
  end

  def erp_allowed?
    Outsider::Access.for(@account_user).allows?('erp', 'use')
  end

  def create_next_erp(writer, log, next_params, erp)
    return if next_params['at'].blank?

    sequence = writer.create(erp.slice('empresa', 'origem', 'codigo_origem', 'serie', 'cliente'), retorno: next_params['at'],
                                                                                                  note: next_note(next_params, log))
    log.erp_status = 'created'
    log.erp_ref = log.erp_ref.merge('proxima_sequencia' => sequence)
  end

  def erp_note(log)
    [Outsider::Crm::ContactLog.human_result(log.result), log.note].compact_blank.join(': ').first(400)
  end

  def next_note(next_params, log)
    note = next_params['note'].to_s.squish.presence
    [note, ("Anterior: #{log.note.to_s.squish}" if log.note.present?)].compact.join(' | ').first(500).presence || 'Retorno'
  end

  # o próximo retorno: no ERP (já criado acima), senão tarefa do negócio, senão retorno do próprio contato
  def schedule_next(log, next_params, opportunity) # rubocop:disable Metrics/AbcSize
    at = parse_time(next_params['at'])
    return if at.nil?

    log.next_at = at
    log.next_note = next_params['note'].to_s.squish.first(500).presence
    log.next_assignee_id = assignee_id(next_params['assignee_id'])
    return log.next_done_at = Time.current if log.erp_status == 'created'
    return if opportunity.nil? || !opportunity.open?

    task = opportunity.tasks.create!(account_id: @account.id, title: task_title(log), kind: :call, due_at: at,
                                     assignee_id: log.next_assignee_id, created_by: @user)
    log.next_task = task
  end

  def task_title(log)
    (log.next_note.presence || "Retorno: #{log.contact&.name || log.erp_ref['cliente_nome']}").first(TASK_TITLE_MAX)
  end

  # outra pessoa só para gestor e administrador; sem escolha, quem registrou
  def assignee_id(value)
    id = value.to_i
    return @user.id unless id.positive? && id != @user.id && @access.manager?

    @account.account_users.exists?(user_id: id) ? id : @user.id
  end

  def parse_time(value)
    value.present? ? Time.zone.parse(value.to_s) : nil
  rescue ArgumentError
    nil
  end

  def log_activity(log, opportunity)
    return if opportunity.nil?

    opportunity.activities.create!(account_id: @account.id, user: @user, kind: :contact_logged, body: log.note,
                                   metadata: { log_id: log.id, result: log.result, call_id: log.call_id, erp_status: log.erp_status,
                                               next_at: log.next_at&.iso8601, origem: log.erp_ref['origem'],
                                               numero: log.erp_ref['codigo_origem'] }.compact)
  end
end
