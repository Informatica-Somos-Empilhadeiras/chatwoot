require 'rails_helper'

RSpec.describe 'Outsider aviso novo (push)', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Admin') }
  let(:ana) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:bruno) { create(:user, account: account, role: :agent, name: 'Bruno') }
  let(:inbox) { create(:inbox, account: account, name: 'WhatsApp Vendas SP') }
  let(:contact) { create(:contact, account: account, name: 'Marcos Pereira') }
  let(:sent) { [] }

  around do |example|
    ClimateControl.modify(FRONTEND_URL: 'https://chat.exemplo.com.br', OUTSIDER_PUSH: 'on') { example.run }
  end

  before do
    allow(VapidService).to receive_messages(public_key: 'BPublic', private_key: 'private')
    allow(WebPush).to receive(:payload_send) { |args| sent << args.merge(payload: JSON.parse(args[:message])) }
    [ana, bruno].each { |user| create(:inbox_member, user: user, inbox: inbox) }
  end

  def device_for(user, number = 1)
    user.notification_subscriptions.create!(
      subscription_type: 'browser_push', identifier: "https://push.example/#{user.id}/#{number}",
      subscription_attributes: { 'endpoint' => "https://push.example/#{user.id}/#{number}", 'p256dh' => 'p', 'auth' => 'a' }
    )
  end

  def conversation_with(assignee: nil, status: :open, person: contact)
    create(:conversation, account: account, inbox: inbox, contact: person, assignee: assignee, status: status)
  end

  def customer_message(conversation, content = 'Bom dia! Vocês têm empilhadeira 2,5 t?', **attributes)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming,
                     sender: contact, content: content, **attributes)
  end

  it 'avisa todos da caixa quando a conversa não tem responsável e só o responsável depois' do
    device_for(ana)
    device_for(bruno)
    conversation = conversation_with

    Outsider::Push::CustomerMessage.new(customer_message(conversation)).perform
    expect(sent.pluck(:endpoint)).to contain_exactly(%r{/#{ana.id}/1}, %r{/#{bruno.id}/1})
    payload = sent.first[:payload]
    expect(payload).to include('outsider' => 1, 'title' => 'Marcos Pereira · WhatsApp Vendas SP',
                               'body' => 'Bom dia! Vocês têm empilhadeira 2,5 t?', 'tag' => "c-#{conversation.id}",
                               'path' => "/app/accounts/#{account.id}/conversations/#{conversation.display_id}")
    expect(Outsider::Push.read_data(payload['read'])).to include('c' => conversation.id)

    sent.clear
    conversation.update!(assignee: bruno)
    Outsider::Push::CustomerMessage.new(customer_message(conversation, 'Ainda está aí?')).perform
    expect(sent.pluck(:endpoint)).to contain_exactly(%r{/#{bruno.id}/1})
  end

  it 'respeita o que a pessoa desligou e não avisa nota, robô nem conversa silenciada' do
    device_for(ana)
    device_for(bruno)
    Outsider::PushSetting.for(bruno, account).update!(prefs: { 'wa_unassigned' => false })
    conversation = conversation_with

    Outsider::Push::CustomerMessage.new(customer_message(conversation)).perform
    expect(sent.pluck(:endpoint)).to contain_exactly(%r{/#{ana.id}/1})

    sent.clear
    Outsider::Push::CustomerMessage.new(customer_message(conversation, 'nota', private: true)).perform
    Outsider::Push::CustomerMessage.new(customer_message(conversation_with(status: :pending))).perform
    # silenciar bloqueia o contato (vale para as conversas dele)
    muted = conversation_with(person: create(:contact, account: account, name: 'Silenciado'))
    muted.mute!
    Outsider::Push::CustomerMessage.new(customer_message(muted)).perform
    expect(sent).to be_empty

    Outsider::PushSetting.for(ana, account).update!(prefs: { 'hide_content' => true })
    Outsider::Push::CustomerMessage.new(customer_message(conversation, 'segredo')).perform
    expect(sent.first[:payload]['body']).to eq('Nova mensagem de Marcos Pereira')
  end

  it 'manda o aviso pelo Sidekiq quando chega mensagem de cliente' do
    listeners = Rails.configuration.dispatcher.async_dispatcher.send(:local_registrations).map { |r| r.listener.class.name }
    expect(listeners.count('Outsider::PushListener')).to eq(1)

    message = customer_message(conversation_with)
    event = Events::Base.new('message.created', Time.zone.now, message: message)
    expect { Outsider::PushListener.instance.message_created(event) }
      .to have_enqueued_job(Outsider::Push::DeliverJob).with('customer', message.id)
  end

  it 'avisa do Teams: chat 1:1 e @menção sim, grupo sem menção não' do
    device_for(ana)
    link = Outsider::TeamsLink.create!(account: account, user: ana, ms_user_id: 'ms-ana', status: 'active')
    chat = link.threads.create!(kind: 'chat', chat_id: '19:a', chat_type: 'oneOnOne', title: 'Ricardo Mendes')
    group = link.threads.create!(kind: 'chat', chat_id: '19:g', chat_type: 'group', title: 'Vendas Sul')

    one = chat.messages.create!(sender_name: 'Ricardo Mendes', content: 'Segue o contrato', sent_at: Time.current)
    Outsider::Push::TeamsMessage.new(one).perform
    expect(sent.last[:payload]).to include('title' => 'Ricardo Mendes · Teams (chat)', 'body' => 'Segue o contrato',
                                           'path' => "/app/accounts/#{account.id}/teams/chats/#{chat.id}", 'kind' => 'teams')

    quiet = group.messages.create!(sender_name: 'Paula', content: 'Bom dia', sent_at: Time.current)
    expect(Outsider::Push::TeamsMessage.new(quiet).perform).to eq(0)

    called = group.messages.create!(sender_name: 'Paula', content: '@Ana fechado em 4%', mentions_me: true, sent_at: Time.current)
    Outsider::Push::TeamsMessage.new(called).perform
    expect(sent.last[:payload]).to include('title' => 'Paula · Teams › Vendas Sul', 'body' => 'Mencionou você: @Ana fechado em 4%')

    mine = chat.messages.create!(sender_name: 'Ana', content: 'ok', mine: true, sent_at: Time.current)
    expect(Outsider::Push::TeamsMessage.new(mine).perform).to eq(0)
  end

  it 'leva a foto, o código da pessoa e a origem, para o app mostrar quem mandou' do
    device_for(ana)
    ms_id = SecureRandom.uuid
    link = Outsider::TeamsLink.create!(account: account, user: ana, ms_user_id: 'ms-ana', status: 'active')
    chat = link.threads.create!(kind: 'chat', chat_id: '19:a', chat_type: 'oneOnOne', title: 'Ricardo Mendes')
    photos = Array.new(3) { |number| { 'kind' => 'image', 'name' => "#{number}.jpg" } }
    message = chat.messages.create!(sender_name: 'Ricardo Mendes', sender_ms_id: ms_id, content: '', attachments: photos,
                                    sent_at: Time.current)
    Outsider::Push::TeamsMessage.new(message).perform
    expect(sent.last[:payload]).to include('person' => 'Ricardo Mendes', 'person_id' => "teams:#{ms_id}", 'origin' => 'Teams',
                                           'body' => '📷 3 fotos',
                                           'photo' => a_string_starting_with('https://chat.exemplo.com.br/outsider/teams/photo?t='))

    contact.avatar.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png', content_type: 'image/png')
    Outsider::Push::CustomerMessage.new(customer_message(conversation_with(assignee: ana))).perform
    expect(sent.last[:payload]).to include('person_id' => "contact:#{contact.id}", 'origin' => 'WhatsApp Vendas SP',
                                           'photo' => a_string_matching(%r{\Ahttp.+/outsider/fotos/.+/avatar\.png\z}))
  end

  it 'usa a foto do Microsoft 365 do colega que não tem foto no Chatwoot' do
    ms_id = SecureRandom.uuid
    expect(Outsider::Push::Face.of(bruno, account)).to include(person_id: "user:#{bruno.id}", photo: nil)
    Outsider::TeamsLink.create!(account: account, user: bruno, ms_user_id: ms_id, status: 'active')
    expect(Outsider::Push::Face.of(bruno, account)[:photo]).to start_with('/outsider/teams/photo?t=')
  end

  it 'troca o push do Chatwoot no navegador pelo novo e marca como lida pelo botão do aviso' do
    device_for(ana)
    conversation = conversation_with(assignee: ana)
    notification = Notification.create!(notification_type: 'conversation_assignment', user: ana, account: account,
                                        primary_actor: conversation)
    sent.clear
    Notification::PushNotificationService.new(notification: notification).perform
    expect(sent).to be_empty

    Outsider::Push::ChatwootNotice.new(notification).perform
    expect(sent.last[:payload]['title']).to eq('Marcos Pereira · WhatsApp Vendas SP')

    token = sent.last[:payload]['read']
    post '/outsider/push/read', params: { token: token }, as: :json
    expect(response).to have_http_status(:no_content)
    expect(conversation.reload.agent_last_seen_at).to be_present
    expect(conversation.assignee_last_seen_at).to be_present

    post '/outsider/push/read', params: { token: 'falso' }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'guarda o aparelho, muda as escolhas e mostra a equipe só para o administrador' do
    url = "/api/v1/accounts/#{account.id}/outsider/push"
    get url, headers: ana.create_new_auth_token, as: :json
    expect(response.parsed_body['prefs']).to include('wa_assigned' => true, 'teams_groups' => false)
    expect(response.parsed_body['team']).to eq([])

    post "#{url}/devices", headers: ana.create_new_auth_token, as: :json,
                           params: { endpoint: 'https://push.example/ana-pc', p256dh: 'p', auth: 'a', label: 'Chrome · Windows' }
    expect(response.parsed_body['devices'].first).to include('label' => 'Chrome · Windows', 'tail' => 'https://push.example/ana-pc'.last(24))
    expect(ana.notification_subscriptions.browser_push.count).to eq(1)

    patch url, headers: ana.create_new_auth_token, as: :json, params: { prefs: { teams_groups: true, wa_groups: false } }
    expect(response.parsed_body['prefs']).to include('teams_groups' => true, 'wa_groups' => false, 'wa_assigned' => true)

    post "#{url}/permission", headers: bruno.create_new_auth_token, as: :json, params: { permission: 'denied' }
    post "#{url}/test", headers: ana.create_new_auth_token, as: :json
    expect(response.parsed_body['sent']).to eq(1)
    expect(sent.last[:payload]).to include('test' => true, 'title' => 'Ana · Teste')

    post "#{url}/remind/#{bruno.id}", headers: ana.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)

    get url, headers: admin.create_new_auth_token, as: :json
    team = response.parsed_body['team'].index_by { |row| row['name'] }
    expect(team['Ana']).to include('devices' => 1, 'status' => 'active')
    expect(team['Bruno']).to include('status' => 'blocked')
    expect(team['Admin']).to include('status' => 'never')

    post "#{url}/remind/#{admin.id}", headers: admin.create_new_auth_token, as: :json
    expect(Outsider::PushSetting.for(admin, account).reminded_at).to be_present
  end

  it 'responde pelo próprio aviso: a mensagem sai em nome da pessoa e a conversa fica lida' do
    device_for(ana)
    conversation = conversation_with(assignee: ana)
    Outsider::Push::CustomerMessage.new(customer_message(conversation)).perform
    payload = sent.last[:payload]
    expect(payload).to include('person' => 'Marcos Pereira', 'reply_placeholder' => 'Envie uma resposta rápida')
    expect(payload['icon']).to end_with('/outsider/push/whatsapp.png').or end_with('/outsider/push/chatwoot.png')

    # o token de "marcar como lida" não serve para responder
    post '/outsider/push/reply', params: { token: payload['read'], text: 'Oi' }, as: :json
    expect(response).to have_http_status(:unauthorized)

    post '/outsider/push/reply', params: { token: payload['reply'], text: 'Temos sim, já te mando a proposta' }, as: :json
    expect(response).to have_http_status(:created)
    reply = conversation.messages.outgoing.last
    expect(reply).to have_attributes(content: 'Temos sim, já te mando a proposta', sender: ana, private: false)
    expect(conversation.reload.assignee_last_seen_at).to be_present

    # quem saiu da caixa não responde mais
    InboxMember.where(user: ana, inbox: inbox).destroy_all
    post '/outsider/push/reply', params: { token: payload['reply'], text: 'Oi' }, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'responde no Teams pelo aviso (no canal, dentro da mesma publicação)' do
    device_for(ana)
    link = Outsider::TeamsLink.create!(account: account, user: ana, ms_user_id: 'ms-ana', status: 'active', display_name: 'Ana')
    channel = link.threads.create!(kind: 'channel', team_id: 'team-1', channel_id: '19:c', title: 'Vendas Sul')
    post_message = channel.messages.create!(sender_name: 'Paula', content: '@Ana pode ver?', mentions_me: true, graph_id: 'p1',
                                            sent_at: Time.current)
    Outsider::Push::TeamsMessage.new(post_message).perform
    token = sent.last[:payload]['reply']
    expect(sent.last[:payload]).to include('person' => 'Paula')

    expect do
      post '/outsider/push/reply', params: { token: token, text: 'Vejo agora' }, as: :json
    end.to have_enqueued_job(Outsider::Teams::Graph::SendJob)
    expect(response).to have_http_status(:created)
    expect(channel.messages.where(mine: true).last).to have_attributes(content: 'Vejo agora', reply_to_graph_id: 'p1',
                                                                       status: 'sending')
  end

  it 'avisa a ligação perdida para o dono do negócio, com "Ligar de volta"' do
    settings = Outsider::Voice::Settings.new(account)
    settings.update(
      'enabled' => true, 'numbers' => [{ 'number' => '6232345678', 'state' => 'GO' }],
      'agents' => { ana.id.to_s => { 'extension' => '201', 'state' => 'GO', 'enabled' => true },
                    bruno.id.to_s => { 'extension' => '202', 'state' => 'GO', 'enabled' => true } }
    )
    device_for(ana)
    device_for(bruno)
    contact.update!(phone_number: '+5562999998888')
    crm_opportunity(account, crm_unit(account), contact: contact, owner: ana)
    Outsider::Voice::Router.new(settings).inbound(linkedid: 'L9', did: '6232345678', from: '62999998888')

    expect do
      Outsider::Voice::CallEvents.new(settings).hangup(linkedid: 'L9', dialstatus: 'NOANSWER', cause: '16')
    end.to have_enqueued_job(Outsider::Push::DeliverJob).with('missed_call', Outsider::Voice::Call.last.id)

    perform_enqueued_jobs(only: Outsider::Push::DeliverJob)
    expect(sent.pluck(:endpoint)).to contain_exactly(%r{/#{ana.id}/1})
    expect(sent.last[:payload]).to include('kind' => 'phone', 'title' => 'Ligação perdida · Marcos Pereira',
                                           'call_label' => 'Ligar de volta', 'number' => '+5562999998888',
                                           'path' => "/app/accounts/#{account.id}/telefonia/calls")
    expect(sent.last[:payload]['body']).to start_with('(62) 99999-8888 · às ')

    # sem dono: os do estado; quem desligou "Ligação perdida" não recebe
    sent.clear
    Outsider::PushSetting.for(bruno, account).update!(prefs: { 'calls_missed' => false })
    call = Outsider::Voice::Call.last
    call.update!(opportunity: nil)
    Outsider::Push::MissedCall.new(call).perform
    expect(sent.pluck(:endpoint)).to contain_exactly(%r{/#{ana.id}/1})
  end
end
