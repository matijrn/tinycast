#!/bin/bash
# Tinycast Mati: programa mati/actualizar.sh cada hora (y al iniciar sesión) con launchd.
# Uso: mati/instalar-tarea.sh          instala o renueva la tarea
#      mati/instalar-tarea.sh --quitar  la desactiva y la borra
set -euo pipefail

LABEL="com.mati.tinycast-actualizar"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/actualizar.sh"
DOMAIN="gui/$(id -u)"

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
if [ "${1:-}" = --quitar ]; then
    rm -f "$PLIST"
    echo "Tarea $LABEL quitada."
    exit 0
fi

mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs/Tinycast-Mati"
cat >"$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>$SCRIPT</string>
    </array>
    <key>StartInterval</key>
    <integer>3600</integer>
    <key>RunAtLoad</key>
    <true/>
    <key>ProcessType</key>
    <string>Background</string>
    <key>LowPriorityIO</key>
    <true/>
    <key>Nice</key>
    <integer>10</integer>
    <key>StandardOutPath</key>
    <string>$HOME/Library/Logs/Tinycast-Mati/launchd.log</string>
    <key>StandardErrorPath</key>
    <string>$HOME/Library/Logs/Tinycast-Mati/launchd.log</string>
</dict>
</plist>
EOF
plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "$DOMAIN" "$PLIST"
echo "Tarea $LABEL instalada: comprueba cada hora y al iniciar sesión."
