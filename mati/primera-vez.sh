#!/bin/bash
# Tinycast Mati: sustituye la Tinycast Beta oficial por tu versión y programa las actualizaciones.
# Se ejecuta una sola vez. Tus datos no se tocan.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="/Applications/Tinycast Beta.app"
WORK="$HOME/Library/Caches/Tinycast-Mati"

gh auth status >/dev/null 2>&1 || { echo "Inicia sesión en GitHub con: gh auth login"; exit 1; }

echo "1/4  Compilando tu Tinycast en GitHub y firmándola aquí (unos 15 minutos)."
echo "     Si macOS pregunta si codesign puede usar tu clave, pulsa «Permitir siempre»."
"$HERE/actualizar.sh" --sin-instalar

echo "2/4  Guardando una copia de la Beta oficial en $WORK/oficial.app."
if [ -d "$DEST" ] && [ ! -d "$WORK/oficial.app" ]; then ditto "$DEST" "$WORK/oficial.app"; fi

echo "3/4  Quitando la Beta de Homebrew (sin borrar tus datos) e instalando la tuya."
if brew list --cask tinycast@beta >/dev/null 2>&1; then brew uninstall --cask tinycast@beta; fi
if ! "$HERE/actualizar.sh"; then
    [ -d "$DEST" ] || ditto "$WORK/oficial.app" "$DEST"
    open "$DEST"
    echo "No se pudo instalar; vuelves a tener la oficial. Detalles en ~/Library/Logs/Tinycast-Mati."
    exit 1
fi
open "$DEST"

echo "4/4  Programando la comprobación de cada hora."
"$HERE/instalar-tarea.sh"
echo "Listo. Concede de nuevo los permisos que pida Tinycast (Accesibilidad, etc.): es otra firma."
