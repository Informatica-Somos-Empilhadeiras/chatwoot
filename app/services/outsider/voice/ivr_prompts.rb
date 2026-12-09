# OUTSIDER: os áudios das URAs na central (Entrega 26). Cada fala de bloco (texto ou áudio enviado) tem um nome
# fixo tirado do conteúdo: mudou o texto, muda o nome. A central busca a lista a cada 30 s (manifest), baixa ou
# gera só o que ainda não tem e guarda como outsider/<nome> (8 kHz, o formato do telefone). O plano de discagem
# toca pelo nome (sound).
#
# Linhas da lista: "nome|audio" (a central baixa em /prompt: o áudio enviado ou o texto lido pela OpenAI) ou
# "nome|tts|<texto em base64>" (sem a OpenAI: a própria central lê o texto).
# OUTSIDER (voz da URA): com a central nova (Outsider::Voice::CentralVoice), "nome|local|<texto em base64>|<narradora e ajustes>".
class Outsider::Voice::IvrPrompts
  NAME = /\A[a-f0-9]{20}\z/
  DEFAULT_VOICE = Outsider::Voice::IvrGraph::VOICES.first
  MAX_CHECKED = 120

  def initialize(account)
    @account = account
    @speech = Outsider::Voice::Speech.new(account)
  end

  # "outsider/<nome>", ou nil para fala vazia
  def sound(flow, prompt)
    name = name_for(flow, prompt)
    name && "outsider/#{name}"
  end

  # os nomes dos áudios de uma URA, para a central conferir se já tem todos antes de atender com ela. A resposta
  # ao plano de discagem tem limite de tamanho: numa URA enorme, confere os primeiros MAX_CHECKED
  def names(flow)
    flow.graph_object.prompts.filter_map { |prompt| name_for(flow, prompt) }.uniq.first(MAX_CHECKED)
  end

  def manifest
    entries.map do |name, source|
      next "#{name}|audio" unless source[:text] && !@speech.available?
      next Outsider::Voice::CentralVoice.line(name, source[:text], source[:local]) if local_voice?

      "#{name}|tts|#{Base64.strict_encode64(source[:text])}"
    end.join("\n")
  end

  # [conteúdo, tipo] do áudio pedido pela central, ou nil
  def fetch(name)
    source = name.to_s.match?(NAME) && entries[name]
    return unless source
    return [source[:blob].download, source[:blob].content_type] if source[:blob]

    @speech.synthesize(source[:text], source[:voice]) if @speech.available?
  end

  private

  def name_for(flow, prompt)
    prompt = prompt.to_h
    blob = flow.audio_blob(prompt['audio_id'])
    return digest("audio:#{blob.id}:#{blob.checksum}") if blob

    return if prompt['text'].blank?
    return digest("tts:local:#{Outsider::Voice::CentralVoice.params(local_settings(flow))}:#{prompt['text']}") if local_voice?

    digest("tts:#{@speech.engine}:#{voice(flow)}:#{prompt['text']}")
  end

  def entries
    @entries ||= Outsider::Voice::IvrFlow.where(account_id: @account.id).with_attached_audios.each_with_object({}) do |flow, result|
      flow.graph_object.prompts.each do |prompt|
        name = name_for(flow, prompt)
        next unless name

        blob = flow.audio_blob(prompt['audio_id'])
        result[name] = blob ? { blob: blob } : { text: prompt['text'], voice: voice(flow), local: local_settings(flow) }
      end
    end
  end

  def voice(flow)
    flow.graph_object.start&.dig('data', 'voice') || DEFAULT_VOICE
  end

  # OUTSIDER (voz da URA): sem a OpenAI e com a central nova, a voz da central (Beatriz ou Faber) com os ajustes do
  # bloco Início
  def local_voice?
    return @local_voice if defined?(@local_voice)

    @local_voice = !@speech.available? && Outsider::Voice::CentralVoice.ready?(@account)
  end

  def local_settings(flow)
    flow.graph_object.start&.dig('data') || {}
  end

  def digest(value)
    Digest::SHA256.hexdigest(value)[0, 20]
  end
end
