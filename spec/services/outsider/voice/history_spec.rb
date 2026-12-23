require 'rails_helper'

# OUTSIDER (app Somos Chat): histórico da aba Recentes do telefone
RSpec.describe Outsider::Voice::History do
  let(:account) { create(:account) }
  let(:carlos) { create(:user, account: account, role: :agent) }
  let(:ana) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:settings) { Outsider::Voice::Settings.new(account) }
  let(:contact) { create(:contact, account: account, name: 'Transportes Silva', phone_number: '+5562999998888') }

  def call(attrs)
    @seq = (@seq || 0) + 1
    Outsider::Voice::Call.create!({ account_id: account.id, linkedid: "H#{@seq}", started_at: @seq.minutes.ago }.merge(attrs))
  end

  def history_for(user)
    described_class.new(account.account_users.find_by(user: user), settings)
  end

  before do
    settings.update(
      'enabled' => true, 'numbers' => [{ 'number' => '6232345678', 'state' => 'GO' }],
      'agents' => { carlos.id.to_s => { 'extension' => '201', 'state' => 'GO', 'enabled' => true },
                    ana.id.to_s => { 'extension' => '202', 'state' => 'GO', 'enabled' => true } }
    )
    call(direction: :outbound, status: :answered, from_number: '201', to_number: '62999998888', user_id: carlos.id,
         contact_id: contact.id, talk_seconds: 60)
    call(direction: :inbound, status: :missed, from_number: '62999998888', to_number: '6232345678', user_id: carlos.id)
    call(direction: :internal, status: :answered, from_number: '202', to_number: '201')
    call(direction: :outbound, status: :answered, from_number: '202', to_number: '62999990000', user_id: ana.id)
  end

  it 'shows a consultant only their own calls, ignoring the agent filter' do
    rows = history_for(carlos).rows(kind: 'all', user_id: ana.id)
    expect(rows[:admin]).to be(false)
    expect(rows[:agents]).to eq([])
    expect(rows[:calls].size).to eq(3)
    expect(rows[:calls].pluck(:number)).not_to include('62999990000')
    expect(rows[:calls].first).to include(direction: 'out', name: 'Transportes Silva', agent: nil)
    expect(rows[:calls].find { |row| row[:internal] }).to include(direction: 'in', number: '202', name: ana.name)
  end

  it 'filters made, received and not answered calls' do
    history = history_for(carlos)
    expect(history.rows(kind: 'out')[:calls].size).to eq(1)
    expect(history.rows(kind: 'in')[:calls].size).to eq(2)
    expect(history.rows(kind: 'missed')[:calls].pluck(:status)).to eq(['missed'])
    expect(history.missed_count).to eq(1)
  end

  it 'shows everyone to an administrator, with who took each call and the agent filter' do
    history = history_for(admin)
    all = history.rows(kind: 'all')
    expect(all[:admin]).to be(true)
    expect(all[:calls].size).to eq(4)
    expect(all[:agents].pluck(:id)).to contain_exactly(carlos.id, ana.id)
    expect(all[:calls].find { |row| row[:internal] }[:name]).to eq("#{ana.name} → #{carlos.name}")
    expect(all[:calls].last[:agent]).to eq(ana.name)
    expect(history.rows(kind: 'all', user_id: ana.id)[:calls].size).to eq(2)
  end
end
