# OUTSIDER (visto no Teams): até quando cada participante leu um chat, para os ✓✓ das mensagens da pessoa. A Microsoft só
# conta a leitura de quem está com a conta conectada (viewpoint do próprio usuário), então a resposta vem de três lugares:
#   - colega que conectou o Teams aqui: perguntamos com a ligação dele (vale também o que ele leu no Teams oficial);
#   - colega que abriu o chat aqui no Chatwoot: a última leitura dele na área Teams;
#   - qualquer pessoa: se respondeu, leu tudo o que veio antes.
# Quem não conectou e não respondeu vai em unknown (não dá para saber). Canal não tem visto, nem no Teams.
# A resposta da Microsoft fica guardada KEEP segundos por colega, para várias telas abertas não repetirem a pergunta.
class Outsider::Teams::Graph::Seen
  KEEP = 15
  # num grupo grande com ninguém guardado ainda, para de perguntar depois disto; o resto vem na próxima atualização
  BUDGET = 5.seconds
  CHATS = '/me/chats?$top=50&$expand=lastMessagePreview&$orderby=lastMessagePreview/createdDateTime%20desc'.freeze

  def initialize(link, thread)
    @link = link
    @thread = thread
  end

  # { people: [{ id, name, photo, read_at }], unknown: [{ id, name }] }
  def call
    return { people: [], unknown: [] } unless @thread.kind == 'chat' && others.any?

    known, unknown = others.map { |member| row(member) }.partition { |person| person[:read_at] || person.delete(:connected) }
    { people: known.map { |person| person.except(:connected) }.sort_by { |person| person[:read_at].to_s }.reverse,
      unknown: unknown.map { |person| person.slice(:id, :name) } }
  end

  private

  def others
    @others ||= Array(@thread.members).select { |member| member['id'].present? && member['id'] != @link.ms_user_id }.uniq { |member| member['id'] }
  end

  def row(member)
    link = links[member['id']]
    times = [answers[member['id']], link && reads[link.id], link && asked(link)].compact
    { id: member['id'], name: member['name'], photo: Outsider::Teams::Graph::Json.photo(@link, member['id']),
      read_at: times.max&.iso8601(3), connected: link&.status == 'active' }
  end

  def links
    @links ||= Outsider::TeamsLink.where(account_id: @link.account_id, ms_user_id: others.pluck('id')).index_by(&:ms_user_id)
  end

  def answers
    @answers ||= @thread.messages.where(mine: false).where.not(sender_ms_id: nil).group(:sender_ms_id).maximum(:sent_at)
  end

  def reads
    @reads ||= Outsider::TeamsThread.where(link_id: links.values.map(&:id), chat_id: @thread.chat_id).pluck(:link_id, :last_read_at).to_h
  end

  # leitura do colega neste chat, segundo a Microsoft (nil se não deu para saber)
  def asked(link)
    return unless link.status == 'active'

    kept = Redis::Alfred.get(key(link))
    chats = kept ? JSON.parse(kept) : fetch(link)
    time = chats && chats[@thread.chat_id]
    time && Time.zone.parse(time)
  end

  def fetch(link)
    @started ||= Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return if Process.clock_gettime(Process::CLOCK_MONOTONIC) - @started > BUDGET

    data = Outsider::Teams::Graph::Client.new(link).get(CHATS)
    chats = Array(data['value']).to_h { |chat| [chat['id'], chat.dig('viewpoint', 'lastMessageReadDateTime')] }.compact
    Redis::Alfred.setex(key(link), chats.to_json, KEEP)
    chats
  rescue Outsider::Teams::Graph::Client::Error
    # sem acesso agora: não insiste a cada atualização
    Redis::Alfred.setex(key(link), '{}', 300)
    nil
  end

  def key(link) = "outsider:teams:seen:#{link.id}"
end
