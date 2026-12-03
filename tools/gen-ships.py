#!/usr/bin/env python3
"""Genera los dibujos del matamarcianos (games/shmup), propios y de dominio
público (CC0): las naves (jugador, enemigos, torreta y nave nodriza) con sus
animaciones, y las baldosas del fondo (mar, arena, islas, rocas, nubes).

Como gen-tiles.py, todo se dibuja por código, así que siempre sale igual y
se puede retocar. Escribe:
  games/<juego>/assets/ships/<sprite>/*.png   fotogramas de cada nave
  games/<juego>/assets/anims/<sprite>.json    su definición (tools/spritelib.py)
  games/<juego>/assets/tiles/*.png            baldosas y decorados

Después, tools/pack-sprites.py --game <juego> los empaqueta en sprites.png.

La CAJA de colisión de una nave es más pequeña que su dibujo (en los
matamarcianos se perdona que una bala roce un ala). Para que el dibujo quede
centrado en la caja, el anclaje se calcula aquí: SHIPS[...]["box"] tiene que
ser el "size" del personaje (data/characters/<id>.json).

Uso:
  tools/gen-ships.py [--game shmup]
"""

import argparse
import json
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from PIL import Image, ImageDraw  # noqa: E402

import spritelib  # noqa: E402

TS = 32

# Paleta de Usagi (PICO-8), por nombre.
C = {
    "black": (0, 0, 0, 255), "dark_blue": (29, 43, 83, 255), "dark_purple": (126, 37, 83, 255),
    "dark_green": (0, 135, 81, 255), "brown": (171, 82, 54, 255), "dark_gray": (95, 87, 79, 255),
    "light_gray": (194, 195, 199, 255), "white": (255, 241, 232, 255), "red": (255, 0, 77, 255),
    "orange": (255, 163, 0, 255), "yellow": (255, 236, 39, 255), "green": (0, 228, 54, 255),
    "blue": (41, 173, 255, 255), "lavender": (131, 118, 156, 255), "pink": (255, 119, 168, 255),
    "peach": (255, 204, 170, 255),
}


