require 'rails_helper'

RSpec.describe Outsider::Teams::Presence do
  let(:account) { create(:account) }
  let(:link) { instance_double(Outsider::TeamsLink) }
  let(:client) { instance_double(Outsider::Teams::Graph::Client) }
  let(:a) { '11111111-1111-1111-1111-111111111111' }
  let(:b) { '22222222-2222-2222-2222-222222222222' }

  before do
    Redis::Alfred.with { |conn| conn.del(described_class.key(account, a), described_class.key(account, b)) }
    allow(Outsider::Teams::Graph::Client).to receive(:new).with(link).and_return(client)
  end

  it 'asks Microsoft only for the ids not cached yet' do
    allow(client).to receive(:post).with('/communications/getPresencesByUserId', { ids: [a, b] })
                                   .and_return('value' => [{ 'id' => a, 'availability' => 'Available', 'activity' => 'Available' },
                                                           { 'id' => b, 'availability' => 'Busy', 'activity' => 'InACall' }])
    first = described_class.fetch(account, link, [a, b])
    expect(first.map { |item| item['availability'] }).to eq(%w[Available Busy])

    second = described_class.fetch(account, link, [a, b])
    expect(second).to contain_exactly(include('id' => a, 'availability' => 'Available'), include('id' => b, 'activity' => 'InACall'))
    expect(client).to have_received(:post).once
  end
end
