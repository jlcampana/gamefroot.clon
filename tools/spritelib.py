"""Funciones comunes del empaquetador (tools/pack-sprites.py) y del editor de
animaciones (tools/anim-editor.py). Ver docs/tecnica/sprites-y-animacion.md.

Cada juego vive en games/<juego>/:
  src/                       el proyecto de Usagi (lo que se publica)
  assets/anims/*.json   definición de cada personaje (abajo)
  assets/imports/<p>/        archivos subidos desde el editor
  assets/sprites/<p>.png     hoja de cada personaje (generada)

Las funciones trabajan sobre el juego elegido con use_game(nombre).

Un personaje se define en games/<juego>/assets/anims/<nombre>.json:

{
  "source": "~/ruta/a/sus/imagenes",      carpeta base de los archivos (relativa = a la del juego)
  "scale": 1,                              escala al empaquetar (1 = tamaño real)
  "anchor": {"anim": "idle", "frame": 0},  anclaje automático desde ese fotograma
         o  {"x": 130, "y": 245},          anclaje manual (en píxeles de la celda)
  "name": "Murciélago",                    nombre para mostrar (opcional)
  "box": {"w": 20, "h": 14},               caja de colisión del DIBUJO en el juego (opcional;
                                           crouch_h para agacharse): la usa cualquier
                                           personaje que lleve este dibujo. Sin ella, la del personaje
  "preview_box": {"w": 40, "h": 112},      caja de colisión de referencia (solo editor)
  "animations": {                          nombres comunes (core/anim.lua, COMMON_ANIMS):
                                           idle (la única que hace falta), move, jump, fall,
                                           land, attack, hurt, crouch, alert, stun, left,
                                           right y <nombre>_up / _down; valen también los de
                                           las poses de antes (run, walk...)
    "idle": {
      "fps": 8, "loop": true,
      "frames": [
        {"file": "idle01.png"},                     imagen suelta
        {"file": "salto.gif", "frame": 3},          fotograma 3 de un GIF/APNG/WebP
        {"file": "import:ataque.gif", "frame": 0},  archivo importado desde el editor
        {"file": "idle02.png", "hold": 2}           se muestra durante 2 tics
      ]
    }
  }
}

Las rutas "import:..." apuntan a assets/imports/<nombre>/ del juego (subidas
desde el editor). Las demás son relativas a "source".
"""

import json
import math
import os
import re
import sys
from pathlib import Path

from PIL import Image

# Nombres comunes de las animaciones de un dibujo (= Anim.COMMON de core/anim.lua):
# cualquier dibujo sirve con cualquier comportamiento. Solo "idle" hace falta.
COMMON_ANIMS = ["idle", "move", "jump", "fall", "land", "attack", "hurt", "crouch", "alert", "stun", "left", "right"]

def find_root():
    """La carpeta del repositorio. Normalmente, la de encima de tools/; con
    las herramientas compiladas (scripts/build-tools.sh: __file__ está dentro
    del ejecutable), la primera carpeta con games/ y core/ subiendo desde el
    ejecutable. USAGI_CORE_ROOT la fija a mano."""
    if os.environ.get("USAGI_CORE_ROOT"):
        return Path(os.environ["USAGI_CORE_ROOT"]).resolve()
    if not getattr(sys, "frozen", False):
        return Path(__file__).resolve().parent.parent
    for d in [Path.cwd(), *Path(sys.executable).resolve().parents]:
        if (d / "games").is_dir() and (d / "core").is_dir():
            return d
    sys.exit("No encuentro el repositorio de usagi-core (con games/ y core/): pon el ejecutable dentro "
             "o indica la carpeta con USAGI_CORE_ROOT")


ROOT = find_root()
GAMES_DIR = ROOT / "games"

# Rutas del juego activo (las fija use_game).
GAME = None
GAME_DIR = None
ANIM_DEFS_DIR = IMPORTS_DIR = SHEETS_DIR = ANIMS_OUT_DIR = SPRITES_OUT = USAGI_CONF = ELEMENTS_OUT = None
CHARACTERS_DIR = PHYSICS_DIR = BEHAVIORS = None

COLUMNS = 8  # columnas de cada hoja; con celdas de 256 px -> 2048 px de ancho
# Lado máximo de sprites.png. Usagi admite 8192, pero en la WebView de Android
# (el APK de las consolas RG) una textura de más de 4096 px no se dibuja: el
# juego sale sin dibujos. Si con COLUMNS columnas la hoja pasa de alto, se
# ensancha (más columnas) hasta que quepa.
MAX_SIDE = 4096
IMAGE_EXTS = {".png", ".gif", ".webp", ".apng"}
NAME_RE = re.compile(r"^[a-z0-9_]+$")


def list_games():
    return sorted(p.name for p in GAMES_DIR.iterdir() if (p / "src").is_dir()) if GAMES_DIR.is_dir() else []


def use_game(name=None):
    """Elige el juego sobre el que trabajan las demás funciones. Sin nombre,
    usa el único que haya en games/."""
    global GAME, GAME_DIR, ANIM_DEFS_DIR, IMPORTS_DIR, SHEETS_DIR, ANIMS_OUT_DIR, SPRITES_OUT, USAGI_CONF, ELEMENTS_OUT
    global CHARACTERS_DIR, PHYSICS_DIR, BEHAVIORS
    games = list_games()
    if name is None:
        if len(games) != 1:
            raise ValueError(f"Indica el juego con --game (disponibles: {', '.join(games) or 'ninguno'})")
        name = games[0]
    if name not in games:
        raise ValueError(f"No existe games/{name}/src (disponibles: {', '.join(games) or 'ninguno'})")
    GAME = name
    GAME_DIR = GAMES_DIR / name
    ANIM_DEFS_DIR = GAME_DIR / "assets/anims"
    IMPORTS_DIR = GAME_DIR / "assets/imports"
    SHEETS_DIR = GAME_DIR / "assets/sprites"
    ANIMS_OUT_DIR = GAME_DIR / "src/data/anims"
    SPRITES_OUT = GAME_DIR / "src/sprites.png"
    USAGI_CONF = GAME_DIR / "src/usagi.conf"
    ELEMENTS_OUT = GAME_DIR / "src/data/elements.json"
    CHARACTERS_DIR = GAME_DIR / "src/data/characters"
    PHYSICS_DIR = GAME_DIR / "src/data/physics"
    BEHAVIORS = GAME_DIR / "assets/behaviors.json"
    global EDIT_LANG
    EDIT_LANG = None
    return name


