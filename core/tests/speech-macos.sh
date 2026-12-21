#!/bin/bash
# Offline synthetic speech only. No microphone or HypeGO account required.
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
say -v Milena -o "$work/speech.aiff" 'Ребята, проверка звука. Я сейчас возле главного входа. Как меня слышно? Пойдём вместе искать алмазы, а потом вернёмся домой.'
afconvert -f WAVE -d LEI16@16000 -c 1 "$work/speech.aiff" "$work/speech.wav"
python3 - "$work" <<'PY'
import sys,wave,pathlib
root=pathlib.Path(sys.argv[1])
with wave.open(str(root/'speech.wav')) as wavefile:
    (root/'speech.pcm').write_bytes(wavefile.readframes(wavefile.getnframes()))
PY
build/core/voice_test "$work/speech.pcm"
