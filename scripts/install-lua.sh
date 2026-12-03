#!/usr/bin/env bash
# Instala las herramientas de Lua para desarrollar con Usagi:
#   - Lua 5.5.0 compilado desde lua.org (la misma versión que lleva el motor)
#   - lua-language-server (LuaLS), el LSP que usa games/game_poc/src/meta/usagi.lua y .luarc.json
#
# El motor NO necesita esto para ejecutar el juego (lleva Lua dentro). Sirve
# para ejecutar scripts o tests con `lua` y para el LSP en editores / CLI.
#
# Sistemas: Fedora, Ubuntu/Debian y macOS.
#
# Uso:
#   scripts/install-lua.sh                  # instala ambos en ~/.local
#   scripts/install-lua.sh --prefix DIR     # instala en DIR/bin, DIR/share...
#   scripts/install-lua.sh --only-lua       # solo el intérprete
#   scripts/install-lua.sh --only-lsp       # solo lua-language-server
set -euo pipefail

LUA_VERSION="5.5.0"
LUA_SHA256="57ccc32bbbd005cab75bcc52444052535af691789dba2b9016d5c50640d68b3d"

LUALS_VERSION="3.19.1"
# Sin arrays asociativos: macOS trae bash 3.2.
luals_sha256() {
  case "$1" in
    linux-x64) echo "e9235d2d72ef55bc41cf8c99cda2ed64777682024b4bb81f5dea425060c5cbb8" ;;
    linux-arm64) echo "abd2572e8fc929dc838a81ffb8473c5bce0bf39bfe8edb4b120b3b623176ce83" ;;
    darwin-x64) echo "eb373c159cbe556711d7cd316315de2dce969bfd54b31edb7eb9cab2937f2cca" ;;
    darwin-arm64) echo "0bc077f4447f076b4c92c14e9fd303f5b569eda2ec74b4dca2b55f75fae2e90c" ;;
  esac
}

PREFIX="$HOME/.local"
DO_LUA=1
DO_LSP=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --prefix) PREFIX="$2"; shift ;;
    --only-lua) DO_LSP=0 ;;
    --only-lsp) DO_LUA=0 ;;
    -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; exit 1 ;;
  esac
  shift
done

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

sha256_of() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | awk '{print $1}'
  else shasum -a 256 "$1" | awk '{print $1}'; fi
}

verify() { # verify <file> <expected-sha256>
  local actual
  actual="$(sha256_of "$1")"
  if [[ "$actual" != "$2" ]]; then
    echo "El checksum de $(basename "$1") no coincide (esperado $2, obtenido $actual)." >&2
    exit 1
  fi
}

# --- Detección del sistema -------------------------------------------------

# shellcheck source=lib/system.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/system.sh"
detect_os

case "$(uname -m)" in
  x86_64|amd64) ARCH="x64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *) echo "Arquitectura no soportada: $(uname -m)" >&2; exit 1 ;;
esac

echo "Sistema: $OS ($ARCH). Destino: $PREFIX"

need_cmd curl curl "curl ca-certificates"
need_cmd tar tar tar

# --- Dependencias de compilación ------------------------------------------

install_build_deps() {
  if [[ "$OS" == "macos" ]]; then
    if ! xcode-select -p >/dev/null 2>&1; then
      echo "Faltan las Command Line Tools de Xcode. Ejecuta 'xcode-select --install' y vuelve a lanzar este script." >&2
      exit 1
    fi
    return
  fi
  need_cmd gcc gcc build-essential
  need_cmd make make build-essential
}

# --- Lua 5.5 ----------------------------------------------------------------

install_lua() {
  if [[ -x "$PREFIX/bin/lua" ]] && "$PREFIX/bin/lua" -v 2>&1 | grep -q "Lua $LUA_VERSION"; then
    echo "Lua $LUA_VERSION ya está instalado en $PREFIX/bin/lua"
    return
  fi
  install_build_deps

  echo "Descargando Lua $LUA_VERSION..."
  curl -fsSL -o "$TMP/lua.tar.gz" "https://www.lua.org/ftp/lua-$LUA_VERSION.tar.gz"
  verify "$TMP/lua.tar.gz" "$LUA_SHA256"
  tar -xzf "$TMP/lua.tar.gz" -C "$TMP"

  local target="linux"
  [[ "$OS" == "macos" ]] && target="macosx"

  echo "Compilando Lua $LUA_VERSION ($target)..."
  make -C "$TMP/lua-$LUA_VERSION" "$target" >/dev/null
  make -C "$TMP/lua-$LUA_VERSION" install INSTALL_TOP="$PREFIX" >/dev/null
  echo "Instalado: $("$PREFIX/bin/lua" -v)"
}

# --- lua-language-server ---------------------------------------------------

install_lsp() {
  local share="$PREFIX/share/lua-language-server"
  if [[ -f "$share/.version" ]] && [[ "$(cat "$share/.version")" == "$LUALS_VERSION" ]]; then
    echo "lua-language-server $LUALS_VERSION ya está instalado en $share"
    return
  fi

  local platform="linux-$ARCH"
  [[ "$OS" == "macos" ]] && platform="darwin-$ARCH"
  local asset="lua-language-server-$LUALS_VERSION-$platform.tar.gz"

  echo "Descargando lua-language-server $LUALS_VERSION ($platform)..."
  curl -fSL --progress-bar -o "$TMP/$asset" \
    "https://github.com/LuaLS/lua-language-server/releases/download/$LUALS_VERSION/$asset"
  verify "$TMP/$asset" "$(luals_sha256 "$platform")"

  rm -rf "$share"
  mkdir -p "$share" "$PREFIX/bin"
  tar -xzf "$TMP/$asset" -C "$share"
  echo "$LUALS_VERSION" > "$share/.version"

  # LuaLS busca sus ficheros relativos a su ruta real, así que se lanza con un wrapper.
  cat > "$PREFIX/bin/lua-language-server" <<EOF
#!/bin/sh
exec "$share/bin/lua-language-server" "\$@"
EOF
  chmod 755 "$PREFIX/bin/lua-language-server"
  echo "Instalado: $PREFIX/bin/lua-language-server ($("$PREFIX/bin/lua-language-server" --version 2>/dev/null || echo "$LUALS_VERSION"))"
}

[[ $DO_LUA -eq 1 ]] && install_lua
[[ $DO_LSP -eq 1 ]] && install_lsp

case ":$PATH:" in
  *":$PREFIX/bin:"*) ;;
  *) echo
     echo "Aviso: $PREFIX/bin no está en tu PATH. Añade esto a tu ~/.bashrc o ~/.zshrc:"
     echo "  export PATH=\"$PREFIX/bin:\$PATH\"" ;;
esac
