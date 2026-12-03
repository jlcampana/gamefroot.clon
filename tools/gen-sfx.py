#!/usr/bin/env python3
"""Los efectos de sonido del juego, propios (CC0) y hechos por código
(tools/sfxlib.py, al estilo de sfxr). Ver docs/tecnica/sonidos.md.

Cada sonido es un JSON con sus parámetros en games/<juego>/assets/sfx/
(el "original", que retoca tools/sfx-editor.py) y su .wav en
games/<juego>/src/sfx/ (lo que carga Usagi: sfx.play("jump") suena
src/sfx/jump.wav).

  tools/gen-sfx.py --game game_poc            # crea los que falten y genera todos los .wav
  tools/gen-sfx.py --game game_poc --reset    # vuelve a los sonidos de partida (pisa los JSON)
  tools/gen-sfx.py --list                     # los sonidos que pide el código y para qué

Los sonidos de partida (SOUNDS) son los que pide el core: si el código
empieza a pedir uno nuevo, se añade aquí (tests/sync/check_sfx.py lo
comprueba).
"""

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sfxlib  # noqa: E402
import menu  # noqa: E402
import spritelib  # noqa: E402

# nombre -> (para qué, preset, semilla, retoques)
SOUNDS = {
    "jump": ("saltar", "jump", 3, {}),
    "shoot": ("disparar (jugador)", "shoot", 5, {}),
    "enemy_shoot": ("disparo de un enemigo", "shoot", 11, {"freq": 420, "wave": "saw", "volume": 0.3}),
    "hit": ("una bala da a un enemigo (sin matarlo)", "hit", 2, {}),
    "hurt": ("el jugador recibe un golpe", "hit", 7, {"wave": "saw", "slide": -3, "decay": 0.28, "volume": 0.6}),
    "explode": ("un enemigo muere", "explosion", 1, {}),
    "bomb": ("una bomba (matamarcianos)", "explosion", 4, {"decay": 1.1, "punch": 0.9, "volume": 0.8}),
    "pickup": ("coger un objeto (mapa, llave, mejora...)", "powerup", 2, {"sustain": 0.08, "decay": 0.15}),
    "coin": ("coger una moneda", "coin", 1, {}),
    "eat": ("comer una ración", "powerup", 12, {"wave": "triangle", "freq": 200, "slide": 1.5, "vib_depth": 0.15,
                                               "vib_speed": 14}),
    "door": ("una puerta se abre", "hit", 21, {"wave": "noise", "freq": 90, "slide": 0, "sustain": 0.25,
                                               "decay": 0.25, "lowpass": 0.15, "volume": 0.7}),
    "spawn": ("aparece un enemigo", "powerup", 31, {"slide": -2.5, "freq": 900, "vib_depth": 0.2, "vib_speed": 25}),
    "shop": ("abrir la tienda", "coin", 5, {"arp_mult": 1.25}),
    "buy": ("comprar", "coin", 8, {"repeat": 2, "sustain": 0.03, "decay": 0.08}),
    "error": ("no se puede (sin monedas, mapa lleno...)", "blip", 4, {"wave": "square", "freq": 160, "duty": 0.5,
                                                                     "repeat": 2, "sustain": 0.05, "decay": 0.04}),
    "select": ("cambiar de objeto en el inventario", "blip", 3, {}),
    "mark": ("poner una marca en el mapa", "blip", 9, {"freq": 1400, "decay": 0.08}),
    "save": ("partida guardada", "powerup", 9, {"vib_depth": 0.06, "vib_speed": 8, "decay": 0.4}),
    "rest": ("descansar en un banco", "powerup", 14, {"wave": "sine", "freq": 600, "slide": -1, "sustain": 0.2,
                                                     "decay": 0.5, "volume": 0.4}),
    "phase": ("un jefe cambia de fase", "explosion", 17, {"wave": "saw", "freq": 140, "slide": -0.6,
                                                         "vib_depth": 0.25, "vib_speed": 9, "lowpass": 1}),
    "trap": ("salta una trampa (disparador)", "shoot", 23, {"freq": 1600, "slide": -6, "repeat": 3,
                                                           "sustain": 0.02, "decay": 0.05}),
    "radio": ("llamada por radio (cinemática)", "blip", 6, {"freq": 1050, "repeat": 3, "sustain": 0.06,
                                                          "decay": 0.06, "volume": 0.35}),
}


def starting(name):
    """Los parámetros de partida de un sonido."""
    _, kind, seed, tweaks = SOUNDS[name]
    p = sfxlib.preset(kind, seed)
    p.update(tweaks)
    return p


def sfx_dirs():
    return spritelib.GAME_DIR / "assets/sfx", spritelib.GAME_DIR / "src/sfx"


def render_one(name, p, out_dir):
    sfxlib.write_wav(out_dir / f"{name}.wav", sfxlib.render(p))


def main():
    parser = argparse.ArgumentParser(description="Efectos de sonido del juego (CC0, hechos por código).")
    parser.add_argument("--game", help="carpeta dentro de games/")
    parser.add_argument("--reset", action="store_true", help="vuelve a los sonidos de partida (pisa los JSON)")
    parser.add_argument("--list", action="store_true", help="lista los sonidos que pide el código")
    args = parser.parse_args()
    if args.list:
        for name, (what, *_rest) in SOUNDS.items():
            print(f"  {name:12} {what}")
        return
    try:
        game = spritelib.use_game(menu.pick_game(args.game))
    except ValueError as e:
        sys.exit(f"Error: {e}")
    src, out = sfx_dirs()
    src.mkdir(parents=True, exist_ok=True)
    created = 0
    for name in SOUNDS:
        path = src / f"{name}.json"
        if args.reset or not path.exists():
            path.write_text(json.dumps(starting(name), indent=2) + "\n")
            created += 1
    total = 0
    for path in sorted(src.glob("*.json")):
        render_one(path.stem, json.loads(path.read_text()), out)
        total += 1
    print(f"Sonidos de games/{game}: {created} nuevos, {total} .wav en {out.relative_to(spritelib.ROOT)}/")


if __name__ == "__main__":
    main()
