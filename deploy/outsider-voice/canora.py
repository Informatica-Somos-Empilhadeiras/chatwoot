#!/usr/bin/env python3
# OUTSIDER (voz da URA): voz Beatriz (Canora Portuguese, ajuste do Kokoro-82M, Apache 2.0) na central, só com
# onnxruntime e numpy (sem PyTorch). O texto vira fonemas pelo g2p_pt.py do próprio modelo (usa o espeak-ng da
# central) e cada frase é gerada à parte (o modelo aceita ~500 fonemas por vez), com uma pausa entre elas.
#
# Uso: canora.py --voice beatriz --speed 1.0 --pause 0.2 --out saida.wav < texto
# Arquivos em CANORA_DIR (padrão /opt/canora): model_quantized.onnx, config.json, g2p_pt.py, voices/<voz>.bin
import argparse
import json
import os
import re
import sys
import wave

import numpy as np
import onnxruntime as ort

RATE = 24000
MAX_PHONEMES = 500
STYLE_ROWS = 510
STYLE_SIZE = 256
HOME = os.environ.get("CANORA_DIR", "/opt/canora")


def sentences(text):
    parts = re.split(r"(?<=[.!?…;])\s+", text.strip())
    return [part for part in parts if part.strip()]


def pieces(g2p, sentence):
    # frase longa demais: quebra nas vírgulas e, em último caso, em pedaços de palavras
    phonemes, _ = g2p(sentence)
    if len(phonemes) <= MAX_PHONEMES:
        return [phonemes] if phonemes.strip() else []
    chunks = [chunk for chunk in re.split(r"(?<=,)\s+", sentence) if chunk.strip()]
    if len(chunks) == 1:
        words = sentence.split()
        half = max(1, len(words) // 2)
        if len(words) == 1:
            return [phonemes[:MAX_PHONEMES]]
        chunks = [" ".join(words[:half]), " ".join(words[half:])]
    result = []
    for chunk in chunks:
        result.extend(pieces(g2p, chunk))
    return result


def synthesize(session, vocab, voice, phonemes, speed):
    ids = [0] + [vocab[p] for p in phonemes if p in vocab] + [0]
    style = voice[min(len(phonemes), STYLE_ROWS) - 1][None, :]
    audio = session.run(None, {
        "input_ids": np.array([ids], dtype=np.int64),
        "style": style.astype(np.float32),
        "speed": np.array([speed], dtype=np.float32),
    })[0]
    return np.asarray(audio, dtype=np.float32).reshape(-1)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--voice", default="beatriz")
    parser.add_argument("--speed", type=float, default=1.0)
    parser.add_argument("--pause", type=float, default=0.2)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    if not re.fullmatch(r"[a-z]+", args.voice):
        sys.exit("voz inválida")

    sys.path.insert(0, HOME)
    from g2p_pt import PortugueseG2P  # noqa: E402 (vem com o modelo, em CANORA_DIR)

    g2p = PortugueseG2P()
    with open(os.path.join(HOME, "config.json"), encoding="utf-8") as file:
        vocab = json.load(file)["vocab"]
    voice = np.fromfile(os.path.join(HOME, "voices", f"{args.voice}.bin"), dtype=np.float32).reshape(STYLE_ROWS, STYLE_SIZE)
    options = ort.SessionOptions()
    # a central divide o servidor com o Chatwoot: no máximo 2 núcleos, e só enquanto gera
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    session = ort.InferenceSession(os.path.join(HOME, "model_quantized.onnx"), options, providers=["CPUExecutionProvider"])

    text = sys.stdin.read()
    silence = np.zeros(int(RATE * max(0.0, args.pause)), dtype=np.float32)
    parts = []
    for sentence in sentences(text):
        for phonemes in pieces(g2p, sentence):
            if parts:
                parts.append(silence)
            parts.append(synthesize(session, vocab, voice, phonemes, max(0.5, min(2.0, args.speed))))
    if not parts:
        sys.exit("texto vazio")

    audio = np.clip(np.concatenate(parts), -1.0, 1.0)
    with wave.open(args.out, "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes((audio * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()
