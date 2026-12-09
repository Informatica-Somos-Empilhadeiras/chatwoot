# OUTSIDER (voz da URA): a voz da própria central (2026-12). Sem a OpenAI no Chatwoot, a central lê os textos da URA
# com uma voz neural gratuita, gerada dentro do contêiner só quando um texto muda (no lugar do espeak):
#   beatriz  feminina, Canora Portuguese (ajuste do Kokoro-82M, Apache 2.0), rodando com onnxruntime (canora.py)
#   faber    masculina, Piper (rhasspy/piper-voices, MIT)
# O bloco Início da URA guarda a narradora e os ajustes em degraus (0 = padrão); aqui viram os números da central:
#   speed           velocidade (length_scale do Piper; na Beatriz, o speed do modelo é o inverso)
#   expressiveness  noise_scale e noise_w do Piper (variação de entonação e de ritmo). A Beatriz não tem esse ajuste
#   pitch           fator de tom aplicado depois pelo ffmpeg (asetrate + atempo: muda o tom sem mudar a velocidade)
#   pause           pausa entre as frases (0..3)
#   bass, treble    equalizador do ffmpeg (graves em 150 Hz e agudos em 3 kHz), -3..3 em degraus de 2 dB
#   volume          volume final, -3..3 em degraus de 2 dB
# Só a central da versão READY_VERSION em diante tem essas vozes; antes dela, segue o espeak de sempre.
module Outsider::Voice::CentralVoice
  NARRATORS = %w[beatriz faber].freeze
  READY_VERSION = 27
  STEPS = (-2..2)
  EQ_STEPS = (-3..3)
  DB_PER_STEP = 2
  LENGTH = { -2 => 1.35, -1 => 1.15, 0 => 1.0, 1 => 0.9, 2 => 0.8 }.freeze
  NOISE = { -2 => 0.3, -1 => 0.5, 0 => 0.667, 1 => 0.8, 2 => 0.95 }.freeze
  NOISE_W = { -2 => 0.5, -1 => 0.65, 0 => 0.8, 1 => 0.9, 2 => 1.0 }.freeze
  PITCH = { -2 => 0.9, -1 => 0.95, 0 => 1.0, 1 => 1.05, 2 => 1.1 }.freeze
  PAUSE = { 0 => 0.2, 1 => 0.4, 2 => 0.7, 3 => 1.0 }.freeze

  module_function

  # os ajustes limpos, como ficam no bloco Início
  def clean(data)
    data = data.to_h
    {
      'narrator' => NARRATORS.include?(data['narrator']) ? data['narrator'] : NARRATORS.first,
      'speed' => step(data['speed'], STEPS), 'expressiveness' => step(data['expressiveness'], STEPS),
      'pitch' => step(data['pitch'], STEPS), 'pause' => step(data['pause'], PAUSE.keys),
      'bass' => step(data['bass'], EQ_STEPS), 'treble' => step(data['treble'], EQ_STEPS), 'volume' => step(data['volume'], EQ_STEPS)
    }
  end

  # "narradora|length|noise|noise_w|pausa|tom|graves dB|agudos dB|volume dB", o fim da linha que a central lê
  def params(data)
    data = clean(data)
    [data['narrator'], LENGTH[data['speed']], NOISE[data['expressiveness']], NOISE_W[data['expressiveness']],
     PAUSE[data['pause']], PITCH[data['pitch']], data['bass'] * DB_PER_STEP, data['treble'] * DB_PER_STEP,
     data['volume'] * DB_PER_STEP].join('|')
  end

  def line(name, text, data)
    "#{name}|local|#{Base64.strict_encode64(text)}|#{params(data)}"
  end

  def ready?(account)
    Outsider::Voice::CentralStatus.new(account).to_h[:version].to_i >= READY_VERSION
  end

  def step(value, range)
    number = Integer(value.to_s, exception: false) || 0
    range.include?(number) ? number : 0
  end
end
