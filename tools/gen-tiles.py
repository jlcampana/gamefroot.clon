#!/usr/bin/env python3
"""Genera un juego de baldosas y decorados de pixel art propio (dominio
público, CC0) para los niveles: terrenos, plataformas, bloques, suelos
pisables (vista desde arriba) y decorados; y las imágenes CC0 de las
cinemáticas (retratos e ilustraciones) en assets/images/.

Los dibujos se hacen por código (con ruido determinista), así que el
resultado es siempre el mismo y se puede regenerar o retocar los colores.
Las pendientes NO se dibujan aquí: tools/spritelib.py las calcula deformando
las baldosas de terreno al empaquetar (ver docs/tecnica/niveles.md).

Uso:
  tools/gen-tiles.py [--game game_poc]     # escribe games/<juego>/assets/tiles/*.png
"""

import argparse
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from PIL import Image, ImageDraw  # noqa: E402

import menu  # noqa: E402
import spritelib  # noqa: E402

TS = 32  # tamaño de baldosa


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + (255,)


def noise_tile(base, dark, light, seed, density=0.18):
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


def terrain(name, top_color, top_dark, body, body_dark, body_light, seed, band=8):
    """Terreno: 'fill' (interior) y 'top' (con la capa superior, p. ej. hierba)."""
    fill = noise_tile(body, body_dark, body_light, seed)
    top = fill.copy()
    rnd = random.Random(seed + 1)
    px = top.load()
    for x in range(TS):
        depth = band + rnd.choice((-1, 0, 0, 1, 2))
        for y in range(depth):
            px[x, y] = top_dark if (y == depth - 1 or rnd.random() < 0.15) else top_color
        if rnd.random() < 0.3:  # brizna o reborde que sobresale un poco
            px[x, 0] = shade(top_color, 1.15)
    return {f"{name}_top": top, f"{name}_fill": fill}


