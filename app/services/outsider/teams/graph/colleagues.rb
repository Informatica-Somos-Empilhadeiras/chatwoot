# OUTSIDER: "Nova conversa" na área Teams: procurar qualquer pessoa da empresa pelo nome (ou e-mail) e abrir o chat com
# ela, mesmo sem nenhuma mensagem trocada antes.
#   search: a lista da empresa vem da Microsoft (User.ReadBasic.All) e fica 1 hora no Redis, igual para todos da conta;
#     cada letra digitada só procura nessa cópia, sem ir à Microsoft. Sem acento e em qualquer ordem ("silva joao").
#   chat_with: devolve o chat que já existe aqui; senão pede à Microsoft (Chat.ReadWrite), que devolve o mesmo chat se as
#     duas pessoas já conversaram pelo Teams. Nesse caso as últimas mensagens entram em silêncio (Graph::History).
# Convidados de fora (#EXT#) não aparecem: a lista é da organização.
class Outsider::Teams::Graph::Colleagues
  class Unknown < StandardError; end

  PATH = '/users?$select=id,displayName,mail,userPrincipalName&$top=999'.freeze
  # sem as contas desativadas (quem já saiu da empresa); a Microsoft pode recusar este filtro, e aí vem a lista inteira
  ENABLED = '&$filter=accountEnabled%20eq%20true&$count=true'.freeze
  MAX_PAGES = 5
  MAX_RESULTS = 50
  TTL = 1.hour.to_i

  def initialize(link)
    @link = link
    @client = Outsider::Teams::Graph::Client.new(link)
  end

  # { people: [{ 'id', 'name', 'email' }], more: há mais do que cabe na resposta }
  def search(query)
    words = fold(query).split
    found = everyone.reject { |person| person['id'] == @link.ms_user_id }
                    .select { |person| words.all? { |word| haystack(person).include?(word) } }
    # quem tem o nome começando pelo que foi digitado vem primeiro
    found = found.partition { |person| fold(person['name']).start_with?(words.join(' ')) }.flatten if words.any?
    { people: found.first(MAX_RESULTS), more: found.size > MAX_RESULTS }
  end

  def chat_with(ms_id)
    existing(ms_id) || start(ms_id)
  end

  private

  def existing(ms_id)
    @link.threads.chats.where(chat_type: 'oneOnOne').where('members @> ?', [{ id: ms_id }].to_json).first
  end

  def start(ms_id)
    person = everyone.find { |item| item['id'] == ms_id && ms_id != @link.ms_user_id }
    raise Unknown if person.nil?

    chat = @client.post('/chats', { chatType: 'oneOnOne', members: [@link.ms_user_id, ms_id].map { |id| member(id) } })
    raise Outsider::Teams::Graph::Client::Error, 'no_chat' if chat['id'].blank?

    thread = save(chat['id'], person)
    Outsider::Teams::Graph::History.new(@link).chat(thread.chat_id)
    thread.reload
  end

  def member(ms_id)
    { '@odata.type' => '#microsoft.graph.aadUserConversationMember', 'roles' => ['owner'],
      'user@odata.bind' => "https://graph.microsoft.com/v1.0/users('#{ms_id}')" }
  end

  def save(chat_id, person)
    members = [{ 'id' => @link.ms_user_id, 'name' => @link.display_name }, person]
    @link.threads.find_by(chat_id: chat_id) ||
      @link.threads.create!(kind: 'chat', chat_id: chat_id, chat_type: 'oneOnOne', title: person['name'], members: members)
  rescue ActiveRecord::RecordNotUnique
    @link.threads.find_by!(chat_id: chat_id)
  end

  def everyone
    @everyone ||= cached || fetch.tap { |people| Redis::Alfred.setex(cache_key, people.to_json, TTL) if people.any? }
  end

  def cached
    saved = Redis::Alfred.get(cache_key)
    saved.present? ? JSON.parse(saved) : nil
  rescue JSON::ParserError
    nil
  end

  def cache_key
    "outsider_teams_colleagues:#{@link.account_id}:#{@link.ms_tenant_id}"
  end

  def fetch
    people = enabled_only.presence || pages(PATH)
    people = people.filter_map do |person|
      next if person['displayName'].blank? || person['userPrincipalName'].to_s.include?('#EXT#')

      { 'id' => person['id'], 'name' => person['displayName'].squish,
        'email' => person['mail'].presence || person['userPrincipalName'] }.compact
    end
    people.sort_by { |person| fold(person['name']) }
  end

  def enabled_only
    pages("#{PATH}#{ENABLED}", headers: { 'ConsistencyLevel' => 'eventual' })
  rescue Outsider::Teams::Graph::Client::Reconnect
    raise
  rescue Outsider::Teams::Graph::Client::Error => e
    raise unless e.status.to_i.in?([400, 403])

    []
  end

  def pages(path, headers: nil)
    people = []
    MAX_PAGES.times do
      data = @client.get(path, headers: headers)
      people.concat(Array(data['value']))
      path = data['@odata.nextLink']
      break if path.blank?
    end
    people
  end

  def haystack(person)
    fold("#{person['name']} #{person['email']}")
  end

  def fold(text)
    I18n.transliterate(text.to_s).downcase.squish
  end
end
