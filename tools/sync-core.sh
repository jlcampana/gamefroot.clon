#!/usr/bin/env bash
# Copia la librería común core/ dentro de cada juego (games/<juego>/src/core/)
# y sus shaders (core/shaders/core_*.fs -> games/<juego>/src/shaders/).
#
# Usagi solo puede cargar código que esté DENTRO de la carpeta del juego, y
# al exportar no sigue enlaces simbólicos. Por eso core/ se copia. La copia
# está en .gitignore: el original es core/ y es el único que se edita.
#
# Uso:
#   tools/sync-core.sh             # todos los juegos
#   tools/sync-core.sh game_poc    # solo uno
#   tools/sync-core.sh --quiet ... # sin mensajes (lo usa tools/dev.sh)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QUIET=0
GAMES=()
for arg in "$@"; do
  case "$arg" in
    --quiet) QUIET=1 ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) GAMES+=("$arg") ;;
  esac
done
if [[ ${#GAMES[@]} -eq 0 ]]; then
  for d in "$ROOT"/games/*/src; do
    [[ -d "$d" ]] && GAMES+=("$(basename "$(dirname "$d")")")
  done
fi

for game in "${GAMES[@]}"; do
  src="$ROOT/games/$game/src"
  if [[ ! -d "$src" ]]; then
    echo "No existe games/$game/src" >&2
    exit 1
  fi
  dest="$src/core"
  mkdir -p "$dest"
  changed=0
  # Copia lo nuevo o modificado (compara contenido, no fechas).
  while IFS= read -r -d '' file; do
    rel="${file#"$ROOT/core/"}"
    mkdir -p "$dest/$(dirname "$rel")"
    if ! cmp -s "$file" "$dest/$rel"; then
      cp "$file" "$dest/$rel"
      changed=1
      [[ $QUIET -eq 1 ]] || echo "  $game: core/$rel"
    fi
  done < <(find "$ROOT/core" -type f -name '*.lua' -print0)
  # Borra lo que ya no existe en core/.
  while IFS= read -r -d '' file; do
    rel="${file#"$dest/"}"
    if [[ ! -f "$ROOT/core/$rel" ]]; then
      rm "$file"
      changed=1
      [[ $QUIET -eq 1 ]] || echo "  $game: eliminado core/$rel"
    fi
  done < <(find "$dest" -type f -name '*.lua' -print0)
  # Shaders comunes (core/shaders/core_*.fs) -> src/shaders/: Usagi los busca
  # ahí. También están en .gitignore (games/*/src/shaders/core_*).
  if [[ -d "$ROOT/core/shaders" ]]; then
    mkdir -p "$src/shaders"
    for file in "$ROOT"/core/shaders/core_*.fs; do
      [[ -f "$file" ]] || continue
      if ! cmp -s "$file" "$src/shaders/$(basename "$file")"; then
        cp "$file" "$src/shaders/"
        changed=1
        [[ $QUIET -eq 1 ]] || echo "  $game: shaders/$(basename "$file")"
      fi
    done
  fi
  if [[ $QUIET -eq 0 && $changed -eq 0 ]]; then
    echo "  $game: core al día"
  fi
done
