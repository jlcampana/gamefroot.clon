#!/usr/bin/env python3
"""Prepara las fuentes de un juego según su data/game.json ("font"). Ver
docs/tecnica/fuentes.md.

  "font": {
    "file": "silver.ttf", "size": 18,     fuente PRINCIPAL -> src/font.png (la usa
                                          todo gfx.text); sin "file", la de Usagi
    "scale": 1,                           escala del texto "normal" (2 con la de Usagi)
    "fonts": { "titulo": {"file": "monogram.ttf", "size": 15} },
                                          fuentes EXTRA (Usagi solo carga una
                                          font.png): van a sprites.png
    "title": "titulo"                     la que usan los títulos grandes
  }

Las fuentes (.ttf / .otf) se buscan en games/<juego>/assets/fonts/ y después
en fonts/ (las compartidas, con sus licencias en docs/tecnica/fuentes.md).

Cada una se "hornea" con `usagi font bake` (una imagen con las letras y sus
medidas dentro):
  - la principal, en src/font.png (Usagi la carga sola);
  - las extra, en assets/fonts/baked/<nombre>.png; tools/pack-sprites.py las
    coloca en sprites.png y apunta dónde en src/data/fonts.json
    (core/text.lua las dibuja letra a letra).

Si a la fuente le faltan letras del español (ñ, á, ¿...), se completan al
hornearla: la letra base con su acento encima (complete_spanish).

Con varios idiomas ("languages" en game.json), se hornean también sus
alfabetos (LANG_SCRIPTS: el japonés, kana y kanji). Las letras que la fuente
no tenga no salen: tests/sync/check_i18n.py avisa si un texto usa alguna.

Uso:
  tools/fonts.py --game shmup            # y después tools/pack-sprites.py --game shmup
  tools/fonts.py --game shmup --list     # fuentes disponibles
"""

import argparse
import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import menu  # noqa: E402
import spritelib  # noqa: E402

# Lo que necesita un juego en español (y algo más): sin los miles de
# ideogramas de CJK, que harían la imagen enorme.
SCRIPTS = "latin,latin-ext,punct,arrows,symbols"

# Lo que añade cada idioma del juego (game.json, "languages": "available";
# core/i18n.lua). Los que no están aquí usan el alfabeto latino.
LANG_SCRIPTS = {
    "ja": "cjk-punct,hiragana,katakana,cjk,halfwidth",
    "zh": "cjk-punct,cjk,halfwidth",
    "ko": "cjk-punct,hangul,halfwidth",
    "ru": "cyrillic", "uk": "cyrillic",
    "el": "greek",
}


def scripts(langs):
    """Los alfabetos que hay que hornear para esos idiomas."""
    parts = SCRIPTS.split(",")
    for lang in langs:
        for sc in LANG_SCRIPTS.get(lang, "").split(","):
            if sc and sc not in parts:
                parts.append(sc)
    return ",".join(parts)


def font_dirs():
    return [spritelib.GAME_DIR / "assets/fonts", spritelib.ROOT / "fonts"]


def available():
    """Nombres de archivo de las fuentes que puede usar el juego."""
    names = set()
    for d in font_dirs():
        if d.is_dir():
            names |= {p.name for p in d.iterdir() if p.suffix.lower() in (".ttf", ".otf")}
    return sorted(names)


def find(name):
    for d in font_dirs():
        if (d / name).is_file():
            return d / name
    raise FileNotFoundError(f"no encuentro la fuente {name} (en {', '.join(str(d) for d in font_dirs())})")


def bake(ttf, size, out, usagi, langs=()):
    """Hornea la fuente (con los alfabetos de los idiomas `langs`) y completa
    las letras del español que le falten. Devuelve las que ha completado."""
    out.parent.mkdir(parents=True, exist_ok=True)
    cmd = [str(usagi), "font", "bake", str(ttf), str(int(size)), "--scripts", scripts(langs), "--out", str(out)]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"usagi font bake falló: {res.stderr.strip() or res.stdout.strip()}")
    return complete_spanish(out)


