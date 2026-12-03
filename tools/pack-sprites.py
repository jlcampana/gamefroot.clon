#!/usr/bin/env python3
"""Empaqueta los personajes de games/<juego>/assets/anims/*.json en la
hoja de sprites del juego. Ver docs/tecnica/sprites-y-animacion.md.

Genera, dentro de games/<juego>/:
  assets/sprites/<personaje>.png   hoja propia de cada personaje
  src/data/anims/<personaje>.json  sus animaciones y anclaje, para el juego
  src/sprites.png                  todas las hojas apiladas (Usagi solo carga una)

Las imágenes generadas pueden contener sprites que no se pueden subir al repo:
lee el fichero de licencias de assets (docs/tecnica/licencias-de-assets.md).

Uso:
  tools/pack-sprites.py                 # si solo hay un juego en games/
  tools/pack-sprites.py --game game_poc

Dependencias: scripts/install-deps.sh pack-sprites
"""

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import menu
    import spritelib
except ImportError as e:
    sys.exit(f"Falta una dependencia ({e}). Ejecuta: scripts/install-deps.sh pack-sprites")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Empaqueta los sprites de un juego.")
    parser.add_argument("--game", help="carpeta dentro de games/ (por defecto, la única que haya)")
    args = parser.parse_args()
    try:
        name = spritelib.use_game(menu.pick_game(args.game))
        print(f"Juego: games/{name}")
        spritelib.pack_all()
    except (ValueError, FileNotFoundError) as e:
        sys.exit(f"Error: {e}")