def canvas(w, h):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def mirror(img):
    """Copia la mitad izquierda en la derecha (las naves son simétricas)."""
    w, h = img.size
    left = img.crop((0, 0, w // 2, h))
    img.alpha_composite(left.transpose(Image.FLIP_LEFT_RIGHT), (w - w // 2, 0))
    return img


def outline(img, color=C["black"]):
    """Borde de 1 px alrededor de lo opaco: se lee sobre cualquier fondo."""
    w, h = img.size
    src = img.load()
    out = img.copy()
    px = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3]:
                    px[x, y] = color
                    break
    return out


# --- Naves --------------------------------------------------------------------

def player_ship(flame, lean=0):
    """Nave del jugador, mirando hacia arriba. lean: -1 / 1 = inclinada (un
    ala más corta)."""
    w, h = 40, 44
    img, d = canvas(w, h)
    cx = w // 2
    # Llama del motor (dos tamaños: parpadea).
    fl = 6 if flame else 3
    d.polygon([(cx - 4, 34), (cx + 3, 34), (cx, 34 + fl + 3)], fill=C["orange"])
    d.polygon([(cx - 2, 34), (cx + 1, 34), (cx, 34 + fl)], fill=C["yellow"])
    # Alas.
    d.polygon([(cx - 1, 14), (2, 28), (2, 32), (cx - 1, 30)], fill=C["light_gray"])
    d.polygon([(4, 28), (cx - 1, 26), (cx - 1, 30), (4, 32)], fill=C["blue"])
    # Fuselaje y cabina.
    d.polygon([(cx - 1, 0), (cx - 6, 14), (cx - 6, 34), (cx - 1, 36)], fill=C["white"])
    d.rectangle([cx - 6, 30, cx - 1, 34], fill=C["light_gray"])
    d.polygon([(cx - 1, 8), (cx - 4, 14), (cx - 4, 20), (cx - 1, 21)], fill=C["blue"])
    d.point((cx - 3, 13), fill=C["white"])
    img = mirror(img)
    if lean:
        # Inclinada: el ala del lado al que gira, más estrecha.
        side = (0, 0, cx - 6, h) if lean < 0 else (cx + 6, 0, w, h)
        part = img.crop(side)
        img.paste((0, 0, 0, 0), side)
        part = part.resize((max(1, part.width * 2 // 3), part.height), Image.NEAREST)
        img.alpha_composite(part, (cx - 6 - part.width, 0) if lean < 0 else (cx + 6, 0))
    return outline(img)


def wasp(frame):
    """Avispa: nave pequeña y rápida, mirando hacia abajo."""
    w, h = 32, 28
    img, d = canvas(w, h)
    cx = w // 2
    wing = 4 if frame else 0
    d.polygon([(cx - 1, 6), (2, 4 + wing), (4, 16), (cx - 1, 14)], fill=C["light_gray"])
    d.ellipse([cx - 6, 2, cx + 5, 22], fill=C["yellow"])
    for y in (8, 13, 18):
        d.line([cx - 6, y, cx + 5, y], fill=C["black"], width=2)
    d.polygon([(cx - 2, 22), (cx + 1, 22), (cx - 1, 27)], fill=C["orange"])
    d.ellipse([cx - 4, 3, cx - 1, 7], fill=C["red"])
    return outline(mirror(img))


def bumblebee(frame):
    """Abejorro: más grande y lento, con dos cañones."""
    w, h = 48, 40
    img, d = canvas(w, h)
    cx = w // 2
    wing = 3 if frame else 0
    d.polygon([(cx - 1, 8), (1, 6 + wing), (3, 24), (cx - 1, 20)], fill=C["lavender"])
    d.rectangle([cx - 14, 22, cx - 10, 36], fill=C["dark_gray"])
    d.ellipse([cx - 10, 2, cx + 9, 32], fill=C["orange"])
    for y in (10, 17, 24):
        d.line([cx - 10, y, cx + 9, y], fill=C["brown"], width=3)
    d.ellipse([cx - 7, 4, cx - 2, 10], fill=C["red"])
    d.point((cx - 6, 5), fill=C["white"])
    return outline(mirror(img))


def turret_base():
    """Torreta: una base redonda (el cañón lo dibuja el juego, apuntando)."""
    w, h = 40, 40
    img, d = canvas(w, h)
    d.ellipse([2, 2, w - 3, h - 3], fill=C["dark_gray"])
    d.ellipse([7, 7, w - 8, h - 8], fill=C["light_gray"])
    d.ellipse([13, 13, w - 14, h - 14], fill=C["dark_gray"])
    for x, y in ((6, 19), (33, 19), (19, 6), (19, 33)):
        d.rectangle([x - 1, y - 1, x + 1, y + 1], fill=C["black"])
    return outline(img)


def mothership(frame):
    """Nave nodriza: el jefe del final."""
    w, h = 120, 104
    img, d = canvas(w, h)
    cx = w // 2
    d.polygon([(cx - 1, 8), (4, 40), (10, 70), (cx - 1, 60)], fill=C["dark_purple"])
    d.polygon([(cx - 1, 0), (cx - 30, 20), (cx - 34, 76), (cx - 1, 96)], fill=C["lavender"])
    d.polygon([(cx - 1, 14), (cx - 20, 28), (cx - 22, 66), (cx - 1, 80)], fill=C["dark_purple"])
    d.rectangle([cx - 46, 56, cx - 38, 84], fill=C["dark_gray"])
    d.rectangle([cx - 44, 84, cx - 40, 90], fill=C["red" if frame else "orange"])
    d.ellipse([cx - 12, 34, cx + 11, 58], fill=C["red" if frame else "pink"])
    d.ellipse([cx - 6, 40, cx + 5, 52], fill=C["yellow" if frame else "white"])
    for k in range(4):
        d.rectangle([cx - 30 + k * 4, 22 + k * 12, cx - 28 + k * 4, 26 + k * 12], fill=C["blue"])
    # Dibujada con la proa arriba; los enemigos miran hacia abajo.
    return outline(mirror(img)).transpose(Image.FLIP_TOP_BOTTOM)


# Sprite -> (animaciones {nombre: [fotogramas]}, fps, caja de colisión del personaje).
SHIPS = {
    "nave": ({"idle": [player_ship(0), player_ship(1)], "left": [player_ship(1, -1)],
              "right": [player_ship(1, 1)]}, 12, (20, 24)),
    "avispa": ({"idle": [wasp(0), wasp(1)]}, 14, (24, 20)),
    "abejorro": ({"idle": [bumblebee(0), bumblebee(1)]}, 8, (36, 30)),
    "torreta": ({"idle": [turret_base()]}, 1, (36, 36)),
    "nodriza": ({"idle": [mothership(0), mothership(1)]}, 3, (104, 88)),
}


def write_ships(game_dir, cell):
    for name, (anims, fps, box) in SHIPS.items():
        folder = game_dir / "assets/ships" / name
        folder.mkdir(parents=True, exist_ok=True)
        animations = {}
        for anim, frames in anims.items():
            refs = []
            for i, img in enumerate(frames):
                file = f"{anim}_{i + 1}.png"
                img.save(folder / file)
                refs.append({"file": file})
            animations[anim] = {"fps": fps, "loop": True, "frames": refs}
        ref = anims["idle"][0]
        # El dibujo va centrado y apoyado abajo en su celda; el anclaje (los
        # "pies" de la caja) sube la mitad de lo que el dibujo es más alto
        # que la caja: así el dibujo queda centrado en ella.
        anchor = {"x": cell // 2, "y": cell - (ref.height - box[1]) // 2}
        definition = {"source": f"assets/ships/{name}", "scale": 1, "anchor": anchor,
                      "preview_box": {"w": box[0], "h": box[1]}, "animations": animations}
        out = game_dir / "assets/anims" / f"{name}.json"
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(definition, indent=2, ensure_ascii=False) + "\n")


# --- Fondo --------------------------------------------------------------------

def water(base, dark, light, seed):
    """Agua: base con olitas (rayas cortas claras y oscuras)."""
    rnd = random.Random(seed)
    img, d = canvas(TS, TS)
    d.rectangle([0, 0, TS - 1, TS - 1], fill=base)
    for _ in range(6):
        x, y = rnd.randrange(TS), rnd.randrange(TS)
        d.line([x, y, (x + rnd.randint(3, 7)) % TS, y], fill=light if rnd.random() < 0.6 else dark)
    return img


def speckle(base, dark, light, seed, density=0.2):
    rnd = random.Random(seed)
    img = Image.new("RGBA", (TS, TS), base)
    px = img.load()
    for y in range(TS):
        for x in range(TS):
            r = rnd.random()
            if r < density / 2:
                px[x, y] = dark
            elif r < density:
                px[x, y] = light
    return img


def rock_tiles():
    fill = speckle(C["dark_gray"], (70, 64, 58, 255), C["lavender"], seed=31, density=0.3)
    top = fill.copy()
    d = ImageDraw.Draw(top)
    d.rectangle([0, 0, TS - 1, 3], fill=C["light_gray"])
    return {"rock_top": top, "rock_fill": fill}


def cloud():
    rnd = random.Random(41)
    img, d = canvas(96, 48)
    for _ in range(9):
        x, y, r = rnd.randint(14, 70), rnd.randint(14, 30), rnd.randint(10, 18)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 241, 232, 200))
    return img


def palm():
    img, d = canvas(32, 48)
    d.line([16, 47, 14, 20], fill=C["brown"], width=4)
    for dx, dy in ((-12, -4), (12, -4), (-9, 6), (9, 6), (0, -10)):
        d.line([14, 18, 14 + dx, 18 + dy], fill=C["dark_green"], width=4)
    return img


def capsule(color, letter):
    """Objeto que se coge: una cápsula con una letra (P = arma, B = bomba)."""
    img, d = canvas(24, 24)
    d.ellipse([1, 4, 22, 19], fill=color, outline=C["white"])
    d.ellipse([5, 6, 12, 10], fill=C["white"])
    font_px = {"P": ["###.", "#..#", "###.", "#...", "#..."], "B": ["###.", "#..#", "###.", "#..#", "###."]}[letter]
    for y, row in enumerate(font_px):
        for x, ch in enumerate(row):
            if ch == "#":
                d.rectangle([9 + x * 2, 8 + y * 2, 10 + x * 2, 9 + y * 2], fill=C["black"])
    return outline(img)


def tiles():
    t = {
        "floor_sea": water(C["blue"], (30, 140, 220, 255), (120, 210, 255, 255), seed=21),
        "floor_deep": water(C["dark_blue"], (20, 30, 64, 255), (60, 80, 140, 255), seed=22),
        "floor_sand": speckle(C["peach"], (230, 170, 130, 255), C["white"], seed=23),
        "floor_island": speckle(C["green"], C["dark_green"], (120, 240, 120, 255), seed=24),
        "cloud": cloud(),
        "palm": palm(),
        "item_power": capsule(C["red"], "P"),
        "item_bomb": capsule(C["blue"], "B"),
    }
    t.update(rock_tiles())
    return t


ELEMENTS = {
    "_doc": "Catálogo de elementos de nivel de este juego (lo empaqueta tools/pack-sprites.py). Dibujos de tools/gen-ships.py (CC0).",
    "tile_size": TS,
    "terrains": {"rock": {"label": "Roca", "top": "tiles/rock_top.png", "fill": "tiles/rock_fill.png"}},
    "platforms": {},
    "blocks": {},
    "floors": {
        "sea": {"label": "Mar", "image": "tiles/floor_sea.png"},
        "deep": {"label": "Mar profundo", "image": "tiles/floor_deep.png"},
        "sand": {"label": "Arena", "image": "tiles/floor_sand.png"},
        "island": {"label": "Isla", "image": "tiles/floor_island.png"},
    },
    "decor": {
        "cloud": {"label": "Nube", "image": "tiles/cloud.png"},
        "palm": {"label": "Palmera", "image": "tiles/palm.png"},
        "item_power": {"label": "Mejora de arma (dibujo)", "image": "tiles/item_power.png"},
        "item_bomb": {"label": "Bomba (dibujo)", "image": "tiles/item_bomb.png"},
    },
    "objects": {
        "power": {"label": "Mejora de arma", "w": 24, "h": 24, "decor": "item_power", "pickup": "power"},
        "bomb": {"label": "Bomba", "w": 24, "h": 24, "decor": "item_bomb", "pickup": "bomb"},
    },
}


def main():
    parser = argparse.ArgumentParser(description="Genera las naves y el fondo del matamarcianos (CC0).")
    parser.add_argument("--game", default="shmup", help="carpeta dentro de games/ (por defecto shmup)")
    args = parser.parse_args()
    try:
        spritelib.use_game(args.game)
    except ValueError as e:
        sys.exit(f"Error: {e}")
    cell = spritelib.sprite_size()
    biggest = max(img.width for anims, _, _ in SHIPS.values() for fr in anims.values() for img in fr)
    if biggest > cell:
        sys.exit(f"Error: hay naves de {biggest} px y sprite_size es {cell}: súbelo en src/usagi.conf")
    write_ships(spritelib.GAME_DIR, cell)
    out = spritelib.GAME_DIR / "assets/tiles"
    out.mkdir(parents=True, exist_ok=True)
    for name, img in tiles().items():
        img.save(out / f"{name}.png")
    (spritelib.GAME_DIR / "assets/elements.json").write_text(json.dumps(ELEMENTS, indent=2, ensure_ascii=False) + "\n")
    print(f"Naves en {(spritelib.GAME_DIR / 'assets/ships').relative_to(spritelib.ROOT)}/, "
          f"fondo en {out.relative_to(spritelib.ROOT)}/")


if __name__ == "__main__":
    main()