# --- Letras del español que le falten a una fuente -------------------------
#
# Hay fuentes de píxeles muy bonitas que no traen las letras del español
# (x8y12pxDenkiChip, por ejemplo, está hecha para japonés e inglés). En vez de
# un cuadradito, se hacen como las hacen las propias fuentes: la letra base
# más su acento encima (ñ = n + ~), o la letra dada la vuelta (¿ = ? girado).
# Se añaden al font.png horneado: a su imagen y a sus medidas (el bloque zTXt
# "usagi-font"). Solo las que falten: si la fuente las trae, se usan las suyas.

# Acentos dibujados en píxeles (# = píxel), de trazo de 2 px.
ACCENTS = {
    "acute": [".##", "##."],
    "tilde": [".###.#", "#.###."],
    "diaeresis": ["##..##", "##..##"],
}
# letra -> (base, acento)
COMPOSED = {
    "á": ("a", "acute"), "é": ("e", "acute"), "í": ("ı", "acute"), "ó": ("o", "acute"), "ú": ("u", "acute"),
    "ñ": ("n", "tilde"), "ü": ("u", "diaeresis"),
    "Á": ("A", "acute"), "É": ("E", "acute"), "Í": ("I", "acute"), "Ó": ("O", "acute"), "Ú": ("U", "acute"),
    "Ñ": ("N", "tilde"), "Ü": ("U", "diaeresis"),
}
TURNED = {"¡": ("!", "flip"), "¿": ("?", "rotate")}
GAP = 1  # filas libres entre el acento y la letra


def _glyph_image(atlas, g):
    return atlas.crop((g["x"], g["y"], g["x"] + g["w"], g["y"] + g["h"]))


def _dotless_i(atlas, glyphs):
    """La ı (i sin punto): la de la fuente o la i quitándole el punto (las
    filas de encima del primer hueco)."""
    if str(ord("ı")) in glyphs:
        g = glyphs[str(ord("ı"))]
        return _glyph_image(atlas, g), g
    g = glyphs.get(str(ord("i")))
    if not g:
        return None, None
    img = _glyph_image(atlas, g)
    alpha = img.getchannel("A")
    rows = [any(alpha.getpixel((x, y)) for x in range(g["w"])) for y in range(g["h"])]
    if False not in rows:
        return img, g
    start = rows.index(False)
    while start < len(rows) and not rows[start]:
        start += 1
    stem = img.crop((0, start, g["w"], g["h"]))
    return stem, dict(g, h=g["h"] - start, oy=g["oy"] + start)


def complete_spanish(png):
    """Añade a un font.png horneado las letras del español que no tenga.
    Devuelve las añadidas (texto; vacío si no faltaba ninguna)."""
    from PIL import Image
    from PIL.PngImagePlugin import PngInfo
    with Image.open(png) as im:
        meta = json.loads(im.text["usagi-font"])
        atlas = im.convert("RGBA")
    glyphs = meta["glyphs"]
    made = {}
    for ch, (base, accent) in COMPOSED.items():
        if str(ord(ch)) in glyphs:
            continue
        if base == "ı":
            bimg, bg = _dotless_i(atlas, glyphs)
        else:
            bg = glyphs.get(str(ord(base)))
            bimg = _glyph_image(atlas, bg) if bg else None
        if bimg is None:
            continue
        acc = ACCENTS[accent]
        aw, ah = len(acc[0]), len(acc)
        ax = (bg["w"] - aw) // 2
        shift = -min(0, ax)                     # si el acento es más ancho que la letra
        w = max(bg["w"] + shift, ax + shift + aw)
        h = bg["h"] + ah + GAP
        img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        img.alpha_composite(bimg, (shift, ah + GAP))
        for y, row in enumerate(acc):
            for x, c in enumerate(row):
                if c == "#":
                    img.putpixel((ax + shift + x, y), (255, 255, 255, 255))
        made[ch] = (img, {"w": w, "h": h, "advance": max(bg["advance"], w + 1), "ox": bg["ox"] - shift,
                          "oy": bg["oy"] - ah - GAP})
    for ch, (base, how) in TURNED.items():
        bg = glyphs.get(str(ord(base)))
        if str(ord(ch)) in glyphs or not bg:
            continue
        bimg = _glyph_image(atlas, bg)
        img = bimg.transpose(Image.FLIP_TOP_BOTTOM if how == "flip" else Image.ROTATE_180)
        made[ch] = (img, dict(bg))
    if not made:
        return ""
    # Una fila nueva al final de la imagen con las letras añadidas.
    row_h = max(img.height for img, _ in made.values()) + 1
    width = max(atlas.width, sum(img.width + 1 for img, _ in made.values()))
    out = Image.new("RGBA", (width, atlas.height + row_h), (0, 0, 0, 0))
    out.alpha_composite(atlas, (0, 0))
    x = 0
    for ch, (img, g) in made.items():
        out.alpha_composite(img, (x, atlas.height))
        glyphs[str(ord(ch))] = dict(g, x=x, y=atlas.height)
        x += img.width + 1
    meta["atlas_w"], meta["atlas_h"] = out.width, out.height
    info = PngInfo()
    info.add_text("usagi-font", json.dumps(meta, separators=(",", ":")), zip=True)
    out.save(png, pnginfo=info)
    return "".join(made)


