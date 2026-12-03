#!/usr/bin/env bash
# Instala las extensiones de VS Code recomendadas en .vscode/extensions.json.
# Detecta VS Code instalado como `code`, como Flatpak (com.visualstudio.code)
# o VSCodium (`codium`).
#
# Uso:
#   scripts/install-vscode-extensions.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if command -v code >/dev/null; then
  CODE=(code)
elif command -v flatpak >/dev/null && flatpak info com.visualstudio.code >/dev/null 2>&1; then
  CODE=(flatpak run com.visualstudio.code)
elif command -v codium >/dev/null; then
  CODE=(codium)
elif [[ -x "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" ]]; then
  CODE=("/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code")
else
  echo "No encuentro VS Code (code, Flatpak com.visualstudio.code o codium)." >&2
  exit 1
fi

# Lee los IDs de "recommendations" sin depender de jq.
EXTENSIONS=$(sed -n '/"recommendations"/,/]/p' "$ROOT/.vscode/extensions.json" | grep -oE '"[a-zA-Z0-9-]+\.[a-zA-Z0-9-]+"' | tr -d '"')

for ext in $EXTENSIONS; do
  echo "Instalando $ext..."
  "${CODE[@]}" --install-extension "$ext" --force
done
echo "Listo."
