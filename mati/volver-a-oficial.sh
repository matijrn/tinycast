#!/bin/bash
# Tinycast Mati: deja de actualizar tu compilación y vuelve a instalar la Tinycast Beta oficial.
# Tus datos no se tocan, y esta carpeta y la rama mati se quedan como están.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="/Applications/Tinycast Beta.app"
WORK="$HOME/Library/Caches/Tinycast-Mati"

"$HERE/instalar-tarea.sh" --quitar
osascript -e 'tell application id "com.abueammar.tinycast.beta" to quit' >/dev/null 2>&1 || true
sleep 2
mkdir -p "$WORK"
rm -rf "$WORK/retirada.app"
if [ -d "$DEST" ]; then mv "$DEST" "$WORK/retirada.app"; fi
if ! brew install --cask tinycast@beta; then
    if [ ! -d "$DEST" ]; then mv "$WORK/retirada.app" "$DEST"; fi
    echo "Homebrew no pudo instalar la oficial; sigues con tu versión."
    exit 1
fi
open "$DEST"
echo "Vuelves a tener la Beta oficial, que se actualiza sola."
