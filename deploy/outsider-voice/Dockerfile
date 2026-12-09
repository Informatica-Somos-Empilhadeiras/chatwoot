# OUTSIDER: central de telefonia (Entrega 22). Asterisk 20 (versão de suporte longo do Ubuntu 24.04) com a
# configuração mínima deste diretório; o resto (operadora, ramais) vem do Chatwoot pelo entrypoint.sh.
# Entrega 26: ffmpeg (áudios das URAs em 8 kHz) e espeak-ng (lê os textos da URA sem a voz da OpenAI).
FROM ubuntu:24.04

RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends asterisk asterisk-modules curl ca-certificates \
    ffmpeg espeak-ng \
  && rm -rf /var/lib/apt/lists/* /etc/asterisk/*

# OUTSIDER (voz da URA): vozes neurais gratuitas para os textos da URA (no lugar do espeak), geradas só quando um
# texto muda ou na prévia. Beatriz: Canora Portuguese (Kokoro-82M, Apache 2.0) com onnxruntime, sem PyTorch (~300 MB
# com o Python). Faber: Piper (MIT, ~64 MB). Ouça em huggingface.co/empiriolabsai/canora-portuguese e
# rhasspy.github.io/piper-samples
ARG PIPER_RELEASE=2023.11.14-2
ARG PIPER_MODEL_URL=https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/pt/pt_BR/faber/medium/pt_BR-faber-medium.onnx
ARG CANORA_URL=https://huggingface.co/empiriolabsai/canora-portuguese/resolve/main
RUN curl -fsSL "https://github.com/rhasspy/piper/releases/download/${PIPER_RELEASE}/piper_linux_x86_64.tar.gz" | tar -xz -C /opt \
  && mkdir -p /opt/piper-voices \
  && curl -fsSL -o /opt/piper-voices/faber.onnx "${PIPER_MODEL_URL}" \
  && curl -fsSL -o /opt/piper-voices/faber.onnx.json "${PIPER_MODEL_URL}.json" \
  && echo "Olá" | /opt/piper/piper --model /opt/piper-voices/faber.onnx --output_file /tmp/teste.wav \
  && rm -f /tmp/teste.wav

RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends python3 python3-venv \
  && rm -rf /var/lib/apt/lists/* \
  && python3 -m venv /opt/canora \
  && /opt/canora/bin/pip install --no-cache-dir onnxruntime numpy \
  && mkdir -p /opt/canora/voices \
  && curl -fsSL -o /opt/canora/model_quantized.onnx "${CANORA_URL}/onnx/model_quantized.onnx" \
  && curl -fsSL -o /opt/canora/config.json "${CANORA_URL}/config.json" \
  && curl -fsSL -o /opt/canora/g2p_pt.py "${CANORA_URL}/g2p_pt.py" \
  && curl -fsSL -o /opt/canora/voices/beatriz.bin "${CANORA_URL}/voices/beatriz.bin"
COPY canora.py /opt/canora/canora.py
RUN echo "Olá! Obrigado por ligar." | /opt/canora/bin/python /opt/canora/canora.py --voice beatriz --out /tmp/teste.wav \
  && rm -f /tmp/teste.wav

COPY asterisk/ /etc/asterisk/
COPY entrypoint.sh /usr/local/bin/central-entrypoint
RUN chmod +x /usr/local/bin/central-entrypoint

ENTRYPOINT ["/usr/local/bin/central-entrypoint"]
