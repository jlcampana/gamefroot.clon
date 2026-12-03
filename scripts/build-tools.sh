#!/usr/bin/env bash
# Compila las herramientas de Python (editores y scripts) en UN ejecutable,
# bin/tools/usagi-tools, con Python, Pillow y Tk dentro: se pueden usar sin
# tener Python ni sus librerías instalados. Ver docs/tecnica/herramientas.md,
# "Herramientas compiladas".
#
#   scripts/build-tools.sh          # compila en bin/tools/
#   scripts/build-tools.sh --clean  # borra lo compilado y el entorno de compilación
#
# Además del ejecutable crea un enlace por herramienta (bin/tools/level-editor,
# bin/tools/pack-sprites...): el lanzador mira con qué nombre se le llama.
#
# Se compila para el sistema en el que se ejecuta (PyInstaller no compila
# para otros): en Linux sale un ejecutable de Linux; en macOS, de macOS. En
# Windows, scripts/build-tools.ps1. Necesita Python 3 con Tkinter (para
# compilar; el resultado ya no lo necesita) y conexión para descargar
# PyInstaller y Pillow (en build/tools-venv, sin tocar el Python del sistema).
#
# Las herramientas compiladas buscan el repositorio subiendo desde donde está
# el ejecutable (tienen que estar dentro, como bin/tools/) o en USAGI_CORE_ROOT.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/lib/system.sh"
VENV="$ROOT/build/tools-venv"
OUT="$ROOT/bin/tools"
TOOLS=(level-editor character-editor anim-editor world-editor cutscene-editor
       pack-sprites pack-music fonts gen-tiles gen-ships gen-music gen-sfx sfx-editor export new-game launcher)

if [[ "${1:-}" == "--clean" ]]; then
  rm -rf "$VENV" "$ROOT/build/pyinstaller" "$OUT"
  echo "Borrados build/tools-venv, build/pyinstaller y bin/tools/"
  exit 0
fi

need_cmd python3 python3 python3 python3
if ! python3 -c "import tkinter" 2>/dev/null; then
  echo "Falta Tkinter en el Python del sistema: ejecuta scripts/install-deps.sh" >&2
  exit 1
fi

if [[ ! -x "$VENV/bin/python" ]]; then
  echo "Creando el entorno de compilación en build/tools-venv..."
  python3 -m venv "$VENV"
fi
"$VENV/bin/python" -m pip install -q --upgrade pip
"$VENV/bin/python" -m pip install -q pyinstaller pillow

# Las herramientas van dentro como código fuente (las carga el lanzador).
DATA=()
for f in "$ROOT"/tools/*.py; do
  DATA+=(--add-data "$f:tools")
done

echo "Compilando bin/tools/usagi-tools..."
"$VENV/bin/python" -m PyInstaller --noconfirm --clean --onefile --log-level WARN \
  --name usagi-tools \
  --distpath "$OUT" --workpath "$ROOT/build/pyinstaller" --specpath "$ROOT/build/pyinstaller" \
  --paths "$ROOT/tools" --collect-submodules PIL \
  "${DATA[@]}" \
  "$ROOT/tools/usagi_tools.py"

for t in "${TOOLS[@]}"; do
  ln -sf usagi-tools "$OUT/$t"
done
size=$(du -h "$OUT/usagi-tools" | cut -f1)
echo "Hecho: bin/tools/usagi-tools ($size) y un enlace por herramienta:"
echo "  ${TOOLS[*]}"
echo "Prueba: bin/tools/usagi-tools --list"
