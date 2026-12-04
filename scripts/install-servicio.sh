#!/usr/bin/env bash
# Instala el servidor como servicio de systemd (de usuario), para que esté
# siempre encendido en un servidor de casa (nazarick): arranca solo al
# encender el ordenador y se reinicia si falla. Ver docs/nazarick.md.
#
# Uso:
#   scripts/install-servicio.sh              # puerto 7878, desde la red de casa, con contraseña
#   scripts/install-servicio.sh --port 8080
#   scripts/install-servicio.sh --dry-run    # solo enseña lo que haría
#
# La contraseña se guarda en ~/.config/gamefroot-clon/password (permisos 600).
# Si no existe, la pregunta.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PORT=7878
DRY=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --port) PORT="${2:?falta el puerto}"; shift ;;
    --dry-run) DRY=true ;;
    -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; exit 1 ;;
  esac
  shift
done

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/gamefroot-clon"
PASSWORD_FILE="$CONF/password"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
BIN="$ROOT/server/target/release/gamefroot-server"

UNIT="[Unit]
Description=gamefroot.clon (editor de juegos)
After=network-online.target

[Service]
ExecStart=$BIN --host 0.0.0.0 --port $PORT --no-open --root $ROOT --password-file $PASSWORD_FILE
WorkingDirectory=$ROOT
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target"

if $DRY; then
  echo "Se compilaría: (cd server && cargo build --release)"
  echo "Se escribiría $UNIT_DIR/gamefroot.service:"
  echo "$UNIT"
  exit 0
fi

command -v cargo >/dev/null || { echo "Hace falta Rust (cargo): https://rustup.rs" >&2; exit 1; }
[[ -x "$ROOT/bin/usagi" ]] || { echo "Falta el motor: ejecuta antes scripts/install-usagi.sh" >&2; exit 1; }

echo "Compilando el servidor..."
(cd "$ROOT/server" && cargo build --release --quiet)

mkdir -p "$CONF"
chmod 700 "$CONF"
if [[ ! -s "$PASSWORD_FILE" ]]; then
  # De la terminal, no de stdin: con "curl ... | bash" (scripts/instalar.sh),
  # stdin es el propio script.
  read -rsp "Contraseña para entrar en el editor: " pw </dev/tty; echo
  [[ -n "$pw" ]] || { echo "La contraseña no puede estar vacía." >&2; exit 1; }
  (umask 077 && printf '%s\n' "$pw" > "$PASSWORD_FILE")
fi

mkdir -p "$UNIT_DIR"
echo "$UNIT" > "$UNIT_DIR/gamefroot.service"
systemctl --user daemon-reload
systemctl --user enable gamefroot.service
systemctl --user restart gamefroot.service   # arranca, o reinicia con lo recién compilado

# Sin esto, el servicio de usuario solo corre mientras hay una sesión abierta.
if [[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != "yes" ]]; then
  echo "Para que arranque al encender el ordenador sin iniciar sesión:"
  echo "  sudo loginctl enable-linger $USER"
fi

echo "Listo: http://$(hostname):$PORT  (estado: systemctl --user status gamefroot)"
