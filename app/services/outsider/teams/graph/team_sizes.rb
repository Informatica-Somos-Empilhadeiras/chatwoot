# OUTSIDER (Teams com jeito de WhatsApp): quantas pessoas tem cada equipe, para o bloco dela na aba Equipes. A resposta da
# Microsoft fica guardada 1 dia no Redis; a tela não espera por ela (a que ainda não se sabe é buscada na fila e aparece depois).
class Outsider::Teams::Graph::TeamSizes
  KEEP = 1.day.to_i
  RETRY = 1.hour.to_i
  ASK_AGAIN = 5.minutes.to_i

  def initialize(link)
    @link = link
  end

  # { team_id => pessoas } só das que já se sabe
  def for(team_ids)
    ids = Array(team_ids).compact.uniq
    return {} if ids.empty?

    known = ids.zip(Redis::Alfred.with { |conn| conn.mget(*ids.map { |id| key(id) }) }).to_h
    missing = ids.select { |id| known[id].nil? }
    request(missing) if missing.any?
    known.transform_values(&:to_i).select { |_id, size| size.positive? }
  end

  def refresh(team_ids)
    client = Outsider::Teams::Graph::Client.new(@link)
    team_ids.each do |id|
      data = client.get("/teams/#{Outsider::Teams::Graph::Client.enc(id)}/members?$top=999&$select=id")
      Redis::Alfred.setex(key(id), Array(data['value']).size, KEEP)
    rescue Outsider::Teams::Graph::Client::Error
      Redis::Alfred.setex(key(id), 0, RETRY)
    end
  end

  private

  def key(id) = "outsider:teams:team_size:#{@link.id}:#{id}"

  def request(ids)
    return unless @link.status == 'active' && Outsider::Teams::Graph::Login.allows?(@link, :members)
    return unless Redis::Alfred.set("outsider:teams:team_size:asked:#{@link.id}", 1, nx: true, ex: ASK_AGAIN)

    Outsider::Teams::Graph::TeamSizesJob.perform_later(@link.id, ids)
  end
end
