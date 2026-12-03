# OUTSIDER (push no celular): o caminho de cada aviso de ligação (Outsider::Voice::Wake), para ver onde ele parou:
# quando saiu, o que o serviço de push (Google, Apple, Mozilla) respondeu para cada aparelho, quando o celular
# recebeu, o que a pessoa tocou e como a ligação acabou. Aparece para o administrador em Configurações > Minhas
# notificações (Últimos avisos de ligação) e responde o "Testar ligação com o app fechado".
# Redis: os últimos KEEP avisos da conta, por 7 dias.
class Outsider::Voice::WakeLog
  KEEP = 50
  TTL = 7.days.to_i

  def initialize(account_id)
    @account_id = account_id
  end

  def record(linkedid, target, **fields)
    id = "#{linkedid}|#{target}"
    current = find(linkedid, target) || { 'linkedid' => linkedid.to_s, 'target' => target.to_s, 'at' => Time.current.to_i }
    data = current.merge(fields.transform_keys(&:to_s))
    Redis::Alfred.with do |conn|
      conn.hset(data_key, id, data.to_json)
      conn.zadd(order_key, data['at'], id)
      trim(conn)
      conn.expire(data_key, TTL)
      conn.expire(order_key, TTL)
    end
    data
  end

  def find(linkedid, target)
    raw = Redis::Alfred.with { |conn| conn.hget(data_key, "#{linkedid}|#{target}") }
    raw && JSON.parse(raw)
  rescue JSON::ParserError
    nil
  end

  def recent(limit = 20)
    ids = Redis::Alfred.with { |conn| conn.zrevrange(order_key, 0, limit - 1) }
    return [] if ids.empty?

    Redis::Alfred.with { |conn| conn.hmget(data_key, *ids) }.compact.filter_map do |raw|
      JSON.parse(raw)
    rescue JSON::ParserError
      nil
    end
  end

  private

  def trim(conn)
    old = conn.zrevrange(order_key, KEEP, -1)
    return if old.empty?

    conn.zrem(order_key, old)
    conn.hdel(data_key, old)
  end

  def data_key
    "outsider:voice:wake_log:#{@account_id}"
  end

  def order_key
    "outsider:voice:wake_log_order:#{@account_id}"
  end
end