# --- Idiomas (core/i18n.lua, docs/tecnica/idiomas.md) -----------------------------
#
# Un texto de los datos es un texto suelto o {idioma: texto}. Los editores
# enseñan y escriben el del idioma que se edita (EDIT_LANG; None = el de
# partida del juego). Con un solo idioma, los textos siguen sueltos.

LANG_NAMES = {"es": "Español", "en": "English", "ja": "日本語", "fr": "Français", "de": "Deutsch",
              "it": "Italiano", "pt": "Português", "ca": "Català", "eu": "Euskara", "gl": "Galego"}
EDIT_LANG = None


def game_langs():
    """(de partida, [los que tiene]) según data/game.json "languages"."""
    gj = GAME_DIR / "src/data/game.json"
    data = json.loads(gj.read_text()) if gj.is_file() else {}
    lang = data.get("languages") or {}
    default = lang.get("default", "es")
    return default, lang.get("available") or [default]


def edit_lang():
    return EDIT_LANG or game_langs()[0]


def tr(value, lang=None):
    """El texto de un valor (suelto o por idioma) en `lang` (por defecto, el
    que se edita); si falta, el de partida; si no, el primero. = I18n.text."""
    if not isinstance(value, dict):
        return value
    default = game_langs()[0]
    for k in (lang or edit_lang(), default, "es", "en", "ja"):
        if value.get(k) is not None:
            return value[k]
    return next(iter(value.values()), None)


def set_tr(value, text, lang=None):
    """El valor nuevo al escribir `text` en `lang` (por defecto, el que se
    edita). Con un solo idioma, un texto suelto; si no, {idioma: texto}."""
    default, langs = game_langs()
    lang = lang or edit_lang()
    if len(langs) <= 1 and not isinstance(value, dict):
        return text
    out = dict(value) if isinstance(value, dict) else ({default: value} if value not in (None, "") else {})
    if text in (None, ""):
        out.pop(lang, None)
    else:
        out[lang] = text
    return out or None


MUSIC_EXTS = (".ogg", ".mp3", ".wav", ".flac", ".xm", ".mod")


def list_music():
    """Pistas del juego: los archivos de src/music/ sin extensión (los que
    deja tools/pack-music.py), ordenadas."""
    d = GAME_DIR / "src/music"
    return sorted({p.stem for p in d.iterdir() if p.suffix.lower() in MUSIC_EXTS}) if d.is_dir() else []


def sprite_size():
    """Tamaño de celda: la clave sprite_size de src/usagi.conf (16 por defecto)."""
    if USAGI_CONF.is_file():
        for line in USAGI_CONF.read_text().splitlines():
            m = re.match(r"^\s*sprite_size\s*=\s*(\d+)", line)
            if m:
                return int(m.group(1))
    return 16


# --- Paleta de Usagi (PICO-8): nombre de gfx.COLOR_* en minúsculas -> RGB ---

PALETTE = {
    "black": (0, 0, 0), "dark_blue": (29, 43, 83), "dark_purple": (126, 37, 83), "dark_green": (0, 135, 81),
    "brown": (171, 82, 54), "dark_gray": (95, 87, 79), "light_gray": (194, 195, 199), "white": (255, 241, 232),
    "red": (255, 0, 77), "orange": (255, 163, 0), "yellow": (255, 236, 39), "green": (0, 228, 54),
    "blue": (41, 173, 255), "indigo": (131, 118, 156), "pink": (255, 119, 168), "peach": (255, 204, 170),
}


# --- Personajes (src/data/characters/, ver core/characters.lua) -------------

def list_characters():
    """Ids del índice (characters/index.json), en su orden."""
    index = CHARACTERS_DIR / "index.json"
    if not index.is_file():
        return []
    return [c for c in json.loads(index.read_text()).get("characters", []) if (CHARACTERS_DIR / f"{c}.json").is_file()]


def load_character(cid):
    return json.loads((CHARACTERS_DIR / f"{cid}.json").read_text())


def save_character(cid, data):
    """Guarda el personaje y lo añade al índice si no estaba."""
    if not NAME_RE.match(cid):
        raise ValueError(f"nombre no válido: {cid!r} (usa a-z, 0-9 y _)")
    CHARACTERS_DIR.mkdir(parents=True, exist_ok=True)
    (CHARACTERS_DIR / f"{cid}.json").write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    ids = list_characters()
    if cid not in ids:
        write_character_index(ids + [cid])


def write_character_index(ids):
    CHARACTERS_DIR.mkdir(parents=True, exist_ok=True)
    (CHARACTERS_DIR / "index.json").write_text(json.dumps({"characters": ids}, indent=2) + "\n")


def delete_character(cid):
    """Borra el personaje, su física y su entrada del índice."""
    for f in (CHARACTERS_DIR / f"{cid}.json", PHYSICS_DIR / f"{cid}.json"):
        if f.is_file():
            f.unlink()
    write_character_index([c for c in list_characters() if c != cid])


def load_physics(cid):
    f = PHYSICS_DIR / f"{cid}.json"
    return json.loads(f.read_text()) if f.is_file() else {}


