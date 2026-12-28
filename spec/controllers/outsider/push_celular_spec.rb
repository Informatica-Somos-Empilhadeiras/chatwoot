require 'rails_helper'

# OUTSIDER (push no celular): ligação de cliente que acorda o celular, o caminho de cada aviso (WakeLog), o teste da
# ligação com o app fechado e a ativação que falhou
RSpec.describe 'Outsider push no celular', type: :request do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Admin') }
  let(:ana) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:bruno) { create(:user, account: account, role: :agent, name: 'Bruno') }
  let(:token) { 'a' * 40 }
  let(:headers) { { 'X-Voice-Token' => token } }
  let(:base) { "/outsider/voice/central/#{account.id}" }
  let(:push_url) { "/api/v1/accounts/#{account.id}/outsider/push" }
  let(:settings) { Outsider::Voice::Settings.new(account) }
  let(:sent) { [] }

  around do |example|
    ClimateControl.modify(OUTSIDER_VOICE_TOKEN: token, FRONTEND_URL: 'https://chat.exemplo.com.br', OUTSIDER_PUSH: 'on') do
      example.run
    end
  end

  before do
    allow(VapidService).to receive_messages(public_key: 'BPublic', private_key: 'private')
    allow(WebPush).to receive(:payload_send) { |args| sent << args.merge(payload: JSON.parse(args[:message])) }
    settings.update('enabled' => true, 'ws_url' => 'wss://voip.exemplo.com.br/ws',
                    'numbers' => [{ 'number' => '6232345678', 'state' => 'GO' }],
                    'agents' => { ana.id.to_s => { 'extension' => '201', 'state' => 'GO', 'enabled' => true },
                                  bruno.id.to_s => { 'extension' => '202', 'state' => 'GO', 'enabled' => true } })
    create(:contact, account: account, name: 'Marcos Pereira', phone_number: '+5562999998888')
  end

  def device_for(user, number = 1)
    user.notification_subscriptions.create!(
      subscription_type: 'browser_push', identifier: "https://push.example/#{user.id}/#{number}",
      subscription_attributes: { 'endpoint' => "https://push.example/#{user.id}/#{number}", 'p256dh' => 'p', 'auth' => 'a' }
    )
  end

  def customer_call(linkedid)
    Outsider::Voice::Router.new(settings).inbound(linkedid: linkedid, did: '6232345678', from: '62999998888')
  end

  def wake(linkedid, target, online: 0)
    post "#{base}/wake", params: { linkedid: linkedid, extension: '62999998888', target: target, online: online }, headers: headers
    response.body
  end

  def wake_jobs
    enqueued_jobs.select { |job| job['job_class'] == 'Outsider::Voice::WakeJob' }.map { |job| job['arguments'].last }
  end

  def log_of(linkedid, target)
    Outsider::Voice::WakeLog.new(account.id).find(linkedid, target)
  end

  describe 'ligação de cliente' do
    it 'acorda o celular com o contato no aviso e manda um push só para as etapas da mesma ligação' do
      device_for(ana)
      customer_call('C1')

      expect(wake('C1', '201')).to eq(Outsider::Voice::Wake::WAIT.to_s)
      expect(wake('C1', '201')).to eq(Outsider::Voice::Wake::WAIT.to_s)
      expect(wake_jobs).to eq(['ring'])

      perform_enqueued_jobs(only: Outsider::Voice::WakeJob)
      expect(sent.last[:payload]).to include('call' => 'wake', 'linkedid' => 'C1', 'title' => 'Marcos Pereira',
                                             'body' => 'Ligação de cliente · (62) 99999-8888')
      expect(log_of('C1', '201')).to include('customer' => true, 'user_id' => ana.id,
                                             'devices' => [{ 'label' => 'Navegador', 'ok' => true, 'error' => nil }])
    end

    it 'não acorda quem não tem push e toca na hora quem está com o telefone na frente' do
      customer_call('C2')
      expect(wake('C2', '202')).to eq('0')

      device_for(bruno)
      post push_url.sub('/push', '/voice/front'), params: { client: 'pc', front: 1, mobile: 0 }, headers: bruno.create_new_auth_token, as: :json
      expect(wake('C2', '202', online: 1)).to eq('0')
      expect(wake_jobs).to be_empty
    end

    it 'quem recusou no aviso não toca de novo nas próximas etapas da mesma ligação' do
      device_for(ana)
      customer_call('C3')
      wake('C3', '201')
      post '/outsider/push/call', params: { token: Outsider::Voice::Wake.token(account.id, 'C3', '201', ana.id), call_action: 'decline' }
      expect(response).to have_http_status(:no_content)

      expect(wake('C3', '201')).to eq('decline')
      expect(wake_jobs).to eq(%w[ring declined])
    end

    it 'atendida por outra pessoa: o toque sai do celular dizendo quem atendeu' do
      device_for(ana)
      customer_call('C4')
      wake('C4', '201')
      post "#{base}/answered", params: { linkedid: 'C4', endpoint: '202' }, headers: headers
      expect(wake_jobs).to eq(%w[ring stop])

      perform_enqueued_jobs(only: Outsider::Voice::WakeJob)
      expect(sent.last[:payload]).to include('call' => 'stop', 'linkedid' => 'C4', 'ended_title' => 'Marcos Pereira',
                                             'ended_body' => 'Atendida por Bruno · (62) 99999-8888',
                                             'person' => 'Marcos Pereira', 'person_id' => a_string_starting_with('contact:'))
      expect(log_of('C4', '201')).to include('outcome' => 'answered_elsewhere')
    end

    it 'ninguém atendeu: "Ligação perdida" tira o toque de quem recebe; os outros acordados só param de tocar' do
      device_for(ana)
      device_for(bruno)
      Outsider::PushSetting.for(ana, account).update!(prefs: { 'calls_missed' => false })
      customer_call('C5')
      wake('C5', '201')
      wake('C5', '202')

      post "#{base}/hangup", params: { linkedid: 'C5', dialstatus: 'NOANSWER', cause: '16' }, headers: headers
      # Bruno recebe "Ligação perdida" (com o stop dentro); Ana, que desligou esse aviso, só o stop
      expect(wake_jobs).to eq(%w[ring ring stop])
      expect(enqueued_jobs.find { |job| job['arguments'].last == 'stop' }['arguments'][2]).to eq('201')

      perform_enqueued_jobs(only: Outsider::Push::DeliverJob)
      missed = sent.find { |item| item[:payload]['title'] == 'Ligação perdida · Marcos Pereira' }
      expect(missed[:endpoint]).to include("/#{bruno.id}/")
      expect(missed[:payload]).to include('call' => 'stop', 'linkedid' => 'C5')
      expect(log_of('C5', '202')).to include('outcome' => 'missed')
    end

    it 'o celular confirma que o aviso chegou; depois do fim, ouve que a ligação acabou' do
      device_for(ana)
      customer_call('C6')
      wake('C6', '201')
      push_token = Outsider::Voice::Wake.token(account.id, 'C6', '201', ana.id)

      post '/outsider/push/call', params: { token: push_token, call_action: 'received' }
      expect(response).to have_http_status(:no_content)
      expect(log_of('C6', '201')['received_at']).to be_present
      expect(post("#{base}/wake_status", params: { linkedid: 'C6', target: '201' }, headers: headers) && response.body).to eq('wait')

      post "#{base}/hangup", params: { linkedid: 'C6', dialstatus: 'NOANSWER', cause: '16' }, headers: headers
      post '/outsider/push/call', params: { token: push_token, call_action: 'received' }
      expect(response).to have_http_status(:gone)
    end
  end

  describe 'Testar ligação com o app fechado' do
    it 'pede para ativar este aparelho antes quando a pessoa não tem nenhum' do
      post "#{push_url}/call_test", headers: ana.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'manda o aviso de mentira depois de alguns segundos e mostra se chegou e o que a pessoa tocou' do
      device_for(ana)
      post "#{push_url}/call_test", params: { path: "/app/accounts/#{account.id}/meu-telefone/perfil" },
                                    headers: ana.create_new_auth_token, as: :json
      id = response.parsed_body['id']
      expect(response.parsed_body['delay']).to eq(Outsider::Voice::Wake::TEST_DELAY)
      expect(enqueued_jobs.last['scheduled_at']).to be_present

      perform_enqueued_jobs(only: Outsider::Voice::WakeJob)
      payload = sent.last[:payload]
      expect(payload).to include('call' => 'wake', 'title' => 'Teste de ligação', 'test' => 1,
                                 'url' => "https://chat.exemplo.com.br/app/accounts/#{account.id}/meu-telefone/perfil")

      post '/outsider/push/call', params: { token: payload['token'], call_action: 'received' }
      post '/outsider/push/call', params: { token: payload['token'], call_action: 'decline' }
      expect(wake_jobs).not_to include('declined')

      get "#{push_url}/call_test/#{id}", headers: ana.create_new_auth_token, as: :json
      expect(response.parsed_body).to include('action' => 'decline', 'devices' => [{ 'label' => 'Navegador', 'ok' => true, 'error' => nil }])
      expect(response.parsed_body['received_at']).to be_present

      get "#{push_url}/call_test/#{id}", headers: bruno.create_new_auth_token, as: :json
      expect(response).to have_http_status(:not_found)
    end

    it 'volta para Minhas notificações quando a tela pedida não é desta conta' do
      device_for(ana)
      post "#{push_url}/call_test", params: { path: 'https://outro.site/app' }, headers: ana.create_new_auth_token, as: :json
      perform_enqueued_jobs(only: Outsider::Voice::WakeJob)
      expect(sent.last[:payload]['url']).to eq("https://chat.exemplo.com.br/app/accounts/#{account.id}/settings/outsider/notifications")
    end
  end

  describe 'ativação que falhou e os últimos avisos' do
    it 'aparece para o administrador com o motivo e some quando o aparelho ativa' do
      post "#{push_url}/problem", params: { step: 'subscribe', detail: 'AbortError: push service error', label: 'Chrome · Android' },
                                  headers: ana.create_new_auth_token, as: :json
      expect(response).to have_http_status(:no_content)

      get push_url, headers: admin.create_new_auth_token, as: :json
      row = response.parsed_body['team'].find { |person| person['id'] == ana.id }
      expect(row).to include('status' => 'failed')
      expect(row['problem']).to include('step' => 'subscribe', 'detail' => 'AbortError: push service error', 'label' => 'Chrome · Android')

      post "#{push_url}/devices", params: { endpoint: 'https://push.example/x', p256dh: 'p', auth: 'a', label: 'Chrome · Android' },
                                  headers: ana.create_new_auth_token, as: :json
      get push_url, headers: admin.create_new_auth_token, as: :json
      row = response.parsed_body['team'].find { |person| person['id'] == ana.id }
      expect(row).to include('status' => 'active', 'problem' => nil)
    end

    it 'mostra o caminho dos avisos de ligação só para administradores' do
      device_for(ana)
      customer_call('C9')
      wake('C9', '201')

      get "#{push_url}/wake_log", headers: ana.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)

      get "#{push_url}/wake_log", headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body.first).to include('linkedid' => 'C9', 'target' => '201', 'name' => 'Ana', 'customer' => true)
    end
  end
end
