require 'rails_helper'

# a lista rápida (Outsider::ConversationList) tem de dar a mesma resposta da original, com poucas consultas
RSpec.describe 'Lista de conversas', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:headers) { admin.create_new_auth_token }

  def conversation(count, assignee: nil)
    contact = create(:contact, :with_avatar, account: account)
    item = create(:conversation, account: account, inbox: inbox, contact: contact, assignee: assignee, agent_last_seen_at: 2.hours.ago)
    message = ->(type, sender, time) { create(:message, account: account, conversation: item, sender: sender, message_type: type, created_at: time) }
    count.times { |n| message.call(:incoming, contact, (count - n).minutes.ago) }
    message.call(:outgoing, admin, 30.seconds.ago)
    message.call(:activity, nil, 5.seconds.ago)
  end

  def list(params = {})
    get "/api/v1/accounts/#{account.id}/conversations", params: { assignee_type: 'all', status: 'open' }.merge(params), headers: headers
    expect(response).to have_http_status(:success)
    response.parsed_body
  end

  def queries(&)
    total = 0
    counter = ->(*, payload) { total += 1 unless payload[:name] == 'SCHEMA' || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
    total
  end

  it 'responde igual à lista original' do
    [0, 1, 3, 12].each { |count| conversation(count, assignee: count.odd? ? admin : nil) }
    fast = list

    allow(Outsider::ConversationList::Preloader).to receive(:new).and_return(instance_double(Outsider::ConversationList::Preloader, perform: nil))
    expect(fast).to eq(list)
    expect(fast.dig('data', 'payload').pluck('unread_count')).to contain_exactly(0, 1, 3, 10)
    newest = fast.dig('data', 'payload').map { |item| item.dig('last_non_activity_message', 'message_type') }
    expect(newest).not_to include(Message.message_types['activity'])
  end

  it 'não faz mais consultas quando a lista cresce' do
    2.times { conversation(2) }
    list
    few = queries { list }
    6.times { conversation(2) }
    expect(queries { list }).to be <= few + 2
  end

  it 'aguenta lista vazia e conversa sem mensagens' do
    expect(list.dig('data', 'payload')).to eq([])
    create(:conversation, account: account, inbox: inbox)
    expect(list.dig('data', 'payload').first).to include('unread_count' => 0, 'last_non_activity_message' => nil)
  end
end