def save_physics(cid, data):
    PHYSICS_DIR.mkdir(parents=True, exist_ok=True)
    (PHYSICS_DIR / f"{cid}.json").write_text(json.dumps(data, indent=2) + "\n")


def load_behaviors():
    """Catálogo de comportamientos (assets/behaviors.json): {id: {...}}."""
    return json.loads(BEHAVIORS.read_text())["behaviors"] if BEHAVIORS.is_file() else {}


def character_color(c):
    return PALETTE.get(c.get("color") or "", (255, 0, 255))


def character_preview(c, cell=None, sprite=None):
    """Imagen de un personaje: su dibujo (o `sprite`, otro dibujo) en la
    animación de reposo (recortada) o, sin dibujo, la caja de su color."""
    from PIL import ImageDraw
    sprite = sprite or c.get("sprite")
    if sprite:
        try:
            cell = cell or sprite_size()
            defn = load_definition(sprite)
            # El mapa pose -> animación del personaje solo vale con su dibujo.
            anims = c.get("anims", {}) if sprite == c.get("sprite") else {}
            pose = "idle" if c.get("type") == "player" else next(iter(anims), "idle")
            name = start_anim(defn["animations"], anims, pose)
            ref = defn["animations"][name]["frames"][0]
            full = frame_cell(sprite, defn, ref, cell)
            box = full.getchannel("A").getbbox()
            return full.crop(box) if box else full
        except Exception:
            pass
    size = sprite_box(sprite) or c.get("size", {})
    w, h = max(4, int(size.get("w", 32))), max(4, int(size.get("h", 32)))
    img = Image.new("RGBA", (w, h), character_color(c) + (255,))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w - 1, h - 1], outline=(0, 0, 0, 255))
    d.text((3, 3), (c.get("name") or "?")[:6], fill=(0, 0, 0, 255))
    return img


# --- Definiciones -----------------------------------------------------------

def list_sprites():
    return sorted(p.stem for p in ANIM_DEFS_DIR.glob("*.json"))


def load_definition(name):
    return json.loads((ANIM_DEFS_DIR / f"{name}.json").read_text())


def sprite_box(name):
    """Caja de colisión del dibujo ({w, h, crouch_h?}) o None (= Anim.size)."""
    if not name:
        return None
    try:
        box = load_definition(name).get("box")
    except (OSError, ValueError):
        return None
    return box if isinstance(box, dict) and box.get("w") and box.get("h") else None


# --- Nombres comunes y sustitutos (= core/anim.lua: Anim.resolve, Anim.start) ---

# Pose de un comportamiento -> nombre común.
POSE_OF = {"run": "move", "walk": "move", "fly": "move", "chase": "move", "patrol": "move",
           "charge": "attack", "shoot": "attack", "recover": "stun"}
# Si falta, la siguiente que se prueba (las demás no se sustituyen).
ANIM_FALLBACK = {"move": "idle", "jump": "fall", "fall": "jump", "alert": "idle", "stun": "hurt"}


def anim_candidates(pose):
    """Nombres que se prueban para una pose, en orden."""
    out = [pose]
    name, visited = POSE_OF.get(pose, pose), set()
    while name and name not in visited:
        visited.add(name)
        for n in [name] + sorted(old for old, common in POSE_OF.items() if common == name):
            if n not in out:
                out.append(n)
        name = ANIM_FALLBACK.get(name)
    return out


def resolve_anim(available, anim_map, pose, direction=None):
    """La animación del dibujo para una pose (available: sus nombres), con
    dirección ("move_up") si la tiene; None si no tiene ninguna parecida."""
    anim_map = anim_map or {}
    for n in anim_candidates(pose):
        if direction:
            name = anim_map.get(f"{n}_{direction}", f"{n}_{direction}")
            if name in available:
                return name
        name = anim_map.get(n, n)
        if name in available:
            return name
    return None


def start_anim(available, anim_map, pose):
    """Para empezar: la de la pose, la de "idle" o la primera (por nombre)."""
    return (resolve_anim(available, anim_map, pose) or resolve_anim(available, anim_map, "idle")
            or (min(available) if available else pose))


def save_definition(name, definition):
    if not NAME_RE.match(name):
        raise ValueError(f"nombre no válido: {name!r} (usa a-z, 0-9 y _)")
    ANIM_DEFS_DIR.mkdir(parents=True, exist_ok=True)
    (ANIM_DEFS_DIR / f"{name}.json").write_text(json.dumps(definition, indent=2, ensure_ascii=False) + "\n")


def source_dir(name, definition):
    """Carpeta de las imágenes del sprite. Relativa (p. ej. "assets/ships/nave",
    dibujos propios del juego), lo es a la carpeta del juego."""
    p = Path(definition.get("source", ".")).expanduser()
    if not p.is_absolute() and "source" in definition:
        p = GAME_DIR / p
    return p.resolve()


def resolve_file(name, definition, file_ref):
    """Ruta real de un archivo de fotograma, sin salir de su carpeta base."""
    if file_ref.startswith("import:"):
        base = (IMPORTS_DIR / name).resolve()
        rel = file_ref[len("import:"):]
    else:
        base = source_dir(name, definition)
        rel = file_ref
    path = (base / rel).resolve()
    if base != path and base not in path.parents:
        raise ValueError(f"ruta fuera de la carpeta del personaje: {file_ref}")
    return path


# --- Imágenes ---------------------------------------------------------------

def file_info(path):
    """Número de fotogramas, duraciones (ms) y tamaño de un archivo de imagen."""
    with Image.open(path) as img:
        durations = []
        for i in range(getattr(img, "n_frames", 1)):
            img.seek(i)
            img.load()  # WebP solo rellena info["duration"] tras cargar el fotograma
            durations.append(round(img.info.get("duration", 0) or 0))
        return {"frames": len(durations), "durations": durations, "width": img.width, "height": img.height}


