#!/usr/bin/env bash
# Instala las dependencias de las herramientas de tools/.
#
# Uso:
#   scripts/install-deps.sh                 # dependencias de todas las herramientas
#   scripts/install-deps.sh anim-editor     # solo las de una (o varias)
#   scripts/install-deps.sh --check         # solo comprueba, no instala nada
#
# Herramientas y lo que necesitan:
#   pack-sprites   Python 3 + Pillow (leer y escribir imágenes)
#   anim-editor    Python 3 + Pillow + Tkinter (ventanas) + Pillow-Tk (imágenes en Tk)
#   level-editor   lo mismo que anim-editor
#   character-editor  lo mismo que anim-editor
#   world-editor   lo mismo que anim-editor
#   cutscene-editor  lo mismo que anim-editor
#   pack-music     ffmpeg con libopenmpt (convertir módulos de tracker a .ogg)
#
# Sistemas: Fedora, Ubuntu/Debian y macOS (Homebrew). En Linux usa sudo.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../scripts/lib/system.sh
. "$ROOT/scripts/lib/system.sh"

ALL_TOOLS=(pack-sprites anim-editor level-editor character-editor world-editor cutscene-editor pack-music)

# Módulos de Python que necesita cada herramienta.
deps_for() {
  case "$1" in
    pack-sprites) echo "pillow" ;;
    anim-editor|level-editor|character-editor|world-editor|cutscene-editor) echo "pillow tkinter pillow-tk" ;;
    pack-music) echo "pillow ffmpeg-openmpt" ;;
    *) echo "Herramienta desconocida: $1 (disponibles: ${ALL_TOOLS[*]})" >&2; exit 1 ;;
  esac
}

# Comprobación: ¿se puede importar el módulo en el python3 del sistema?
has_dep() {
  case "$1" in
    pillow) python3 -c "import PIL" 2>/dev/null ;;
    # Sin "grep -q": con pipefail, -q corta la tubería y ffmpeg falla (SIGPIPE).
    ffmpeg-openmpt) ffmpeg -hide_banner -demuxers 2>/dev/null | grep libopenmpt >/dev/null ;;
    tkinter) python3 -c "import tkinter" 2>/dev/null ;;
    pillow-tk) python3 -c "from PIL import ImageTk" 2>/dev/null ;;
  esac
}

# Nombre del paquete en cada sistema.
package_for() { # package_for <sistema> <dependencia>
  case "$1:$2" in
    fedora:pillow) echo "python3-pillow" ;;
    fedora:ffmpeg-openmpt) echo "ffmpeg-free" ;;  # con RPM Fusion, el "ffmpeg" completo también vale
    fedora:tkinter) echo "python3-tkinter" ;;
    fedora:pillow-tk) echo "python3-pillow-tk" ;;
    debian:pillow) echo "python3-pil" ;;
    debian:ffmpeg-openmpt) echo "ffmpeg" ;;
    debian:tkinter) echo "python3-tk" ;;
    debian:pillow-tk) echo "python3-pil.imagetk" ;;
    macos:pillow) echo "pillow" ;;
    macos:ffmpeg-openmpt) echo "ffmpeg" ;;
    macos:tkinter) echo "python-tk" ;;
    macos:pillow-tk) echo "pillow" ;;  # en Homebrew, Pillow ya incluye ImageTk si hay python-tk
  esac
}

CHECK_ONLY=0
TOOLS=()
for arg in "$@"; do
  case "$arg" in
    --check) CHECK_ONLY=1 ;;
    -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) TOOLS+=("$arg") ;;
  esac
done
[[ ${#TOOLS[@]} -eq 0 ]] && TOOLS=("${ALL_TOOLS[@]}")

if [[ $CHECK_ONLY -eq 0 ]]; then
  need_cmd python3 python3 python3 python
elif ! command -v python3 >/dev/null; then
  echo "  falta   python3"
  exit 1
fi

# Dependencias necesarias (sin repetir) y cuáles faltan.
NEEDED=()
for tool in "${TOOLS[@]}"; do
  for dep in $(deps_for "$tool"); do
    [[ " ${NEEDED[*]-} " == *" $dep "* ]] || NEEDED+=("$dep")
  done
done

MISSING=()
for dep in "${NEEDED[@]}"; do
  if has_dep "$dep"; then
    echo "  ok      $dep"
  else
    echo "  falta   $dep"
    MISSING+=("$dep")
  fi
done

if [[ ${#MISSING[@]} -eq 0 ]]; then
  echo "Todo instalado para: ${TOOLS[*]}"
  exit 0
fi
if [[ $CHECK_ONLY -eq 1 ]]; then
  exit 1
fi

detect_os

PACKAGES=()
for dep in "${MISSING[@]}"; do
  pkg="$(package_for "$OS" "$dep")"
  [[ " ${PACKAGES[*]-} " == *" $pkg "* ]] || PACKAGES+=("$pkg")
done

pkg_install "${PACKAGES[@]}"

# Comprobación final.
FAILED=0
for dep in "${MISSING[@]}"; do
  if ! has_dep "$dep"; then
    echo "Sigue faltando $dep. ¿El python3 del PATH es el del sistema? ($(command -v python3))" >&2
    FAILED=1
  fi
done
[[ $FAILED -eq 0 ]] && echo "Listo para: ${TOOLS[*]}"
exit $FAILED
