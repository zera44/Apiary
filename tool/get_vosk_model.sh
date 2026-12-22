#!/usr/bin/env bash
# Українська модель голосового вводу Vosk (~137 МБ) - у збірку APK. У git її немає
# (завеликий файл); без неї застосунок теж збирається, але скачуватиме модель сам.
set -euo pipefail
VERSION="uk-v3-small" # = kVoskModelVersion (lib/services/voice_input.dart)
MODEL="vosk-model-small-uk-v3-small"
SHA256="ee05b6a8c796c53c61cd1c821d38e897e5bd67b4d691d8797ec8f9e5100d4247"
cd "$(dirname "$0")/.."
dir=packages/vosk_flutter/android/src/main/assets/vosk
out="$dir/$VERSION.zip"
mkdir -p "$dir"
check() { echo "$SHA256  $1" | sha256sum -c - >/dev/null 2>&1; }
if [ -s "$out" ] && check "$out"; then echo "вже є: $out"; exit 0; fi
curl -fL --retry 5 --retry-delay 5 -o "$out.part" "https://alphacephei.com/vosk/models/$MODEL.zip"
check "$out.part" || { echo "модель Vosk: контрольна сума не збігається" >&2; rm -f "$out.part"; exit 1; }
mv "$out.part" "$out"
ls -l "$out"
