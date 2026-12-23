require 'rails_helper'

# OUTSIDER (app Android Somos Chat): o app recebe os mesmos avisos pelo Firebase
RSpec.describe Outsider::Push::Sender do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:fcm) { instance_double(FCM) }

  before do
    NotificationSubscription.create!(user: user, subscription_type: :browser_push, identifier: 'fcm:tok-123',
                                     subscription_attributes: { endpoint: 'fcm:tok-123', fcm_token: 'tok-123' })
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('FIREBASE_PROJECT_ID', nil).and_return('aplicativo-chat-somos')
    allow(GlobalConfigService).to receive(:load).with('FIREBASE_CREDENTIALS', nil).and_return('{}')
    allow(Outsider::Push::Fcm).to receive(:client).and_return(fcm)
  end

  it 'sends the payload to the app as the "p" data field' do
    allow(fcm).to receive(:send_v1).and_return({ status_code: 200, body: '{}' })
    result = described_class.new(user).report({ title: 'Oi' }, ttl: 60)
    expect(result).to eq([{ ok: true, endpoint: 'fcm:tok-123' }])
    expect(fcm).to have_received(:send_v1).with(token: 'tok-123', data: { p: '{"title":"Oi"}' },
                                                android: { priority: 'high', ttl: '60s' })
  end

  it 'drops the device when Firebase says the app is gone' do
    body = { error: { status: 'NOT_FOUND', details: [{ errorCode: 'UNREGISTERED' }] } }.to_json
    allow(fcm).to receive(:send_v1).and_return({ status_code: 404, body: body })
    result = described_class.new(user).report({ title: 'Oi' })
    expect(result.first).to include(ok: false, removed: true)
    expect(user.notification_subscriptions.count).to eq(0)
  end
end
