# OUTSIDER (app Somos Chat): histórico de ligações do telefone (aba Recentes). Só o histórico, nunca a gravação.
#   Consultor: só as ligações dele (as que fez ou tentou, as que atendeu e as que tocaram para ele sem resposta: com
#   cliente pelo user_id, internas pelo ramal).
#   Administrador: as de todos, com o filtro de consultor (user_id; vazio = todos) e o nome de quem atendeu ou ligou.
#   kind: all (todas), out (feitas), in (recebidas), missed (não atendidas: recebidas perdidas, feitas sem resposta,
#   ocupado e falha).
class Outsider::Voice::History
  PER_PAGE = 40
  KINDS = %w[all out in missed].freeze
  NOT_ANSWERED = %i[missed unanswered busy failed].freeze

  def initialize(account_user, settings)
    @account_user = account_user
    @user = account_user.user
    @account = account_user.account
    @settings = settings
  end

  def admin?
    @account_user.administrator?
  end

  def rows(kind:, user_id: nil, page: 1)
    view(user_id)
    calls = filter(scope(user_id), kind).includes(:contact, :user).order(started_at: :desc)
                                        .offset(([page.to_i, 1].max - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    { calls: calls.first(PER_PAGE).map { |call| row(call) }, more: calls.size > PER_PAGE, admin: admin?,
      agents: admin? ? agents : [] }
  end

  # quantas não atendidas a pessoa (ou o filtro do administrador) tem nos últimos 7 dias, para o número no filtro
  def missed_count(user_id: nil)
    view(user_id)
    filter(scope(user_id), 'missed').where(started_at: 7.days.ago..).count
  end

  private

  # quem está sendo visto: o próprio consultor; para o administrador, o filtro (nil = todos)
  def view(user_id)
    @own_extensions = nil
    @viewed = if !admin? then @user
              elsif user_id.present? then @account.users.find(user_id)
              end
  end

  def base
    Outsider::Voice::Call.where(account_id: @account.id).where.not(status: :ringing)
  end

  def scope(user_id)
    return base if admin? && user_id.blank?

    person = admin? ? @account.users.find(user_id) : @user
    extension = @settings.agent_for(person.id)&.dig('extension')
    mine = base.external.where(user_id: person.id)
    extension ? mine.or(base.internal.where(to_number: extension)).or(base.internal.where(from_number: extension)) : mine
  end

  def filter(calls, kind)
    case kind
    when 'out' then calls.where(direction: :outbound).or(calls.where(direction: :internal, from_number: own_extensions))
    when 'in' then calls.where(direction: :inbound).or(calls.where(direction: :internal).where.not(from_number: own_extensions))
    when 'missed' then calls.where(status: NOT_ANSWERED)
    else calls
    end
  end

  # ramal de quem está sendo visto (a direção das internas é pelo ramal de quem fez); o administrador vendo todos vê as
  # internas pelo lado de quem ligou ("Ana → Carlos")
  def own_extensions
    @own_extensions ||= if @viewed
                          [@settings.agent_for(@viewed.id)&.dig('extension')].compact.presence || ['-']
                        else
                          @settings.enabled_agents.values.pluck('extension')
                        end
  end

  def row(call)
    outgoing = outgoing?(call)
    number = outgoing ? call.to_number : call.from_number
    {
      id: call.id, direction: outgoing ? 'out' : 'in', internal: call.internal?, status: call.status, number: number,
      name: name_for(call, number), thumbnail: thumbnail_for(call, number), contact_id: call.contact_id,
      started_at: call.started_at, talk_seconds: call.talk_seconds, answered: call.answered?, agent: agent_for(call),
      mine: call.user_id == @user.id
    }
  end

  def outgoing?(call)
    call.outbound? || (call.internal? && own_extensions.include?(call.from_number))
  end

  # a interna vista pelo administrador em "Todos" mostra quem ligou para quem ("Ana → Carlos")
  def name_for(call, number)
    return call.contact&.name unless call.internal?

    return person_name(number) if @viewed

    "#{person_name(call.from_number)} → #{person_name(number)}"
  end

  def person_name(extension)
    colleague(extension)&.name || extension
  end

  def thumbnail_for(call, number)
    call.internal? ? colleague(number)&.avatar_url : call.contact&.avatar_url
  end

  def agent_for(call)
    admin? && !call.internal? ? call.user&.name : nil
  end

  def colleague(extension)
    user_id = @settings.user_id_for_extension(extension)
    @colleagues ||= {}
    @colleagues[user_id] ||= user_id && @account.users.find_by(id: user_id)
  end

  def agents
    ids = @settings.enabled_agents.keys
    @account.users.where(id: ids).order(:name).map { |user| { id: user.id, name: user.name } }
  end
end
