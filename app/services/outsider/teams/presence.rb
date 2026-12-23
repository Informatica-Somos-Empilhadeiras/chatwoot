# OUTSIDER: presença do Teams (Disponível, Ocupado, Ausente...) guardada no Redis por TTL segundos para a conta
# inteira. Com vários agentes na tela, só a primeira pergunta de cada janela vai à Microsoft (cada ida leva ~0,5 s);
# as outras respondem do Redis em poucos milissegundos.
module Outsider::Teams::Presence
  TTL = 40

  module_function

  def fetch(account, link, ids)
    keys = ids.map { |id| key(account, id) }
    cached = Redis::Alfred.with { |conn| conn.mget(*keys) }
    found = ids.zip(cached).filter_map { |id, raw| raw && JSON.parse(raw).merge('id' => id) }
    missing = ids.zip(cached).filter_map { |id, raw| id if raw.nil? }
    return found if missing.empty?

    found + ask_microsoft(account, link, missing)
  end

  def ask_microsoft(account, link, ids)
    data = ::Outsider::Teams::Graph::Client.new(link).post('/communications/getPresencesByUserId', { ids: ids })
    Array(data['value']).map do |item|
      fresh = item.slice('id', 'availability', 'activity')
      Redis::Alfred.setex(key(account, fresh['id']), fresh.except('id').to_json, TTL)
      fresh
    end
  end

  def key(account, id)
    "outsider:teams:presence:#{account.id}:#{id}"
  end
end
