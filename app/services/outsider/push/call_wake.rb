# OUTSIDER (técnicos): os avisos da ligação que acorda o celular (Outsider::Voice::Wake), no formato que o
# public/outsider-push-sw.js entende.
#   ring: "Carlos Souza" / "Ligação de voz · ramal 201 · Vendas SP", foto, Atender e Recusar; toca e vibra de novo a
#         cada poucos segundos até atender, recusar ou a ligação acabar (o service worker repete)
#   stop: tira o aviso (atendida, recusada ou acabada) e deixa no lugar um aviso quieto, sem som ("Ligação atendida"):
#         o Safari do iPhone corta o push de quem recebe aviso sem mostrar nada (3 vezes); o service worker apaga esse
#         aviso quieto sozinho quando o app está aberto na frente
#   missed: tira o aviso e mostra "Ligação perdida · Carlos Souza", com "Ligar de volta"
# OUTSIDER (push no celular): ligação de cliente mostra o contato ("Maria Souza" / "Ligação de cliente · (62) 9...")
# e o teste ("Testar ligação com o app fechado") mostra "Teste de ligação". O que o serviço de push respondeu para
# cada aparelho vai para o Outsider::Voice::WakeLog.
class Outsider::Push::CallWake
  RING_TTL = 40

  def initialize(account, linkedid, target)
    @account = account
    @linkedid = linkedid
    @target = target
    @settings = Outsider::Voice::Settings.new(account)
    @wake = Outsider::Voice::Wake.new(@settings)
    @entry = @wake.entry(linkedid, target)
  end

  def deliver(kind)
    return 0 unless @entry && user

    case kind
    when 'ring' then deliver_ring
    when 'stop' then sender.deliver(stop(ended_text), ttl: RING_TTL)
    when 'declined' then sender.deliver(stop('Ligação recusada'), ttl: RING_TTL)
    when 'missed' then deliver_missed
    else 0
    end
  end

  private

  def user
    @user ||= @account.users.find_by(id: @entry['user_id'])
  end

  def sender
    Outsider::Push::Sender.new(user)
  end

  # para cada aparelho: o nome dele ("Chrome · Android") e o que o serviço de push respondeu
  def deliver_ring
    labels = Outsider::PushSetting.for(user, @account).devices || {}
    results = sender.report(ring, ttl: RING_TTL).map do |result|
      label = labels.dig(Outsider::PushSetting.device_key(result[:endpoint]), 'label')
      { 'label' => label || 'Navegador', 'ok' => result[:ok], 'error' => result[:error] }
    end
    @wake.log.record(@linkedid, @target, devices: results, sent_at: Time.current.to_i)
    results.count { |result| result['ok'] }
  end

  def caller_id
    @caller_id ||= @settings.user_id_for_extension(@entry['caller'])
  end

  def caller_user
    @caller_user ||= caller_id && @account.users.find_by(id: caller_id)
  end

  def call
    return @call if defined?(@call)

    @call = @entry['customer'] ? Outsider::Voice::Call.find_by(account_id: @account.id, linkedid: @linkedid) : nil
  end

  def caller_name
    return 'Teste de ligação' if @entry['test']
    return customer_name if call

    caller_user&.name.presence || @entry['caller'].presence || 'Ligação'
  end

  def customer_name
    call.contact&.name.presence || Outsider::Voice::PhoneNumber.pretty(call.from_number).presence || 'Cliente'
  end

  # nome, foto e código de quem liga (Outsider::Push::Face)
  def caller_face
    face = Outsider::Push::Face.of(call ? call.contact : caller_user, @account)
    face.merge(person: caller_name, photo: Outsider::Push.absolute(face[:photo]))
  end

  # ramal 201 · Vendas SP; cliente: o número quando o contato tem nome
  def caller_details
    return customer_details if call

    parts = []
    parts << "ramal #{@entry['caller']}" if caller_user
    parts << @settings.branch_for(caller_id)&.dig('name') if caller_id
    parts.compact.join(' · ')
  end

  def customer_details
    call.contact&.name.present? ? Outsider::Voice::PhoneNumber.pretty(call.from_number) : ''
  end

  def url(tab = nil)
    return "#{Outsider::Push.site}#{@entry['path']}" if @entry['test'] && @entry['path'].present?

    "#{Outsider::Push.site}/app/accounts/#{@account.id}/meu-telefone#{tab ? "/#{tab}" : ''}"
  end

  def ring_body
    return 'Se tocou com o app fechado, está funcionando. Toque em Atender ou Recusar.' if @entry['test']

    [call ? 'Ligação de cliente' : 'Ligação de voz', caller_details.presence].compact.join(' · ')
  end

  def ring
    {
      outsider: 1, kind: 'phone', call: 'wake', linkedid: @linkedid, target: @target, tag: 'outsider-call',
      title: caller_name, body: ring_body, details: caller_details, customer: call ? 1 : nil, test: @entry['test'] ? 1 : nil,
      icon: "#{Outsider::Push.site}#{Outsider::Push::ICONS['phone']}",
      badge: "#{Outsider::Push.site}#{Outsider::Push::BADGES['phone']}", url: url,
      token: Outsider::Voice::Wake.token(@account.id, @linkedid, @target, user.id),
      ring_seconds: Outsider::Voice::Wake::WAIT, sent_at: (Time.current.to_f * 1000).to_i,
      answer_label: 'Atender', decline_label: 'Recusar'
    }.merge(caller_face).compact
  end

  # quem atendeu: "Ligação atendida" (a própria pessoa, ou sem saber quem) ou "Atendida por Ana"; ninguém atendeu:
  # "Ligação não atendida"
  def ended_text
    return 'Ligação não atendida' unless @entry['answered']

    by = @entry['answered_by']
    name = by.present? && by != @entry['user_id'] ? @account.users.find_by(id: by)&.name : nil
    name.present? ? "Atendida por #{name}" : 'Ligação atendida'
  end

  def stop(ended)
    {
      outsider: 1, kind: 'phone', call: 'stop', linkedid: @linkedid, tag: 'outsider-call', ended_title: caller_name,
      ended_body: [ended, caller_details.presence].compact.join(' · '), url: url('recentes'),
      path: url('recentes').sub(Outsider::Push.site, ''), badge: "#{Outsider::Push.site}#{Outsider::Push::BADGES['phone']}",
      icon: "#{Outsider::Push.site}#{Outsider::Push::ICONS['phone']}"
    }.merge(caller_face).compact
  end

  # um push só (o navegador pede um aviso visível por push): tira o toque e mostra "Ligação perdida"
  def deliver_missed
    return sender.deliver(stop('Ligação não atendida'), ttl: RING_TTL) unless Outsider::PushSetting.wants?(user, @account, 'calls_missed')

    time = Time.current.in_time_zone(@settings.time_zone).strftime('%H:%M')
    body = [caller_details.presence, "às #{time}"].compact.join(' · ')
    missed = Outsider::Push.payload(
      kind: 'phone', title: "Ligação perdida · #{caller_name}", body: body, url: url('recentes'),
      tag: "call-wake-#{@linkedid}", **caller_face,
      open_label: 'Abrir', call_label: 'Ligar de volta', number: @entry['caller']
    )
    sender.deliver(missed.merge(call: 'stop', linkedid: @linkedid))
  end
end
