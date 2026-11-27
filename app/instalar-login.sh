#!/bin/bash
# (Opcional) Abre o Transcritor WhatsApp a cada login, via LaunchAgent.
# (Optional) Starts the app at every login via a LaunchAgent.
# Desfazer / undo:  ./instalar-login.sh --remover
set -e
cd "$(dirname "$0")"
BUNDLE_ID="${BUNDLE_ID:-$(cat .bundle-id 2>/dev/null || echo io.github.whatsapp-voice-transcriber)}"
PL=~/Library/LaunchAgents/$BUNDLE_ID.plist
if [ "${1:-}" = "--remover" ]; then
  launchctl bootout gui/$(id -u)/$BUNDLE_ID 2>/dev/null || true
  rm -f "$PL"; echo "Removido do login."; exit 0
fi
BIN="$PWD/Transcritor WhatsApp.app/Contents/MacOS/TranscritorWhatsApp"
[ -x "$BIN" ] || { echo "Compile primeiro: ./build.sh"; exit 1; }
cat > "$PL" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$BUNDLE_ID</string>
<key>ProgramArguments</key><array><string>$BIN</string></array>
<key>RunAtLoad</key><true/>
<key>ProcessType</key><string>Interactive</string>
</dict></plist>
PLIST
launchctl bootstrap gui/$(id -u) "$PL" 2>/dev/null || true
echo "Pronto: o Transcritor WhatsApp vai abrir sozinho a cada login."
