#!/usr/bin/env bash
# Arranca un juego en modo desarrollo (recarga en vivo) manteniendo su copia
# de core/ sincronizada: si editas un archivo de core/ con el juego abierto,
# se copia al juego en menos de un segundo y Usagi lo recarga.
#
# Uso:
#   tools/dev.sh [juego] [opciones]
#
# Opciones:
#   --debug          empieza con el modo debug activado (cajas, coordenadas,
#                    estados, visión...); en el juego se alterna con F1 y F2
#                    abre su menú de opciones
#   --god            (con --debug) invencible
#   --slow N         (con --debug) velocidad del juego, p. ej. 0.5 o 0.25
#   --level NOMBRE   empieza directamente en el nivel data/levels/NOMBRE.json
#   --world NOMBRE   empieza directamente en el mundo data/worlds/NOMBRE.json
#   --run            sin recarga en vivo (usagi run)
#
# Usagi no lee argumentos de la línea de comandos: las opciones se pasan al
# juego escribiendo games/<juego>/src/data/dev.json, que se borra al cerrar.
# Solo se leen en modo desarrollo (usagi.IS_DEV), nunca en un juego exportado.
#
# Sin juego ni opciones, desde una terminal, pregunta con un menú: el juego,
# cómo arrancarlo (normal, debug, invencible...) y el nivel o mundo.
#
# Ejemplos:
#   tools/dev.sh                          # menú (o el único juego de games/)
#   tools/dev.sh game_poc --debug
#   tools/dev.sh game_poc --level level1 --debug
#   tools/dev.sh game_poc --debug --god --slow 0.5
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ASK=false
[[ $# -eq 0 && -t 0 && -t 1 ]] && ASK=true
GAME=""
MODE="dev"
DEBUG=false
LEVEL=""
WORLD=""
GOD=false
SLOW=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --debug) DEBUG=true ;;
    --god) GOD=true ;;
    --slow) SLOW="${2:?falta la velocidad, p. ej. 0.5}"; shift ;;
    --level) LEVEL="${2:?falta el nombre del nivel}"; shift ;;
    --world) WORLD="${2:?falta el nombre del mundo}"; shift ;;
    --run) MODE="run" ;;
    -h|--help) sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "Opción desconocida: $1" >&2; exit 1 ;;
    *) GAME="$1" ;;
  esac
  shift
done

# menu "pregunta" opción... -> REPLY = la opción elegida (lista numerada).
menu() {
  local title="$1"; shift
  echo
  echo "$title"
  local i=1
  for o in "$@"; do printf '  %2d) %s\n' "$i" "$o"; i=$((i + 1)); done
  while true; do
    read -r -p "Número (q para salir): " REPLY || exit 1
    [[ "$REPLY" == q ]] && { echo "Cancelado."; exit 1; }
    if [[ "$REPLY" =~ ^[0-9]+$ ]] && (( REPLY >= 1 && REPLY <= $# )); then
      REPLY="${!REPLY}"
      return
    fi
    echo "  Escribe un número del 1 al $#."
  done
}

# Nombres de los .json de una carpeta (sin index.json).
names_in() {
  local f
  for f in "$1"/*.json; do
    [[ -f "$f" && "$(basename "$f")" != index.json ]] && basename "$f" .json
  done
}

if [[ -z "$GAME" ]]; then
  games=()
  for d in "$ROOT"/games/*/src; do [[ -d "$d" ]] && games+=("$(basename "$(dirname "$d")")"); done
  if $ASK && [[ ${#games[@]} -gt 1 ]]; then
    menu "¿Con qué juego?" "${games[@]}"
    games=("$REPLY")
  fi
  if [[ ${#games[@]} -ne 1 ]]; then
    echo "Indica el juego: tools/dev.sh <juego> (disponibles: ${games[*]-ninguno})" >&2
    exit 1
  fi
  GAME="${games[0]}"
fi

SRC="$ROOT/games/$GAME/src"
if [[ ! -d "$SRC" ]]; then
  echo "No existe games/$GAME/src" >&2
  exit 1
fi

if $ASK; then
  menu "¿Cómo lo arranco?" "normal" "con debug (F1 cajas, F2 opciones)" "con debug e invencible" \
    "con debug, invencible y a cámara lenta (0.5)" "sin recarga en vivo (como el juego terminado)"
  case "$REPLY" in
    "con debug"*) DEBUG=true ;;&
    *invencible*) GOD=true ;;&
    *lenta*) SLOW=0.5 ;;
    "sin recarga"*) MODE="run" ;;
  esac
  mapfile -t levels < <(names_in "$SRC/data/levels")
  mapfile -t worlds < <(names_in "$SRC/data/worlds")
  if [[ ${#levels[@]} -gt 0 || ${#worlds[@]} -gt 0 ]]; then
    opts=("desde el título")
    for w in "${worlds[@]}"; do opts+=("mundo $w"); done
    for l in "${levels[@]}"; do opts+=("nivel $l"); done
    menu "¿Dónde empiezo?" "${opts[@]}"
    case "$REPLY" in
      "mundo "*) WORLD="${REPLY#mundo }" ;;
      "nivel "*) LEVEL="${REPLY#nivel }" ;;
    esac
  fi
  echo
  echo "La próxima vez, directamente: tools/dev.sh $GAME$($DEBUG && echo " --debug")$($GOD && echo " --god")$([[ $SLOW != 1 ]] && echo " --slow $SLOW")$([[ $MODE == run ]] && echo " --run")${LEVEL:+ --level $LEVEL}${WORLD:+ --world $WORLD}"
fi
if [[ ! -x "$ROOT/bin/usagi" ]]; then
  echo "Falta el motor: ejecuta scripts/install-usagi.sh" >&2
  exit 1
fi

"$ROOT/tools/sync-core.sh" "$GAME"

# Opciones para el juego (data/dev.json). Se escriben siempre para que no
# quede uno viejo de otra ejecución.
DEV_JSON="$SRC/data/dev.json"
mkdir -p "$SRC/data"
LEVEL_JSON=""
[[ -n "$LEVEL" ]] && LEVEL_JSON=", \"level\": \"$LEVEL\""
[[ -n "$WORLD" ]] && LEVEL_JSON="$LEVEL_JSON, \"world\": \"$WORLD\""
printf '{"debug": %s, "god": %s, "slow": %s%s}\n' "$DEBUG" "$GOD" "$SLOW" "$LEVEL_JSON" > "$DEV_JSON"

# Vigilante: vuelve a sincronizar core/ cada medio segundo mientras el juego está abierto.
(
  while sleep 0.5; do
    "$ROOT/tools/sync-core.sh" --quiet "$GAME" || true
  done
) &
WATCHER=$!
trap 'kill $WATCHER 2>/dev/null || true; rm -f "$DEV_JSON"' EXIT

"$ROOT/bin/usagi" "$MODE" "$SRC"
