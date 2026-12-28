# OUTSIDER: posto só nas conversas de uma página da lista (extend), que já chegam com as últimas
# mensagens e a contagem de não lidas.
module Outsider::ConversationList::LoadedConversation
  def outsider_list_data(newest, unread)
    real = method(:messages).super_method
    @outsider_messages = Outsider::ConversationList::LoadedMessages.new(-> { real.call }, account_id, newest)
    @outsider_unread = Array.new(unread)
  end

  def messages(*)
    @outsider_messages || super
  end

  # a tela só conta quantas são
  def unread_incoming_messages
    @outsider_unread || super
  end
end
