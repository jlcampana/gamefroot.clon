#!/usr/bin/env bash
# Descarga e instala el motor Usagi desde las releases de GitHub.
#
# Uso:
#   scripts/install-usagi.sh                 # versión de .usagi-version en ./bin/usagi
#   scripts/install-usagi.sh 1.3.3           # una versión concreta
#   scripts/install-usagi.sh latest          # la última release publicada
#   scripts/install-usagi.sh --user [ver]    # instala en ~/.local/bin en vez de ./bin
#
# Por defecto instala en el proyecto (./bin/usagi) para que el juego quede
# ligado a la versión del motor con la que se hizo (ver
# docs/tecnica/usagi/book/recipes/user-install-vs-project-executable.md).
set -euo pipefail

REPO="jlcampana/usagi"   # el fork con parches (música .xm/.mod, un jugador por mando)
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/system.sh
. "$ROOT/scripts/lib/system.sh"
DEST_DIR="$ROOT/bin"
VERSION=""

for arg in "$@"; do
  case "$arg" in
    --user) DEST_DIR="$HOME/.local/bin" ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) VERSION="$arg" ;;
  esac
done

# Herramientas que usa el script (en un sistema mínimo pueden faltar).
need_cmd curl curl "curl ca-certificates"
need_cmd tar tar tar

if [[ -z "$VERSION" ]]; then
  VERSION="$(tr -d '[:space:]' < "$ROOT/.usagi-version")"
fi
if [[ "$VERSION" == "latest" ]]; then
  VERSION="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest")"
  VERSION="${VERSION##*/}"
fi
VERSION="${VERSION#v}"

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) PLATFORM="linux-x86_64" ;;
  Linux-aarch64|Linux-arm64) PLATFORM="linux-aarch64" ;;
  Darwin-*) PLATFORM="macos" ;; # binario universal (Apple Silicon + Intel)
  *)
    echo "Plataforma no soportada: $(uname -s) $(uname -m)." >&2
    echo "En Windows descarga usagi-$VERSION-windows-x86_64.zip de https://github.com/$REPO/releases" >&2
    exit 1
    ;;
esac

ASSET="usagi-$VERSION-$PLATFORM.tar.gz"
URL="https://github.com/$REPO/releases/download/v$VERSION/$ASSET"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Descargando Usagi v$VERSION ($PLATFORM)..."
curl -fSL --progress-bar -o "$TMP/$ASSET" "$URL"
curl -fsSL -o "$TMP/$ASSET.sha256" "$URL.sha256"

echo "Verificando sha256..."
EXPECTED="$(awk '{print $1}' "$TMP/$ASSET.sha256")"
if command -v sha256sum >/dev/null; then
  ACTUAL="$(sha256sum "$TMP/$ASSET" | awk '{print $1}')"
else
  ACTUAL="$(shasum -a 256 "$TMP/$ASSET" | awk '{print $1}')"
fi
if [[ "$EXPECTED" != "$ACTUAL" ]]; then
  echo "El checksum no coincide (esperado $EXPECTED, obtenido $ACTUAL)." >&2
  exit 1
fi

tar -xzf "$TMP/$ASSET" -C "$TMP" ./usagi
mkdir -p "$DEST_DIR"
install -m 755 "$TMP/usagi" "$DEST_DIR/usagi"

echo "Instalado: $DEST_DIR/usagi"
"$DEST_DIR/usagi" -V || true