def load_frame(path, index=0):
    """Fotograma `index` de un PNG, GIF, APNG o WebP animado, en RGBA."""
    with Image.open(path) as img:
        img.seek(index)
        return img.convert("RGBA")


def place_in_cell(img, cell, scale=1):
    """Escala (vecino más cercano) y coloca la imagen en una celda cuadrada:
    centrada en horizontal y apoyada en el borde inferior."""
    if scale != 1:
        img = img.resize((max(1, round(img.width * scale)), max(1, round(img.height * scale))), Image.NEAREST)
    if img.width > cell or img.height > cell:
        raise ValueError(f"el fotograma mide {img.width}x{img.height} y no cabe en una celda de {cell}; baja 'scale'")
    out = Image.new("RGBA", (cell, cell), (0, 0, 0, 0))
    out.alpha_composite(img, ((cell - img.width) // 2, cell - img.height))
    return out


def auto_anchor(cell_img):
    """Centro horizontal del cuerpo (columnas con más píxeles opacos en la
    mitad inferior, lo que ignora armas o pelo que sobresalen) y fila de los
    pies (último píxel opaco)."""
    alpha = cell_img.getchannel("A")
    w, h = cell_img.size
    box = alpha.getbbox()
    if not box:
        return w // 2, h
    px = alpha.load()
    counts = [sum(1 for y in range(h // 2, h) if px[x, y] > 0) for x in range(w)]
    best = max(counts)
    if best == 0:
        return (box[0] + box[2]) // 2, box[3]
    heavy = [x for x, c in enumerate(counts) if c >= best * 0.6]
    return round(sum(heavy) / len(heavy)), box[3]


def frame_cell(name, definition, frame_ref, cell):
    path = resolve_file(name, definition, frame_ref["file"])
    img = load_frame(path, frame_ref.get("frame", 0))
    return place_in_cell(img, cell, definition.get("scale", 1))


def reference_frame(name, definition, cell, cache=None):
    """Fotograma de referencia del sprite (el del anclaje: `anchor.anim` y
    `anchor.frame`, o el primero de la primera animación), ya en su celda.
    None si no tiene fotogramas."""
    a = definition.get("anchor") or {}
    anims = definition.get("animations", {})
    anim_name = a.get("anim") or next(iter(anims), None)
    if not anim_name or anim_name not in anims or not anims[anim_name]["frames"]:
        return None
    frames = anims[anim_name]["frames"]
    ref = frames[min(a.get("frame", 0), len(frames) - 1)]
    key = (ref["file"], ref.get("frame", 0))
    return cache[key] if cache and key in cache else frame_cell(name, definition, ref, cell)


def anchor_for(name, definition, cell, cache=None):
    """(x, y, automático?) del anclaje del personaje."""
    a = definition.get("anchor") or {}
    if "x" in a and "y" in a:
        return int(a["x"]), int(a["y"]), False
    img = reference_frame(name, definition, cell, cache)
    if img is None:
        return cell // 2, cell, True
    x, y = auto_anchor(img)
    return x, y, True


def footprint(cell_img, view="side"):
    """Ancho de la "huella" del dibujo, para el tamaño automático de la sombra
    (core/shadow.lua). En "side", la de los pies: los píxeles opacos de la
    franja de abajo (el 20 % inferior del dibujo); en "top", la del cuerpo
    entero. Las columnas con pocos píxeles (una espada, el pelo) no cuentan:
    solo las que tienen al menos un 30 % de lo que tiene la más llena.
    None si el dibujo está vacío."""
    alpha = cell_img.getchannel("A")
    box = alpha.getbbox()
    if not box:
        return None
    left, top, right, bottom = box
    if view == "side":
        top = max(top, bottom - max(1, round((bottom - top) * 0.2)))
    px = alpha.load()
    counts = [sum(1 for y in range(top, bottom) if px[x, y] > 0) for x in range(left, right)]
    best = max(counts)
    cols = [i for i, c in enumerate(counts) if c >= best * 0.3]
    return cols[-1] - cols[0] + 1


def footprints(cell_img):
    """{"side": px, "top": px}: huellas del fotograma de referencia (lo que
    build_sprite guarda en data/anims/<sprite>.json). En "side", nunca menos
    de la mitad del cuerpo: un volador con las garras colgando tendría una
    sombra diminuta."""
    body = footprint(cell_img, "top")
    if body is None:
        return None
    return {"side": max(footprint(cell_img, "side"), round(body / 2)), "top": body}


def sprite_footprints(name):
    """Huellas de un sprite a partir de su definición (para el editor), o None."""
    try:
        defn = load_definition(name)
        ref = reference_frame(name, defn, sprite_size())
        return footprints(ref) if ref is not None else None
    except Exception:
        return None


# --- Sombras ----------------------------------------------------------------
#
# Igual que core/shadow.lua (Shadow.resolve y Shadow.rows): si cambias una,
# cambia la otra.

SHADOW_STYLES = ("none", "alpha", "pattern")


def default_shadow():
    return {"style": "alpha", "size": "auto", "opacity": 0.4, "shrink_in_air": True}


def lua_round(v):
    return math.floor(v + 0.5)


def shadow_config(c, view, footprint_px=None):
    """Sombra del personaje `c` en una vista, en px: dict con style, w, h, ox,
    oy, opacity y shrink; o None si no tiene. footprint_px = huella del sprite
    en esa vista (None sin sprite)."""
    sh = c.get("shadow")
    if not isinstance(sh, dict) or sh.get("style", "none") == "none":
        return None
    box_w = c.get("size", {}).get("w", 32)
    if sh.get("size", "auto") == "auto":
        w = footprint_px if footprint_px else box_w * 0.9
        h = min(16, max(4, lua_round(w * (0.5 if view == "top" else 0.25))))
        ox = oy = 0
    else:
        w = box_w * sh.get("width", 0.9)
        h = sh.get("height", 10)
        ox, oy = sh.get("offset_x", 0), sh.get("offset_y", 0)
    return {"style": sh["style"], "w": w, "h": h, "ox": ox, "oy": oy,
            "opacity": sh.get("opacity", 0.4), "shrink": sh.get("shrink_in_air", True) and view == "side"}


def shadow_rows(w, h):
    """Filas (dx, ancho) de la elipse, como Shadow.rows."""
    w, h = max(1, lua_round(w)), max(1, lua_round(h))
    rows = []
    for i in range(h):
        t = (i + 0.5) / h * 2 - 1
        width = lua_round(w * math.sqrt(max(0.0, 1 - t * t)))
        rows.append(((w - width) // 2, width))
    return rows


def shadow_image(cfg, scale=1.0):
    """Imagen RGBA de la sombra (a tamaño real; la escala es la del aire)."""
    rows = shadow_rows(cfg["w"] * scale, cfg["h"] * scale)
    w = max(1, lua_round(cfg["w"] * scale))
    img = Image.new("RGBA", (w, len(rows)), (0, 0, 0, 0))
    px = img.load()
    alpha = round(255 * cfg["opacity"] * scale)
    for y, (dx, width) in enumerate(rows):
        for x in range(dx, dx + width):
            if cfg["style"] == "pattern":
                if (x + y) % 2 == 0:
                    px[x, y] = (0, 0, 0, 255)
            else:
                px[x, y] = (0, 0, 0, alpha)
    return img


# --- Elementos de nivel (baldosas, pendientes y decorados) -----------------
#
# games/<juego>/assets/elements.json define los elementos que se colocan con
# el editor de niveles (docs/tecnica/niveles.md). Las rutas de imagen son relativas a
# assets/ o, con prefijo "<fuente>:", a una carpeta de "sources".

# Pendientes: altura del terreno (desde abajo, en fracción de baldosa) en el
# borde izquierdo y en el derecho. Debe coincidir con core/tilemap.lua.
SLOPES = {
    "slope_r": (0.0, 1.0),       # sube hacia la derecha, 45°
    "slope_l": (1.0, 0.0),       # sube hacia la izquierda, 45°
    "slope_r_low": (0.0, 0.5),   # suave (2 baldosas): mitad baja
    "slope_r_high": (0.5, 1.0),  #                     mitad alta
    "slope_l_high": (1.0, 0.5),
    "slope_l_low": (0.5, 0.0),
}


# --- Imágenes de las cinemáticas (retratos e ilustraciones) -----------------
#
# games/<juego>/assets/images.json:
#   { "sources": { "shaia_pack": "assets/licensed/picopico/shaia_ver06_01/shaia_ver06_01" },
#     "images": { "conejo": {"file": "images/portrait_rabbit.png", "scale": 3},
#                 "shaia_1": {"file": "shaia_pack:face/face_01.png", "scale": 3} } }
# Se empaquetan en sprites.png con los elementos y el juego las encuentra en
# src/data/images.json = { nombre: [x, y, w, h] } (core/cutscene.lua). Las
# que faltan (un pack que no está en este ordenador) se avisan y se omiten.

def images_path():
    return GAME_DIR / "assets/images.json"


def load_images_def():
    p = images_path()
    return json.loads(p.read_text()) if p.is_file() else {}


def picture_images(defn, log=print):
    out = {}
    for name, e in defn.get("images", {}).items():
        try:
            path = element_file(defn, e["file"])
            img = load_frame(path, 0)
        except (FileNotFoundError, OSError) as err:
            log(f"  AVISO: se omite la imagen {name}: {err}")
            continue
        scale = e.get("scale", 1)
        if scale != 1:
            img = img.resize((round(img.width * scale), round(img.height * scale)), Image.NEAREST)
        out[name] = img
    return out


# --- Fuentes extra (tools/fonts.py) -----------------------------------------
#
# assets/fonts/baked/<nombre>.png: una fuente horneada con `usagi font bake`
# (las letras en blanco y, en un bloque zTXt "usagi-font", sus medidas). Se
# colocan en sprites.png y el juego las encuentra en src/data/fonts.json =
# { nombre: { x, y (dónde empieza su imagen en sprites.png), line_height,
#   glyphs = { codepoint: {x, y, w, h, advance, ox, oy} } } } (core/text.lua).

def baked_fonts(log=print):
    """{nombre: (imagen, medidas)} de las fuentes extra horneadas."""
    out = {}
    d = GAME_DIR / "assets/fonts/baked"
    for p in sorted(d.glob("*.png")) if d.is_dir() else []:
        with Image.open(p) as img:
            meta = img.text.get("usagi-font") if hasattr(img, "text") else None
            pic = img.convert("RGBA")
        if not meta:
            log(f"  AVISO: {p.name} no tiene las medidas de la fuente (vuelve a ejecutar tools/fonts.py)")
            continue
        out[p.stem] = (pic, json.loads(meta))
    return out


class BakedFont:
    """Una fuente horneada con `usagi font bake` (una imagen con las letras y
    sus medidas en el bloque zTXt "usagi-font"), para que los editores midan y
    dibujen el texto como el juego (= core/text.lua)."""

    def __init__(self, path):
        with Image.open(path) as img:
            meta = json.loads(img.text["usagi-font"])
            self.atlas = img.convert("RGBA")
        self.line_height = meta["line_height"]
        self.glyphs = {int(k): v for k, v in meta["glyphs"].items()}

    def glyph(self, ch):
        return self.glyphs.get(ord(ch)) or self.glyphs.get(32)

    def measure(self, text, scale=1):
        w = sum((self.glyph(ch) or {}).get("advance", 0) for ch in text)
        return w * scale, self.line_height * scale

    def draw(self, img, text, x, y, color, scale=1):
        """Dibuja en `img` (RGBA); color = (r, g, b) o (r, g, b, a)."""
        x = int(round(x))
        tint = Image.new("RGBA", (1, 1), tuple(color[:3]) + (255,))
        for ch in text:
            g = self.glyph(ch)
            if not g:
                continue
            if g["w"] > 0 and g["h"] > 0:
                glyph = self.atlas.crop((g["x"], g["y"], g["x"] + g["w"], g["y"] + g["h"]))
                if scale != 1:
                    glyph = glyph.resize((g["w"] * scale, g["h"] * scale), Image.NEAREST)
                colored = tint.resize(glyph.size)
                colored.putalpha(glyph.getchannel("A"))
                img.alpha_composite(colored, (x + g["ox"] * scale, int(y) + g["oy"] * scale))
            x += g["advance"] * scale
        return x


def text_scale(size, base):
    """= Text.scale (core/text.lua)."""
    if size == "small":
        return max(1, base // 2)
    if size == "big":
        return max(base + 1, int(base * 1.5))
    if size == "title":
        return base * 2
    return base


def title_scale(base, main, title):
    """= scale_of para "title" (core/text.lua): con una fuente de títulos
    distinta, la escala que la deja el doble de alta que una línea normal."""
    s = text_scale("title", base)
    if title is not main:
        s = max(1, (s * main.line_height) // title.line_height)
    return s


def wrap_px(text, max_w, measure):
    """= Text.wrap (core/text.lua): líneas que caben en max_w px; measure(texto) -> ancho."""
    lines, line = [], ""
    for word in text.split():
        trial = word if not line else line + " " + word
        if line and measure(trial) > max_w:
            lines.append(line)
            line = word
        else:
            line = trial
    if line:
        lines.append(line)
    return lines


def game_fonts():
    """Las fuentes del juego, como las ve core/text.lua: {"main": BakedFont,
    "title": BakedFont, "scale": escala normal}. La principal es src/font.png
    o, sin ella, la de Usagi (fonts/usagi-monogram.png)."""
    cfg = {}
    gj = GAME_DIR / "src/data/game.json"
    if gj.is_file():
        cfg = json.loads(gj.read_text()).get("font") or {}
    main_png = GAME_DIR / "src/font.png"
    main = BakedFont(main_png if main_png.is_file() else ROOT / "fonts/usagi-monogram.png")
    title = main
    if cfg.get("title"):
        p = GAME_DIR / "assets/fonts/baked" / f"{cfg['title']}.png"
        if p.is_file():
            title = BakedFont(p)
    return {"main": main, "title": title, "scale": cfg.get("scale", 2)}


def screen_size():
    """game_width y game_height de src/usagi.conf (320x180 por defecto)."""
    size = {"game_width": 320, "game_height": 180}
    if USAGI_CONF.is_file():
        for line in USAGI_CONF.read_text().splitlines():
            m = re.match(r"^\s*(game_width|game_height)\s*=\s*(\d+)", line)
            if m:
                size[m.group(1)] = int(m.group(2))
    return size["game_width"], size["game_height"]


def pixel_scale():
    """"screen.pixel_scale" de src/data/game.json (= Config.px(1) en core/config.lua)."""
    gj = GAME_DIR / "src/data/game.json"
    if gj.is_file():
        return (json.loads(gj.read_text()).get("screen") or {}).get("pixel_scale") or 1
    return 1


def elements_path():
    return GAME_DIR / "assets/elements.json"


def load_elements():
    p = elements_path()
    return json.loads(p.read_text()) if p.is_file() else None


def element_file(defn, ref):
    """Ruta real de una imagen de elements.json (o de images.json). Una
    fuente ("sources") relativa, p. ej. "assets/licensed/picopico/...", lo es
    a la carpeta del juego (como el "source" de los sprites)."""
    if ":" in ref:
        src, rel = ref.split(":", 1)
        base = Path(defn.get("sources", {}).get(src, ".")).expanduser()
        if not base.is_absolute():
            base = GAME_DIR / base
        return (base / rel).resolve()
    return (GAME_DIR / "assets" / ref).resolve()


def make_slope(top, fill, h0, h1):
    """Calcula una baldosa en pendiente deformando la de terreno.

    Cada columna de píxeles de la baldosa superior (`top`, con la hierba) se
    desplaza hacia abajo hasta la altura de la diagonal en esa columna (un
    "cizallamiento" vertical). Por encima de la diagonal queda transparente.
    Así la capa de hierba sigue la pendiente y el relleno continúa debajo."""
    ts = top.width
    out = Image.new("RGBA", (ts, ts), (0, 0, 0, 0))
    src_top, src_fill, dst = top.load(), fill.load(), out.load()
    for x in range(ts):
        h = (h0 + (h1 - h0) * (x + 0.5) / ts) * ts       # altura del terreno en esta columna
        surface = int(round(ts - h))                    # fila de la superficie
        for y in range(max(surface, 0), ts):
            sy = y - surface
            dst[x, y] = src_top[x, sy] if sy < ts else src_fill[x, y]
    return out


def element_images(defn, log=print):
    """Todas las imágenes de elements.json, listas para usar.

    Devuelve (tiles, images): `tiles` son las baldosas de ts×ts con claves
    "<terreno>:top", "<terreno>:fill", "<terreno>:<pendiente>", "<plataforma>"
    y "<bloque>"; `images` son los decorados (cualquier tamaño). Lo que no se
    puede leer se avisa y se omite."""
    ts = defn.get("tile_size", 32)
    tiles, images = {}, {}

    def load(ref):
        path = element_file(defn, ref)
        try:
            return load_frame(path, 0)
        except (FileNotFoundError, OSError) as e:
            log(f"  AVISO: no se puede leer {ref} ({path}): {e}")
            return None

    for name, t in defn.get("terrains", {}).items():
        top, fill = load(t["top"]), load(t["fill"])
        if top is None or fill is None:
            continue
        if top.size != (ts, ts) or fill.size != (ts, ts):
            log(f"  AVISO: el terreno {name} debe medir {ts}x{ts}")
            continue
        tiles[f"{name}:top"] = top
        tiles[f"{name}:fill"] = fill
        for shape, (h0, h1) in SLOPES.items():
            tiles[f"{name}:{shape}"] = make_slope(top, fill, h0, h1)
    for group in ("platforms", "blocks", "floors"):
        for name, e in defn.get(group, {}).items():
            img = load(e["image"])
            if img is not None:
                tiles[name] = img.resize((ts, ts), Image.NEAREST) if img.size != (ts, ts) else img
    for name, e in defn.get("decor", {}).items():
        img = load(e["image"])
        if img is not None:
            box = img.getchannel("A").getbbox()
            images[name] = img.crop(box) if box else img
    return tiles, images


def shelf_pack(items, width, pad=2):
    """Coloca rectángulos (nombre, w, h) en filas ("estanterías") de `width`
    de ancho. Devuelve ({nombre: (x, y)}, alto total)."""
    pos = {}
    x = y = shelf_h = 0
    for name, w, h in sorted(items, key=lambda it: (-it[2], it[0])):
        if w > width:
            raise ValueError(f"{name} mide {w} px de ancho y no cabe en la hoja ({width} px)")
        if x + w > width:
            x, y = 0, y + shelf_h + pad
            shelf_h = 0
        pos[name] = (x, y)
        x += w + pad
        shelf_h = max(shelf_h, h)
    return pos, y + shelf_h


# --- Empaquetado ------------------------------------------------------------

def build_sprite(name, definition, cell, cols=COLUMNS):
    """Hoja propia del personaje y sus datos para el juego.

    Cada fotograma distinto (archivo + número) ocupa UNA celda aunque se use
    en varias animaciones o con hold. Los índices de `frames` son locales a la
    hoja del personaje (empiezan en 1)."""
    cells = []
    index_of = {}
    cache = {}
    anims_out = {}
    for anim_name, anim in definition.get("animations", {}).items():
        indices = []
        for ref in anim.get("frames", []):
            key = (ref["file"], ref.get("frame", 0))
            if key not in index_of:
                img = frame_cell(name, definition, ref, cell)
                cache[key] = img
                cells.append(img)
                index_of[key] = len(cells)
            indices.extend([index_of[key]] * max(1, int(ref.get("hold", 1))))
        if not indices:
            continue
        anims_out[anim_name] = {"frames": indices, "fps": anim.get("fps", 10), "loop": bool(anim.get("loop", True))}

    rows = max(1, (len(cells) + cols - 1) // cols)
    sheet = Image.new("RGBA", (cols * cell, rows * cell), (0, 0, 0, 0))
    for i, img in enumerate(cells):
        sheet.alpha_composite(img, ((i % cols) * cell, (i // cols) * cell))
    sheet.info["cells"] = len(cells)

    ax, ay, _ = anchor_for(name, definition, cell, cache)
    data = {"cell": cell, "anchor_x": ax, "foot_y": ay, "anims": anims_out}
    # top_y: la primera fila con dibujo de todos los fotogramas, para poner
    # cosas encima de la cabeza (el "!" de un centinela): Anim.top en core/anim.lua.
    tops = [img.getchannel("A").getbbox() for img in cells]
    tops = [b[1] for b in tops if b]
    if tops:
        data["top_y"] = min(tops)
    ref = reference_frame(name, definition, cell, cache)
    if ref is not None:
        data["footprint"] = footprints(ref)
    # El nombre y la caja del dibujo pasan al juego (Anim.name, Anim.size).
    if definition.get("name"):
        data["name"] = definition["name"]
    box = definition.get("box")
    if isinstance(box, dict) and box.get("w") and box.get("h"):
        data["size"] = {k: int(box[k]) for k in ("w", "h", "crouch_h") if box.get(k)}
    return sheet, data


# Versiones por idioma de los sonidos y la música (core/i18n.lua): un archivo
# src/sfx/voz.en.wav es el sonido "voz" en inglés. Lua no puede mirar si un
# archivo existe, así que se apuntan en src/data/variants.json:
#   {"sfx": ["voz.en"], "music": ["titulo.ja"]}
VARIANT_RE = re.compile(r"^[^.]+\.[a-z]{2}$")


def write_variants(log=print):
    out = {}
    for kind in ("sfx", "music"):
        folder = GAME_DIR / "src" / kind
        names = sorted({f.stem for f in folder.iterdir() if f.is_file() and VARIANT_RE.match(f.stem)}) \
            if folder.is_dir() else []
        out[kind] = names
    path = GAME_DIR / "src/data/variants.json"
    if any(out.values()) or path.exists():
        path.write_text(json.dumps(out, indent=2) + "\n")
        log(f"  versiones por idioma: {sum(len(v) for v in out.values())} -> {path.relative_to(ROOT)}")
    return out


def pack_all(log=print):
    """Genera assets/sprites/<p>.png, src/data/anims/<p>.json y src/sprites.png."""
    cell = sprite_size()
    names = list_sprites()
    if not names:
        raise ValueError(f"No hay personajes en {ANIM_DEFS_DIR.relative_to(ROOT)}/")

    SHEETS_DIR.mkdir(parents=True, exist_ok=True)
    ANIMS_OUT_DIR.mkdir(parents=True, exist_ok=True)

    def build_all(cols, quiet=False):
        built = []
        for name in names:
            # Si faltan las imágenes de un personaje (p. ej. su pack no está en este
            # ordenador), se salta con un aviso: el juego lo dibujará como rectángulo.
            try:
                sheet, data = build_sprite(name, load_definition(name), cell, cols)
            except (FileNotFoundError, OSError, ValueError) as e:
                if not quiet:
                    log(f"AVISO: se omite {name}: {e}")
                continue
            built.append((name, sheet, data))
        return built

    built = build_all(COLUMNS)

    # Elementos de nivel: baldosas (con pendientes calculadas) y decorados,
    # colocados en estanterías debajo de los personajes (se dibujan con sspr).
    elements = load_elements()
    atlas_items, atlas_pos, atlas_h = {}, {}, 0
    pictures = picture_images(load_images_def(), log)
    fonts = baked_fonts(log)
    tiles, images = {}, {}
    if elements:
        tiles, images = element_images(elements, log)
        atlas_items = {**{f"tile:{k}": v for k, v in tiles.items()}, **{f"img:{k}": v for k, v in images.items()},
                       **{f"pic:{k}": v for k, v in pictures.items()},
                       **{f"font:{k}": v[0] for k, v in fonts.items()}}

    # Cuántas columnas: las de siempre o, si la hoja pasaría de MAX_SIDE de
    # alto, las que hagan falta (sin pasar de MAX_SIDE de ancho).
    def height_with(cols):
        chars = sum(-(-s.info["cells"] // cols) * cell for _, s, _ in built)
        atlas = shelf_pack([(k, v.width, v.height) for k, v in atlas_items.items()], cols * cell)[1] \
            if atlas_items else 0
        return chars + atlas

    cols = COLUMNS
    while height_with(cols) > MAX_SIDE and (cols + 1) * cell <= MAX_SIDE:
        cols += 1
    if cols != COLUMNS:
        log(f"  la hoja pasaría de {MAX_SIDE} px de alto: {cols} columnas en vez de {COLUMNS}")
        built = build_all(cols, quiet=True)
    for name, sheet, _ in built:
        sheet.save(SHEETS_DIR / f"{name}.png")
        log(f"{name}: {sheet.width}x{sheet.height} -> {(SHEETS_DIR / f'{name}.png').relative_to(ROOT)}")
    if atlas_items:
        atlas_pos, atlas_h = shelf_pack([(k, v.width, v.height) for k, v in atlas_items.items()], cols * cell)
        log(f"elementos: {len(tiles)} baldosas (pendientes incluidas) y {len(images)} decorados, {atlas_h} px de alto")

    # Usagi solo carga una imagen: se apilan las hojas. Todas tienen `cols`
    # columnas, así que el índice de gfx.spr de un personaje se desplaza en
    # (filas anteriores x cols).
    chars_h = sum(s.height for _, s, _ in built)
    combined = Image.new("RGBA", (cols * cell, chars_h + atlas_h), (0, 0, 0, 0))
    y = 0
    for name, sheet, data in built:
        combined.alpha_composite(sheet, (0, y))
        offset = (y // cell) * cols
        for a in data["anims"].values():
            a["frames"] = [i + offset for i in a["frames"]]
        out = ANIMS_OUT_DIR / f"{name}.json"
        out.write_text(json.dumps(data, indent=2) + "\n")
        log(f"  filas {y // cell + 1}-{(y + sheet.height) // cell} de sprites.png, "
            f"índices desde {offset + 1} -> {out.relative_to(ROOT)}")
        y += sheet.height

    if elements:
        for key, img in atlas_items.items():
            x, yy = atlas_pos[key]
            combined.alpha_composite(img, (x, chars_h + yy))
        out = {
            "tile_size": elements.get("tile_size", 32),
            "tiles": {k[5:]: [atlas_pos[k][0], chars_h + atlas_pos[k][1]] for k in atlas_items if k.startswith("tile:")},
            "images": {k[4:]: [atlas_pos[k][0], chars_h + atlas_pos[k][1], v.width, v.height]
                       for k, v in atlas_items.items() if k.startswith("img:")},
        }
        for group in ("terrains", "platforms", "blocks", "floors", "decor", "objects"):
            out[group] = elements.get(group, {})
        path = ELEMENTS_OUT
        path.write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
        log(f"  elementos -> {path.relative_to(ROOT)}")
        pics = {k[4:]: [atlas_pos[k][0], chars_h + atlas_pos[k][1], v.width, v.height]
                for k, v in atlas_items.items() if k.startswith("pic:")}
        pics_out = GAME_DIR / "src/data/images.json"
        pics_out.write_text(json.dumps(pics, indent=1) + "\n")
        log(f"  imágenes de las cinemáticas: {len(pics)} -> {pics_out.relative_to(ROOT)}")
        fonts_out = GAME_DIR / "src/data/fonts.json"
        fdata = {}
        for name, (_img, meta) in fonts.items():
            x, yy = atlas_pos[f"font:{name}"]
            fdata[name] = {"x": x, "y": chars_h + yy, "line_height": meta["line_height"], "glyphs": meta["glyphs"]}
        fonts_out.write_text(json.dumps(fdata, separators=(",", ":"), ensure_ascii=False) + "\n")
        log(f"  fuentes extra: {len(fdata)} -> {fonts_out.relative_to(ROOT)}")

    # Quita los JSON de personajes que ya no existen o que se han omitido
    # (sus índices ya no corresponderían a la hoja).
    packed = {name for name, _, _ in built}
    for stale in ANIMS_OUT_DIR.glob("*.json"):
        if stale.stem not in packed:
            stale.unlink()
            log(f"  eliminado {stale.relative_to(ROOT)} (personaje sin definición o sin imágenes)")

    if combined.width > MAX_SIDE or combined.height > MAX_SIDE:
        log(f"AVISO: sprites.png mide {combined.width}x{combined.height}: con más de {MAX_SIDE} px en algún eje, "
            "en Android (el APK) el juego sale sin dibujos. Usa celdas más pequeñas (sprite_size en usagi.conf) "
            "o menos fotogramas.")
    combined.save(SPRITES_OUT)
    write_variants(log)
    log(f"{SPRITES_OUT.relative_to(ROOT)}: {combined.width}x{combined.height} (celdas de {cell} px)")
