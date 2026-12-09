# OUTSIDER (voz da URA): "Ouvir como fica" no bloco Início. A voz da central (Beatriz ou Faber) roda lá, não no Chatwoot: o pedido
# fica no Redis, a central busca a cada 5 s (junto com os recados), gera o áudio com os mesmos ajustes da URA e manda
# de volta. O editor pergunta até o áudio chegar. Um pedido por conta: o mais novo substitui o anterior.
class Outsider::Voice::VoicePreview
  JOB_TTL = 60
  AUDIO_TTL = 300
  MAX_TEXT = 400
  MAX_AUDIO = 5.megabytes
  ID = /\A[a-f0-9]{16}\z/

  def initialize(account)
    @account = account
  end

  # id do pedido
  def request(text, data)
    id = SecureRandom.hex(8)
    Redis::Alfred.setex(job_key, Outsider::Voice::CentralVoice.line(id, text.to_s.squish.first(MAX_TEXT), data), JOB_TTL)
    id
  end

  # para a central: a linha do pedido (sai da fila) ou vazio
  def take
    line = Redis::Alfred.get(job_key).to_s
    Redis::Alfred.delete(job_key) if line.present?
    line
  end

  def store(id, bytes)
    return false unless id.to_s.match?(ID) && bytes.bytesize.between?(1, MAX_AUDIO)

    Redis::Alfred.setex(audio_key(id), Base64.strict_encode64(bytes), AUDIO_TTL)
    true
  end

  def audio(id)
    return unless id.to_s.match?(ID)

    value = Redis::Alfred.get(audio_key(id))
    value && Base64.strict_decode64(value)
  end

  private

  def job_key
    "outsider_voice_preview_job:#{@account.id}"
  end

  def audio_key(id)
    "outsider_voice_preview_audio:#{@account.id}:#{id}"
  end
end
