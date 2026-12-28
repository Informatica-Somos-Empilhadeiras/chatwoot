# OUTSIDER: busca de uma vez tudo o que a lista mostra de cada conversa (ver conversation_list.rb).
class Outsider::ConversationList::Preloader
  # o mesmo teto do Conversation#unread_incoming_messages
  UNREAD_LIMIT = 10

  # Uma busca por tipo de mensagem casa com o índice (conversa, conta, tipo, data) do Chatwoot:
  # o banco vai direto na mais nova de cada tipo, tenha a conversa 10 ou 10 mil mensagens.
  NEWEST_SQL = <<~SQL.squish.freeze
    SELECT conversations.id AS conversation_id, types.message_type, newest.id, newest.created_at
    FROM conversations
    CROSS JOIN unnest(ARRAY[:types]) AS types(message_type)
    CROSS JOIN LATERAL (
      SELECT messages.id, messages.created_at
      FROM messages
      WHERE messages.conversation_id = conversations.id
        AND messages.account_id = :account_id
        AND messages.message_type = types.message_type
      ORDER BY messages.created_at DESC
      LIMIT 1
    ) newest
    WHERE conversations.id IN (:ids)
  SQL

  UNREAD_SQL = <<~SQL.squish.freeze
    SELECT conversations.id, unread.total
    FROM conversations
    CROSS JOIN LATERAL (
      SELECT count(*) AS total
      FROM (
        SELECT 1
        FROM messages
        WHERE messages.conversation_id = conversations.id
          AND messages.account_id = :account_id
          AND messages.message_type = :incoming
          AND messages.created_at > COALESCE(conversations.agent_last_seen_at, '-infinity'::timestamp)
        LIMIT :limit
      ) capped
    ) unread
    WHERE conversations.id IN (:ids)
  SQL

  def initialize(conversations, account)
    @conversations = conversations.to_a
    @account = account
  end

  def perform
    return if @conversations.empty?

    link_known_records
    newest = newest_messages
    unread = unread_counts
    @conversations.each do |conversation|
      conversation.extend(Outsider::ConversationList::LoadedConversation)
      conversation.outsider_list_data(newest[conversation.id] || {}, unread[conversation.id].to_i)
    end
  end

  private

  # a conta é uma só e os contatos já vieram: sem isso cada um consultava a conta de novo
  def link_known_records
    preload(@conversations, inbox: :channel)
    contacts.each_value { |contact| link(contact, :account, @account) }
    @conversations.each { |conversation| link(conversation, :account, @account) }
  end

  def newest_messages
    ids = newest_ids
    messages = Message.unscoped.where(id: ids.values.flat_map(&:values).uniq).index_by(&:id)
    prepare(messages.values)
    ids.transform_values { |kinds| kinds.transform_values { |id| messages[id] } }
  end

  # {conversa => {any:, non_activity:, incoming:}}, com o id da mais nova de cada recorte
  def newest_ids
    incoming, activity = Message.message_types.values_at('incoming', 'activity')
    rows(NEWEST_SQL, types: Message.message_types.values).group_by { |row| row['conversation_id'] }.transform_values do |found|
      {
        any: newest_of(found),
        non_activity: newest_of(found.reject { |row| row['message_type'] == activity }),
        incoming: newest_of(found.select { |row| row['message_type'] == incoming })
      }.compact
    end
  end

  def newest_of(found)
    found.max_by { |row| [row['created_at'], row['id']] }&.fetch('id')
  end

  def unread_counts
    rows(UNREAD_SQL, incoming: Message.message_types['incoming'], limit: UNREAD_LIMIT).to_h { |row| [row['id'], row['total']] }
  end

  def rows(sql, **binds)
    query = ActiveRecord::Base.sanitize_sql([sql, { ids: @conversations.map(&:id), account_id: @account.id, **binds }])
    ActiveRecord::Base.connection.select_all(query, 'Outsider::ConversationList')
  end

  def prepare(messages)
    by_id = @conversations.index_by(&:id)
    messages.each do |message|
      conversation = by_id[message.conversation_id]
      link(message, :conversation, conversation)
      link(message, :inbox, conversation.inbox)
      link(message, :account, @account)
      known = known_sender(message)
      link(message, :sender, known) if known
    end
    preload(messages, attachments: { file_attachment: :blob })
    preload(messages, :sender)
    prepare_people(messages)
  end

  # quem mandou costuma ser o próprio contato ou o responsável, que já vieram com a lista
  def known_sender(message)
    case message.sender_type
    when 'Contact' then contacts[message.sender_id]
    when 'User' then assignees[message.sender_id]
    end
  end

  def prepare_people(messages)
    senders = messages.filter_map(&:sender).uniq
    preload(senders.select { |sender| sender.respond_to?(:avatar_attachment) }, avatar_attachment: :blob)
    senders.grep(Contact).each { |contact| link(contact, :account, @account) }
    users = (senders.grep(User) + assignees.values).uniq
    preload(users, :account_users)
    users.flat_map { |user| user.account_users.to_a }.each do |membership|
      link(membership, :account, @account) if membership.account_id == @account.id
    end
  end

  def contacts
    @contacts ||= @conversations.filter_map(&:contact).index_by(&:id)
  end

  def assignees
    @assignees ||= @conversations.filter_map(&:assignee).index_by(&:id)
  end

  def link(record, name, target)
    association = record.association(name)
    association.target = target unless association.loaded?
  end

  def preload(records, associations)
    return if records.empty?

    ActiveRecord::Associations::Preloader.new(records: records, associations: associations).call
  end
end
