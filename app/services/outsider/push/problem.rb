# OUTSIDER (push no celular): a última ativação do push que falhou em um aparelho da pessoa: em que passo parou
# (licença, serviço de avisos do navegador, serviço de push, Chatwoot), o erro do navegador e o aparelho. O
# administrador vê na equipe (Configurações > Minhas notificações) quem tentou e não conseguiu, e por quê; some
# quando um aparelho da pessoa ativa. Redis, 30 dias.
class Outsider::Push::Problem
  TTL = 30.days.to_i

  def initialize(account)
    @account = account
  end

  def record(user, step:, detail:, label:)
    data = { 'step' => step, 'detail' => detail, 'label' => label, 'at' => Time.current.iso8601 }
    Redis::Alfred.with do |conn|
      conn.hset(key, user.id.to_s, data.to_json)
      conn.expire(key, TTL)
    end
  end

  def clear(user)
    Redis::Alfred.with { |conn| conn.hdel(key, user.id.to_s) }
  end

  # { user_id => { step, detail, label, at } }
  def all
    Redis::Alfred.with { |conn| conn.hgetall(key) }.each_with_object({}) do |(user_id, raw), problems|
      problems[user_id.to_i] = JSON.parse(raw)
    rescue JSON::ParserError
      next
    end
  end

  private

  def key
    "outsider:push:problems:#{@account.id}"
  end
end
