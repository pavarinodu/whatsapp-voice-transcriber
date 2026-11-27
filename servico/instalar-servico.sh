#!/bin/bash
# Instala o serviço "Transcrever áudio do WhatsApp" (menu WhatsApp › Serviços, atalho ⌃⌥T).
# Installs the macOS Service (WhatsApp › Services menu, shortcut ⌃⌥T).
set -e
AQUI="$(cd "$(dirname "$0")" && pwd)"; RAIZ="$(dirname "$AQUI")"
NOME="Transcrever áudio do WhatsApp"
DEST=~/Library/Services/"$NOME.workflow"
rm -rf "$DEST"; cp -R "$AQUI/$NOME.workflow" "$DEST"
plutil -replace actions.0.action.ActionParameters.COMMAND_STRING \
  -string "\"$RAIZ/transcrever-servico\" >/dev/null 2>&1" "$DEST/Contents/document.wflow"
# atalho ⌃⌥T
T=$(mktemp); defaults export pbs "$T" 2>/dev/null || plutil -create xml1 "$T"
/usr/bin/python3 - "$T" "$NOME" <<'PY' || echo "(defina o atalho em Ajustes › Teclado › Atalhos › Serviços)"
import plistlib, sys
p, nome = sys.argv[1], sys.argv[2]
d = plistlib.load(open(p, "rb"))
d.setdefault("NSServicesStatus", {})["(null) - %s - runWorkflowAsService" % nome] = {
    "key_equivalent": "^~t", "enabled_context_menu": True, "enabled_services_menu": True,
    "presentation_modes": {"ContextMenu": True, "ServicesMenu": True}}
plistlib.dump(d, open(p, "wb"))
PY
defaults import pbs "$T"; rm -f "$T"
/System/Library/CoreServices/pbs -flush; /System/Library/CoreServices/pbs -update
echo "Serviço instalado. Reabra o WhatsApp e use WhatsApp › Serviços › $NOME (⌃⌥T)."
