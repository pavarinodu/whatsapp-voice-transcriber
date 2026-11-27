#!/bin/bash
# Compila e assina o app "Transcritor WhatsApp".
# Builds and signs the "Transcritor WhatsApp" menu-bar app.
#
# Assinatura: usa um certificado "Apple Development" se houver (a permissão de Acessibilidade
# sobrevive a recompilações); senão, assinatura ad-hoc (será preciso reconceder a permissão a cada build).
# Bundle ID: variável BUNDLE_ID, ou arquivo app/.bundle-id, ou o padrão abaixo.
set -e
cd "$(dirname "$0")"
BUNDLE_ID="${BUNDLE_ID:-$(cat .bundle-id 2>/dev/null || echo io.github.whatsapp-voice-transcriber)}"
APP="Transcritor WhatsApp.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
sed "s|__BUNDLE_ID__|$BUNDLE_ID|" Info.plist > "$APP/Contents/Info.plist"
swiftc -O *.swift -o "$APP/Contents/MacOS/TranscritorWhatsApp" -framework Cocoa
ID=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/{print $2; exit}')
codesign --force --options runtime --sign "${ID:--}" "$APP"
echo "OK: $PWD/$APP ($BUNDLE_ID, assinado com: ${ID:-ad-hoc})"