def bricks(base, mortar, seed, h=8, w=16):
    rnd = random.Random(seed)
    img = Image.new("RGBA", (TS, TS), mortar)
    d = ImageDraw.Draw(img)
    for row in range(TS // h):
        off = (w // 2) if row % 2 else 0
        for col in range(-1, TS // w + 1):
            x0 = col * w + off
            c = shade(base, 0.85 + rnd.random() * 0.3)
            d.rectangle([x0 + 1, row * h + 1, x0 + w - 1, row * h + h - 1], fill=c)
            d.line([x0 + 1, row * h + 1, x0 + w - 2, row * h + 1], fill=shade(c, 1.2))
    return img


def platform_wood():
    img = Image.new("RGBA", (TS, TS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, TS - 1, 9], fill=(150, 98, 52, 255))
    d.line([0, 0, TS - 1, 0], fill=(196, 138, 80, 255))
    d.line([0, 9, TS - 1, 9], fill=(92, 58, 30, 255))
    for x in (7, 23):
        d.point((x, 4), fill=(70, 44, 22, 255))
    d.rectangle([3, 10, 6, 20], fill=(110, 70, 36, 255))        # soportes
    d.rectangle([TS - 7, 10, TS - 4, 20], fill=(110, 70, 36, 255))
    return img


def crate():
    img = Image.new("RGBA", (TS, TS), (166, 112, 58, 255))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, TS - 1, TS - 1], outline=(94, 58, 28, 255), width=3)
    d.line([3, 3, TS - 4, TS - 4], fill=(110, 70, 36, 255), width=3)
    d.line([3, TS - 4, TS - 4, 3], fill=(110, 70, 36, 255), width=3)
    d.line([1, 1, TS - 2, 1], fill=(206, 150, 90, 255))
    return img


def flagstones(base, gap, seed):
    """Suelo de losas (vista desde arriba): 4 losas por baldosa, cada una con
    un tono un poco distinto, separadas por juntas."""
    rnd = random.Random(seed)
    img = Image.new("RGBA", (TS, TS), gap)
    d = ImageDraw.Draw(img)
    half = TS // 2
    for y0 in (0, half):
        for x0 in (0, half):
            c = shade(base, 0.9 + rnd.random() * 0.2)
            d.rectangle([x0 + 1, y0 + 1, x0 + half - 1, y0 + half - 1], fill=c)
            d.line([x0 + 1, y0 + 1, x0 + half - 2, y0 + 1], fill=shade(c, 1.12))
            d.line([x0 + 1, y0 + half - 1, x0 + half - 1, y0 + half - 1], fill=shade(c, 0.85))
    return img


def planks(base, seed, h=8):
    """Suelo de tablones de madera (vista desde arriba)."""
    rnd = random.Random(seed)
    img = Image.new("RGBA", (TS, TS), base)
    d = ImageDraw.Draw(img)
    for row in range(TS // h):
        c = shade(base, 0.88 + rnd.random() * 0.24)
        d.rectangle([0, row * h, TS - 1, row * h + h - 2], fill=c)
        d.line([0, row * h + h - 1, TS - 1, row * h + h - 1], fill=shade(base, 0.6))
        cut = rnd.randrange(4, TS - 4)
        d.line([cut, row * h, cut, row * h + h - 2], fill=shade(base, 0.6))
        d.point((rnd.randrange(TS), row * h + 3), fill=shade(c, 0.7))
    return img


def cloud():
    img = Image.new("RGBA", (96, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for cx, cy, r in ((26, 30, 16), (48, 22, 20), (70, 30, 15), (48, 34, 14)):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 244, 232, 255))
    d.rectangle([12, 34, 84, 44], fill=(255, 244, 232, 255))
    d.line([14, 44, 82, 44], fill=(200, 210, 230, 255), width=2)
    return img


def mountain():
    img = Image.new("RGBA", (256, 160), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(0, 159), (90, 20), (150, 100), (190, 60), (255, 159)], fill=(118, 98, 168, 255))
    d.polygon([(90, 20), (72, 48), (84, 44), (96, 54), (108, 40)], fill=(240, 240, 255, 255))
    d.polygon([(90, 20), (150, 100), (130, 159), (110, 159)], fill=(98, 80, 146, 255))
    return img


def hill():
    img = Image.new("RGBA", (192, 96), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([0, 8, 191, 190], fill=(0, 135, 81, 255))
    d.ellipse([30, 20, 70, 40], fill=(0, 160, 96, 255))
    return img


def tree():
    img = Image.new("RGBA", (64, 96), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([28, 56, 36, 95], fill=(110, 70, 36, 255))
    for cx, cy, r in ((32, 36, 26), (20, 46, 16), (44, 46, 16), (32, 20, 18)):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(0, 135, 81, 255))
    d.ellipse([22, 14, 34, 24], fill=(0, 170, 100, 255))
    return img


def bush():
    img = Image.new("RGBA", (64, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for cx, cy, r in ((16, 22, 12), (32, 16, 15), (48, 22, 12)):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(0, 150, 88, 255))
    d.rectangle([4, 22, 60, 31], fill=(0, 150, 88, 255))
    return img


def flag():
    img = Image.new("RGBA", (48, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([6, 8, 9, 127], fill=(200, 200, 210, 255))
    d.ellipse([3, 2, 12, 11], fill=(255, 210, 60, 255))
    d.polygon([(10, 14), (46, 26), (10, 38)], fill=(230, 50, 70, 255))
    d.rectangle([0, 120, 16, 127], fill=(120, 120, 130, 255))
    return img


def map_scroll():
    """Objeto "mapa del nivel": un pergamino enrollado."""
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([6, 8, 25, 25], fill=(240, 220, 170, 255), outline=(150, 110, 60, 255))
    d.ellipse([3, 5, 9, 11], fill=(200, 160, 100, 255))
    d.ellipse([22, 22, 28, 28], fill=(200, 160, 100, 255))
    d.line([10, 13, 21, 13], fill=(170, 130, 80, 255))
    d.line([10, 17, 18, 17], fill=(170, 130, 80, 255))
    d.line([12, 21, 21, 21], fill=(255, 0, 77, 255), width=2)
    return img


def compass():
    """Objeto "brújula"."""
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([4, 4, 27, 27], fill=(255, 210, 60, 255), outline=(150, 110, 30, 255), width=2)
    d.ellipse([8, 8, 23, 23], fill=(240, 240, 255, 255))
    d.polygon([(16, 9), (19, 16), (13, 16)], fill=(255, 0, 77, 255))
    d.polygon([(16, 23), (19, 16), (13, 16)], fill=(95, 87, 79, 255))
    return img


def bench():
    """Banco para descansar (apunta el mapa con update = "rest")."""
    img = Image.new("RGBA", (64, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([2, 14, 61, 19], fill=(150, 98, 52, 255), outline=(92, 58, 30, 255))
    d.rectangle([4, 4, 59, 9], fill=(170, 116, 64, 255), outline=(92, 58, 30, 255))
    for x in (6, 54):
        d.rectangle([x, 9, x + 3, 14], fill=(92, 58, 30, 255))
        d.rectangle([x, 19, x + 3, 31], fill=(70, 70, 80, 255))
    return img


def upgrade_orb(color, symbol):
    """Mejora (habilidad): una esfera brillante con un símbolo."""
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([3, 3, 28, 28], fill=color, outline=(255, 255, 255, 255), width=2)
    d.ellipse([8, 7, 14, 12], fill=(255, 255, 255, 200))
    for poly in symbol:
        d.polygon(poly, fill=(255, 255, 255, 255))
    return img


def key(color):
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([3, 8, 15, 20], outline=color, width=4)
    d.rectangle([14, 12, 29, 16], fill=color)
    d.rectangle([22, 16, 25, 22], fill=color)
    d.rectangle([27, 16, 29, 20], fill=color)
    return img


def savepoint():
    """Punto de guardado: un cristal sobre un pedestal."""
    img = Image.new("RGBA", (32, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([4, 38, 27, 47], fill=(95, 87, 79, 255), outline=(60, 55, 50, 255))
    d.polygon([(16, 2), (27, 18), (16, 36), (5, 18)], fill=(41, 173, 255, 255), outline=(255, 255, 255, 255))
    d.polygon([(16, 6), (21, 18), (16, 30)], fill=(131, 220, 255, 255))
    return img


def tall_grass(seed):
    """Suelo de hierba alta (vista desde arriba): esconde a quien esté quieto."""
    rnd = random.Random(seed)
    img = noise_tile((0, 110, 60, 255), (0, 80, 45, 255), (0, 140, 75, 255), seed, density=0.25)
    d = ImageDraw.Draw(img)
    for _ in range(14):
        x, y = rnd.randrange(2, TS - 2), rnd.randrange(6, TS)
        d.line([x, y, x + rnd.choice((-2, -1, 1, 2)), y - rnd.randrange(5, 10)], fill=(40, 200, 90, 255))
    return img


def keycard(color, n):
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([4, 8, 27, 23], fill=color, outline=(255, 255, 255, 255))
    d.rectangle([7, 11, 13, 15], fill=(255, 210, 60, 255))
    for i in range(n):
        d.rectangle([17 + i * 3, 17, 18 + i * 3, 20], fill=(255, 255, 255, 255))
    return img


def ration():
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([5, 9, 26, 24], fill=(150, 160, 120, 255), outline=(80, 90, 60, 255))
    d.rectangle([5, 14, 26, 18], fill=(255, 255, 255, 255))
    d.rectangle([14, 11, 17, 21], fill=(255, 0, 77, 255))
    d.rectangle([11, 14, 20, 17], fill=(255, 0, 77, 255))
    return img


def coin():
    """Moneda (20x20): dorada, con brillo."""
    img = Image.new("RGBA", (20, 20), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([1, 1, 18, 18], fill=(255, 163, 0, 255), outline=(171, 82, 54, 255))
    d.ellipse([4, 4, 15, 15], fill=(255, 236, 39, 255))
    d.rectangle([9, 6, 10, 13], fill=(255, 163, 0, 255))
    d.point((6, 6), fill=(255, 255, 255, 255))
    return img


def shop():
    """Puesto del vendedor (64x80): toldo de rayas, mostrador y un cartel con una moneda."""
    img = Image.new("RGBA", (64, 80), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for x in (4, 57):
        d.rectangle([x, 14, x + 3, 79], fill=(92, 58, 30, 255))                  # postes
    for k in range(8):
        color = (255, 0, 77, 255) if k % 2 == 0 else (255, 241, 232, 255)
        d.polygon([(k * 8, 4), (k * 8 + 8, 4), (k * 8 + 8, 16), (k * 8 + 4, 20), (k * 8, 16)], fill=color)
    d.rectangle([0, 0, 63, 4], fill=(126, 37, 83, 255))
    d.rectangle([2, 52, 61, 79], fill=(150, 98, 52, 255), outline=(92, 58, 30, 255))   # mostrador
    d.rectangle([2, 52, 61, 56], fill=(170, 116, 64, 255))
    d.ellipse([24, 60, 39, 75], fill=(255, 163, 0, 255), outline=(171, 82, 54, 255))   # cartel: moneda
    d.ellipse([28, 64, 35, 71], fill=(255, 236, 39, 255))
    d.rectangle([12, 44, 18, 51], fill=(41, 173, 255, 255))                          # cosas a la venta
    d.ellipse([44, 44, 51, 51], fill=(0, 228, 54, 255))
    return img


# --- Imágenes de las cinemáticas (assets/images/, CC0) -----------------------

def portrait_rabbit():
    """Retrato de 64x64: el conejo de la guía."""
    img = Image.new("RGBA", (64, 64), (41, 173, 255, 255))
    d = ImageDraw.Draw(img)
    for x in (20, 38):
        d.ellipse([x, 2, x + 9, 30], fill=(255, 241, 232, 255), outline=(194, 195, 199, 255))
        d.ellipse([x + 3, 6, x + 6, 26], fill=(255, 119, 168, 255))
    d.ellipse([10, 22, 54, 62], fill=(255, 241, 232, 255), outline=(194, 195, 199, 255))
    d.ellipse([20, 34, 26, 41], fill=(0, 0, 0, 255))
    d.ellipse([38, 34, 44, 41], fill=(0, 0, 0, 255))
    d.ellipse([21, 35, 23, 37], fill=(255, 255, 255, 255))
    d.ellipse([39, 35, 41, 37], fill=(255, 255, 255, 255))
    d.polygon([(29, 45), (35, 45), (32, 49)], fill=(255, 119, 168, 255))
    d.ellipse([12, 44, 20, 50], fill=(255, 204, 170, 255))
    d.ellipse([44, 44, 52, 50], fill=(255, 204, 170, 255))
    return img


def portrait_skull():
    """Retrato de 64x64: el Rey Esqueleto."""
    img = Image.new("RGBA", (64, 64), (126, 37, 83, 255))
    d = ImageDraw.Draw(img)
    d.polygon([(14, 16), (20, 4), (26, 14), (32, 2), (38, 14), (44, 4), (50, 16)], fill=(255, 210, 60, 255))
    d.ellipse([12, 14, 52, 50], fill=(240, 240, 230, 255), outline=(150, 150, 140, 255))
    d.rectangle([20, 44, 44, 60], fill=(240, 240, 230, 255), outline=(150, 150, 140, 255))
    d.ellipse([18, 26, 29, 37], fill=(0, 0, 0, 255))
    d.ellipse([35, 26, 46, 37], fill=(0, 0, 0, 255))
    d.ellipse([22, 30, 25, 33], fill=(255, 0, 77, 255))
    d.ellipse([39, 30, 42, 33], fill=(255, 0, 77, 255))
    d.polygon([(32, 38), (29, 44), (35, 44)], fill=(0, 0, 0, 255))
    for x in range(22, 44, 4):
        d.line([x, 50, x, 58], fill=(150, 150, 140, 255))
    return img


def illustration_sunset():
    """Ilustración de 640x360 (la pantalla): un atardecer con montañas."""
    img = Image.new("RGBA", (640, 360), (0, 0, 0, 255))
    d = ImageDraw.Draw(img)
    top, bottom = (29, 43, 83), (255, 163, 0)
    for y in range(240):
        k = y / 239
        d.line([0, y, 639, y], fill=tuple(int(a + (b - a) * k) for a, b in zip(top, bottom)) + (255,))
    d.ellipse([400, 150, 500, 250], fill=(255, 236, 39, 255))
    d.polygon([(0, 260), (120, 120), (230, 240), (330, 140), (470, 260), (560, 170), (640, 230), (640, 360),
               (0, 360)], fill=(126, 37, 83, 255))
    d.polygon([(0, 300), (180, 220), (360, 300), (520, 240), (640, 290), (640, 360), (0, 360)],
              fill=(29, 43, 83, 255))
    rnd = random.Random(7)
    for _ in range(40):
        x, y = rnd.randrange(640), rnd.randrange(110)
        d.point((x, y), fill=(255, 241, 232, 255))
    return img


# --- Un personaje para la vista desde arriba (CC0) -----------------------------
#
# El "explorador": un conejo visto desde arriba, con las animaciones por
# dirección (core/anim.lua, Anim.pick): de frente (down), de espaldas (up) y
# de lado (la de siempre; el juego la voltea para la izquierda), quieto y
# andando (2 fotogramas: un pie y el otro).

EXP = {"fur": (255, 241, 232, 255), "shade": (194, 195, 199, 255), "ear": (255, 119, 168, 255),
       "eye": (0, 0, 0, 255), "pack": (171, 82, 54, 255), "pack_dark": (126, 37, 83, 255),
       "boot": (95, 87, 79, 255), "line": (29, 43, 83, 255)}


def explorer(facing, step):
    """32x40. facing: "down" | "up" | "side"; step: 0 quieto, 1 o 2 andando."""
    img = Image.new("RGBA", (32, 40), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = EXP
    lift = {0: (0, 0), 1: (-2, 0), 2: (0, -2)}[step]
    # Pies.
    if facing == "side":
        d.rectangle([9 + lift[0], 34, 14 + lift[0], 39], fill=c["boot"])
        d.rectangle([17 + lift[1], 34, 22 + lift[1], 39], fill=c["boot"])
    else:
        d.rectangle([9, 34 + lift[0], 14, 39 + lift[0]], fill=c["boot"])
        d.rectangle([18, 34 + lift[1], 23, 39 + lift[1]], fill=c["boot"])
    # Cuerpo.
    d.ellipse([7, 18, 25, 37], fill=c["fur"], outline=c["line"])
    if facing == "up":
        d.rectangle([10, 21, 22, 32], fill=c["pack"], outline=c["pack_dark"])   # la mochila, de espaldas
    elif facing == "side":
        d.rectangle([5, 22, 11, 32], fill=c["pack"], outline=c["pack_dark"])
    # Cabeza y orejas.
    d.ellipse([8, 6, 24, 22], fill=c["fur"], outline=c["line"])
    if facing == "side":
        d.ellipse([10, 0, 15, 12], fill=c["fur"], outline=c["line"])
        d.ellipse([12, 2, 14, 9], fill=c["ear"])
        d.point((20, 13), fill=c["eye"])
        d.point((24, 15), fill=c["ear"])
    else:
        for x in (9, 18):
            d.ellipse([x, 0, x + 5, 11], fill=c["fur"], outline=c["line"])
            if facing == "down":
                d.ellipse([x + 2, 2, x + 3, 8], fill=c["ear"])
        if facing == "down":
            d.point((13, 14), fill=c["eye"])
            d.point((19, 14), fill=c["eye"])
            d.point((16, 17), fill=c["ear"])
        else:
            d.rectangle([12, 18, 20, 21], fill=c["shade"])   # la nuca
    return img


def write_explorer(game_dir):
    """Fotogramas en assets/explorer/ y su definición assets/anims/explorador.json."""
    import json
    folder = game_dir / "assets/explorer"
    folder.mkdir(parents=True, exist_ok=True)
    anims = {}
    for facing, suffix in (("side", ""), ("down", "_down"), ("up", "_up")):
        explorer(facing, 0).save(folder / f"idle{suffix}.png")
        explorer(facing, 1).save(folder / f"walk{suffix}_1.png")
        explorer(facing, 2).save(folder / f"walk{suffix}_2.png")
        anims["idle" + suffix] = {"fps": 2, "loop": True, "frames": [{"file": f"idle{suffix}.png"}]}
        anims["run" + suffix] = {"fps": 8, "loop": True,
                                 "frames": [{"file": f"walk{suffix}_1.png"}, {"file": f"walk{suffix}_2.png"}]}
    definition = {"source": "assets/explorer", "scale": 1, "anchor": {"anim": "idle", "frame": 0},
                  "preview_box": {"w": 24, "h": 36}, "animations": anims}
    out = game_dir / "assets/anims/explorador.json"
    out.write_text(json.dumps(definition, indent=2, ensure_ascii=False) + "\n")


def generate_images():
    return {"portrait_rabbit": portrait_rabbit(), "portrait_skull": portrait_skull(),
            "illust_sunset": illustration_sunset()}


def generate():
    tiles = {}
    tiles.update(terrain("grass", (0, 200, 90, 255), (0, 140, 70, 255),
                         (150, 98, 52, 255), (120, 76, 40, 255), (176, 120, 70, 255), seed=1))
    tiles.update(terrain("stone", (120, 130, 160, 255), (90, 98, 128, 255),
                         (78, 84, 108, 255), (60, 64, 86, 255), (96, 104, 130, 255), seed=2, band=5))
    tiles.update(terrain("sand", (240, 210, 140, 255), (210, 176, 110, 255),
                         (214, 170, 100, 255), (186, 144, 82, 255), (232, 192, 124, 255), seed=3, band=6))
    tiles.update(terrain("snow", (250, 252, 255, 255), (200, 214, 236, 255),
                         (120, 140, 180, 255), (96, 112, 150, 255), (140, 160, 200, 255), seed=4, band=10))
    tiles["brick_fill"] = bricks((176, 72, 52, 255), (90, 40, 30, 255), seed=5)
    tiles["brick_top"] = tiles["brick_fill"]
    tiles["platform_wood"] = platform_wood()
    tiles["crate"] = crate()
    # Suelos pisables (vista desde arriba): sin colisión, debajo de todo.
    tiles["floor_meadow"] = noise_tile((0, 160, 80, 255), (0, 130, 66, 255), (40, 190, 100, 255), seed=11, density=0.3)
    tiles["floor_flagstone"] = flagstones((150, 150, 165, 255), (80, 80, 92, 255), seed=12)
    tiles["floor_planks"] = planks((170, 116, 64, 255), seed=13)
    tiles["floor_tallgrass"] = tall_grass(seed=14)
    tiles["cloud"] = cloud()
    tiles["mountain"] = mountain()
    tiles["hill"] = hill()
    tiles["tree"] = tree()
    tiles["bush"] = bush()
    tiles["flag"] = flag()
    tiles["map_scroll"] = map_scroll()
    tiles["compass"] = compass()
    tiles["bench"] = bench()
    up = [(16, 7), (24, 16), (19, 16), (19, 25), (13, 25), (13, 16), (8, 16)]
    tiles["upgrade_jump"] = upgrade_orb((0, 135, 81, 255), [up])
    tiles["upgrade_shoot"] = upgrade_orb((255, 0, 77, 255), [[(9, 13), (19, 13), (19, 9), (25, 16), (19, 23), (19, 19), (9, 19)]])
    tiles["upgrade_crouch"] = upgrade_orb((131, 118, 156, 255), [[(16, 25), (24, 16), (19, 16), (19, 7), (13, 7), (13, 16), (8, 16)]])
    tiles["key_red"] = key((255, 0, 77, 255))
    tiles["key_blue"] = key((41, 173, 255, 255))
    tiles["savepoint"] = savepoint()
    tiles["keycard_1"] = keycard((41, 173, 255, 255), 1)
    tiles["keycard_2"] = keycard((0, 228, 54, 255), 2)
    tiles["keycard_3"] = keycard((255, 0, 77, 255), 3)
    tiles["ration"] = ration()
    tiles["coin"] = coin()
    tiles["shop"] = shop()
    return tiles


def main():
    parser = argparse.ArgumentParser(description="Genera las baldosas y decorados propios.")
    parser.add_argument("--game", help="carpeta dentro de games/")
    args = parser.parse_args()
    try:
        spritelib.use_game(menu.pick_game(args.game))
    except ValueError as e:
        sys.exit(f"Error: {e}")
    out = spritelib.GAME_DIR / "assets/tiles"
    out.mkdir(parents=True, exist_ok=True)
    for name, img in generate().items():
        img.save(out / f"{name}.png")
    images = spritelib.GAME_DIR / "assets/images"
    images.mkdir(parents=True, exist_ok=True)
    for name, img in generate_images().items():
        img.save(images / f"{name}.png")
    if spritelib.GAME == "game_poc":   # el personaje de ejemplo de la vista desde arriba
        write_explorer(spritelib.GAME_DIR)
    print(f"Baldosas y decorados en {out.relative_to(spritelib.ROOT)}/")


if __name__ == "__main__":
    main()
