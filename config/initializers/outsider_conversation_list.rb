# OUTSIDER: listas de conversas com poucas consultas (ver app/services/outsider/conversation_list.rb)
Rails.application.config.to_prepare do
  [
    Api::V1::Accounts::ConversationsController,
    Api::V1::Accounts::Contacts::ConversationsController,
    Api::V1::Accounts::Outsider::ConversationSearchesController
  ].each { |controller| controller.prepend(Outsider::ConversationList) unless controller < Outsider::ConversationList }
end
