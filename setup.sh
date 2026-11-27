#!/usr/bin/env bash
# Instalação ÚNICA (precisa de internet só agora). Depois disso, tudo roda offline.
# Uso: ./setup.sh            -> instala dependências + modelo turbo (large-v3-turbo, padrão) + VAD
#      ./setup.sh --large    -> também baixa o large-v3 (mais preciso, ~3x mais lento)
#      ./setup.sh --medium / --small -> modelos antigos, menores
set -euo pipefail
cd "$(dirname "$0")"
REL=https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models
PLAT="$(uname -s)-$(uname -m)"
VENV=".venv-$PLAT"

PY="$(command -v python3 || true)"
[ -n "$PY" ] || { echo "python3 não encontrado (macOS: brew install python)"; exit 1; }

if [ ! -x "$VENV/bin/python" ]; then
  echo ">> Criando ambiente Python em $VENV"
  "$PY" -m venv "$VENV"
fi
"$VENV/bin/pip" install -q --upgrade pip
"$VENV/bin/pip" install -q -r requirements.txt

mkdir -p models
baixar_modelo() {
  local nome="sherpa-onnx-whisper-$1"
  if [ -f "models/$nome/$1-encoder.int8.onnx" ]; then echo ">> $nome já presente"; return; fi
  echo ">> Baixando $nome (uma única vez)…"
  curl -fL --progress-bar "$REL/$nome.tar.bz2" | tar xj -C models
  # mantém só o necessário (versões int8)
  rm -rf "models/$nome/test_wavs" "models/$nome/$1-encoder.onnx" "models/$nome/$1-decoder.onnx"
}
[ -f models/silero_vad.onnx ] || curl -fL --progress-bar -o models/silero_vad.onnx "$REL/silero_vad.onnx"
baixar_modelo turbo
[ "${1:-}" = "--large" ] && baixar_modelo large-v3
[ "${1:-}" = "--medium" ] && baixar_modelo medium
[ "${1:-}" = "--small" ] && baixar_modelo small

chmod +x transcrever transcrever.py
echo ">> Pronto. Teste offline: ./transcrever caminho/do/audio.opus"