def game_json():
    path = spritelib.GAME_DIR / "src/data/game.json"
    return json.loads(path.read_text()) if path.is_file() else {}


def config():
    return game_json().get("font") or {}


def languages():
    """Los idiomas del juego (game.json, "languages"; sin él, solo "es")."""
    lang = game_json().get("languages") or {}
    return lang.get("available") or [lang.get("default", "es")]


def prepare(usagi, log=print):
    cfg = config()
    langs = languages()
    main_out = spritelib.GAME_DIR / "src/font.png"
    if cfg.get("file"):
        added = bake(find(cfg["file"]), cfg.get("size", 16), main_out, usagi, langs)
        log(f"  principal: {cfg['file']} a {cfg.get('size', 16)} px -> {main_out.relative_to(spritelib.ROOT)}"
            + (f" (completadas: {added})" if added else ""))
    elif main_out.exists():
        main_out.unlink()
        log("  principal: la de Usagi (se borra src/font.png)")
    else:
        log("  principal: la de Usagi")
    baked = spritelib.GAME_DIR / "assets/fonts/baked"
    wanted = set()
    for name, f in (cfg.get("fonts") or {}).items():
        out = baked / f"{name}.png"
        added = bake(find(f["file"]), f.get("size", 16), out, usagi, langs)
        wanted.add(out.name)
        log(f"  extra {name}: {f['file']} a {f.get('size', 16)} px -> {out.relative_to(spritelib.ROOT)}"
            + (f" (completadas: {added})" if added else ""))
    if baked.is_dir():
        for p in baked.glob("*.png"):
            if p.name not in wanted:
                p.unlink()
                log(f"  borrada {p.relative_to(spritelib.ROOT)} (ya no está en game.json)")


def main():
    parser = argparse.ArgumentParser(description="Prepara las fuentes del juego (usagi font bake).")
    parser.add_argument("--game", help="carpeta dentro de games/")
    parser.add_argument("--list", action="store_true", help="solo lista las fuentes disponibles")
    parser.add_argument("--usagi", default=str(spritelib.ROOT / "bin/usagi"), help="binario de Usagi")
    args = parser.parse_args()
    try:
        game = spritelib.use_game(menu.pick_game(args.game))
    except ValueError as e:
        sys.exit(f"Error: {e}")
    if args.list:
        print("\n".join(available()) or "(ninguna)")
        return
    if not Path(args.usagi).is_file():
        sys.exit("Falta bin/usagi: ejecuta scripts/install-usagi.sh")
    print(f"Fuentes de games/{game}:")
    try:
        prepare(args.usagi)
    except (FileNotFoundError, RuntimeError) as e:
        sys.exit(f"Error: {e}")
    print(f"Después: tools/pack-sprites.py --game {game}")


if __name__ == "__main__":
    main()
