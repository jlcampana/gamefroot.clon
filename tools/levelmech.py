"""Mecanismos y disparadores en el editor de niveles (tools/level-editor.py).

Formato (igual que core/mechanisms.lua y core/triggers.lua; ver
docs/tecnica/disparadores.md):

  level["mechanisms"] = [
    {"id": "puerta_1", "type": "door", "tiles": [[40, 8], [40, 9]], "state": "closed", "open": "slide_up"},
    {"id": "pinchos_1", "type": "spikes", "x": 30, "y": 9, "length": 3, "state": "hidden"},
    {"id": "boton_1", "type": "button", "x": 20, "y": 9, "press": "both"},
    {"id": "salida_1", "type": "spawner", "x": 50, "y": 9, "character": "caminante"},
    {"id": "grupo_1", "type": "group", "state": "visible", "tiles": [{"x": 10, "y": 9, "t": "wood"}]},
  ]
  level["triggers"] = [
    {"id": "t1", "when": "player_enters", "zone": [28, 6, 2, 4], "once": true,
     "do": [{"action": "extend", "target": "pinchos_1", "delay": 0.3}]},
  ]

Aquí está lo que no depende de la ventana del editor:
  - crear mecanismos y zonas (new_id, make_mechanism, make_trigger),
  - qué acciones admite cada mecanismo (OPS_BY_TYPE),
  - el estado final de los mecanismos tras un disparador (preview_states),
  - el dibujo sobre la imagen del nivel (draw_overlay),
  - el panel de propiedades del seleccionado (MechPanel).
"""

import math
import tkinter as tk
from tkinter import ttk

from PIL import Image, ImageChops, ImageDraw, ImageFilter

import spritelib  # noqa: E402  (tools/ ya está en sys.path: lo importa level-editor.py)

MECH_TYPES = {
    "door": "Puerta",
    "spikes": "Pinchos",
    "button": "Botón",
    "spawner": "Aparece un personaje",
    "group": "Grupo de baldosas",
    "platform": "Plataforma que se mueve",
    "falling": "Bloque que cae",
}
# Nombre que se da a los nuevos (puerta_1, pinchos_2...).
ID_PREFIX = {"door": "puerta", "spikes": "pinchos", "button": "boton", "spawner": "salida",
             "group": "grupo", "trigger": "disparador", "platform": "plataforma", "falling": "bloque"}

INITIAL_STATE = {"door": "closed", "spikes": "hidden", "group": "visible", "falling": "idle"}
STATES = {"door": ["closed", "open"], "spikes": ["hidden", "out"], "group": ["visible", "hidden"]}
STATE_NAMES = {"closed": "cerrada", "open": "abierta", "hidden": "escondidos / oculto", "out": "fuera",
               "visible": "visible", "up": "sin pulsar", "down": "pulsado", "moving": "moviéndose",
               "stopped": "parada", "idle": "quieto", "shaking": "temblando", "gone": "caído"}
PLATFORM_LOOP = {"pingpong": "ida y vuelta", "loop": "vuelve al primero", "once": "una vez y se para"}
PLATFORM_START = {"always": "siempre", "step": "al pisarla", "trigger": "con un disparador"}

# Acciones sobre un mecanismo, según su tipo, y el estado al que lo llevan.
OPS_BY_TYPE = {
    "door": {"open": "open", "close": "closed", "toggle": None},
    "spikes": {"extend": "out", "retract": "hidden", "toggle": None},
    "group": {"show": "visible", "hide": "hidden", "toggle": None},
    "button": {"press": "down", "release": "up"},
    "spawner": {"spawn": None},
    "platform": {"start": "moving", "stop": "stopped", "toggle": None},
    "falling": {"drop": "gone"},
}
TOGGLE = {"door": {"closed": "open", "open": "closed"}, "spikes": {"hidden": "out", "out": "hidden"},
          "group": {"visible": "hidden", "hidden": "visible"}, "platform": {"moving": "stopped", "stopped": "moving"}}

ACTION_NAMES = {
    "open": "abrir", "close": "cerrar", "toggle": "cambiar", "extend": "sacar", "retract": "esconder",
    "show": "mostrar", "hide": "ocultar", "press": "pulsar", "release": "soltar", "spawn": "hacer aparecer",
    "start": "arrancar", "stop": "parar", "drop": "dejar caer",
    "reveal": "enseñar (cámara)", "enable": "activar disparador", "disable": "desactivar disparador",
    "sfx": "sonido", "music": "música", "shake": "temblor", "flash": "destello", "cutscene": "cinemática",
    "light": "iluminación",
}
ACTIONS = list(ACTION_NAMES)

WHEN_NAMES = {
    "player_enters": "un jugador entra en la zona",
    "button": "se pulsa un botón",
    "enemies_dead": "no quedan enemigos",
    "timer": "pasa un tiempo",
    "start": "al empezar el nivel",
}
REVEAL_MODES = ["auto", "pan", "cut", "indicator", "map", "none"]
BUTTON_PRESS = {"both": "pisarlo o dispararle", "step": "solo pisarlo", "shot": "solo dispararle"}
DOOR_OPEN = {"slide_up": "se mete hacia arriba", "fade": "se desvanece"}


def new_id(kind, used):
    prefix = ID_PREFIX.get(kind, kind)
    n = 1
    while f"{prefix}_{n}" in used:
        n += 1
    return f"{prefix}_{n}"


def used_ids(level):
    return ({m["id"] for m in level.get("mechanisms", [])} | {t["id"] for t in level.get("triggers", [])}
            | {e["id"] for e in level.get("entries", [])}
            | {l["id"] for l in (level.get("lighting") or {}).get("lights", []) if l.get("id")})


# --- Iluminación (core/lighting.lua) -------------------------------------------
#
# LIGHT_PRESETS, ambient(), light_layer() y apply_lighting() hacen lo mismo
# que core/lighting.lua y el shader (core/shaders/core_lighting.fs): si cambias
# la fórmula allí, cámbiala aquí (la vista previa del editor).

LIGHT_PRESETS = {
    "day": ((255, 255, 255), 1.0),
    "dusk": ((255, 170, 140), 0.75),
    "night": ((80, 100, 180), 0.35),
    "dark": ((40, 40, 60), 0.08),
}
PRESET_NAMES = {"day": "día", "dusk": "atardecer", "night": "noche", "dark": "oscuridad", "custom": "a medida"}


def lighting_of(level):
    """La iluminación del nivel (la crea, de noche, si no tiene)."""
    return level.setdefault("lighting", {"enabled": True, "ambient": {"preset": "night"}, "lights": []})


def ambient(cfg):
    a = (cfg or {}).get("ambient", {})
    color, strength = LIGHT_PRESETS.get(a.get("preset", "day"), ((255, 255, 255), 1.0))
    return tuple(a.get("color", color)), a.get("strength", strength)


def make_light(level, x, y, kind="point"):
    cfg = lighting_of(level)
    prefix = "foco" if kind == "spot" else "luz"
    n = 1
    while f"{prefix}_{n}" in used_ids(level):
        n += 1
    light = {"id": f"{prefix}_{n}", "type": kind, "x": x, "y": y, "radius": 160, "color": [255, 220, 160],
             "intensity": 1, "flicker": 0}
    if kind == "spot":
        light.update({"radius": 260, "direction": 90, "cone": 40, "softness": 0.3})
    cfg.setdefault("lights", []).append(light)
    return light


_RADIAL = {}


def _radial(r):
    """Caída (1 - d/r)^2 en una imagen L de (2r)x(2r), como el shader."""
    if r not in _RADIAL:
        # radial_gradient: 0 en el centro, 181 a 128 px (el radio de la imagen de 256).
        g = Image.radial_gradient("L").point(lambda v: int(255 * max(0.0, 1 - v / 181) ** 2))
        _RADIAL[r] = g.resize((2 * r, 2 * r), Image.BILINEAR)
    return _RADIAL[r]


def light_layer(level, w, h, vx, vy):
    """Imagen RGB con el factor de luz de cada píxel de la vista (0..255 =
    0..1), o None si el nivel no tiene iluminación."""
    cfg = level.get("lighting")
    if not cfg or cfg.get("enabled") is False:
        return None
    color, strength = ambient(cfg)
    layer = Image.new("RGB", (w, h), tuple(min(255, int(c * strength)) for c in color))
    for l in cfg.get("lights", []):
        r = max(4, int(l.get("radius", 120)))
        mask = _radial(r)
        if l.get("type") == "spot":
            cone = Image.new("L", (2 * r, 2 * r), 0)
            half = l.get("cone", 40) / 2
            d = l.get("direction", 90)
            ImageDraw.Draw(cone).pieslice([0, 0, 2 * r - 1, 2 * r - 1], d - half, d + half, fill=255)
            soft = l.get("softness", 0.3)
            if soft > 0:
                cone = cone.filter(ImageFilter.GaussianBlur(max(1, r * soft * 0.15)))
            mask = ImageChops.multiply(mask, cone)
        k = l.get("intensity", 1)
        c = l.get("color", [255, 255, 255])
        colored = Image.merge("RGB", [mask.point(lambda v, ch=ch: min(255, int(v * ch / 255 * k))) for ch in c])
        x0, y0 = int(l["x"] - vx - r), int(l["y"] - vy - r)
        if x0 >= w or y0 >= h or x0 + 2 * r <= 0 or y0 + 2 * r <= 0:
            continue
        box = (max(0, x0), max(0, y0), min(w, x0 + 2 * r), min(h, y0 + 2 * r))
        part = colored.crop((box[0] - x0, box[1] - y0, box[2] - x0, box[3] - y0))
        layer.paste(ImageChops.add(layer.crop(box), part), box)
    return layer


def apply_lighting(img, level, vx, vy):
    """Oscurece/ilumina la vista del editor (RGBA) como el shader del juego."""
    layer = light_layer(level, img.width, img.height, vx, vy)
    if layer is None:
        return img
    lit = ImageChops.multiply(img.convert("RGB"), layer)
    lit.putalpha(img.getchannel("A"))
    return lit


# --- Mundos de salas: entradas y salidas del nivel (core/world.lua) ---------

def make_entry(level, tile, ts):
    """Entrada con nombre: donde se llega a esta sala (x centro, y pies)."""
    n = 1
    while f"entrada_{n}" in used_ids(level):
        n += 1
    return {"id": f"entrada_{n}", "x": tile[0] * ts + ts // 2, "y": (tile[1] + 1) * ts}


def make_exit(a, b):
    """Salida por una zona (una puerta, una cueva): lleva a otra sala."""
    x0, y0 = min(a[0], b[0]), min(a[1], b[1])
    return {"zone": [x0, y0, abs(a[0] - b[0]) + 1, abs(a[1] - b[1]) + 1], "to": "", "entry": ""}


def list_cutscenes(data_dir):
    """Ids de las cinemáticas (data/cutscenes/*.json)."""
    return sorted(p.stem for p in (data_dir / "cutscenes").glob("*.json") if p.name != "index.json")


def worlds_rooms(worlds_dir):
    """{mundo: {sala: nivel}} de data/worlds/*.json. (Los nombres de sala
    solo son únicos dentro de su mundo.)"""
    import json
    out = {}
    for p in sorted(worlds_dir.glob("*.json")):
        if p.name == "index.json":
            continue
        try:
            out[p.stem] = {rid: r.get("level", rid) for rid, r in json.loads(p.read_text()).get("rooms", {}).items()}
        except (OSError, ValueError):
            pass
    return out


def world_rooms(worlds_dir):
    """{sala: nivel} de todos los mundos juntos (para elegir a dónde lleva
    una salida)."""
    rooms = {}
    for rs in worlds_rooms(worlds_dir).values():
        rooms.update(rs)
    return rooms


def remote_targets(worlds_dir, levels_dir, level_name, act):
    """Mecanismos de OTRAS salas del mismo mundo que el nivel `level_name`
    ("sala:id") que admiten la acción `act`. Un nivel que no está en ningún
    mundo no tiene."""
    import json
    out = []
    for rooms in worlds_rooms(worlds_dir).values():
        if level_name not in rooms.values():
            continue
        for room, level in sorted(rooms.items()):
            if level == level_name:
                continue
            try:
                data = json.loads((levels_dir / f"{level}.json").read_text())
            except (OSError, ValueError):
                continue
            for m in data.get("mechanisms", []):
                if act in OPS_BY_TYPE.get(m["type"], {}) and f"{room}:{m['id']}" not in out:
                    out.append(f"{room}:{m['id']}")
    return out


# --- Autoscroll: oleadas y trayectorias (core/waves.lua, core/paths.lua) -----

SCROLL_DIRS = {"up": "hacia arriba", "down": "hacia abajo", "left": "hacia la izquierda", "right": "hacia la derecha"}
PATH_PRESETS = {"straight": "recta", "sine": "haciendo eses", "dive": "entra y se para", "loop": "da una vuelta",
                "swoop": "curva de lado a lado"}
WAVE_AFTER = {"leave": "sigue recto y se va", "dive": "se lanza hacia el jugador", "stay": "se queda"}


def scroll_of(level):
    """(dirección, velocidad) de un nivel autoscroll."""
    v = level.get("view") or {}
    return v.get("direction", "up"), v.get("speed", 40)


def to_screen(direction, u, v, sw, sh):
    """= Paths.to_screen (core/paths.lua)."""
    if direction == "down":
        return v * sw, sh - u * sh
    if direction == "left":
        return u * sw, v * sh
    if direction == "right":
        return sw - u * sw, v * sh
    return v * sw, u * sh


def _preset_uv(name, lane):
    """= preset_uv (core/paths.lua)."""
    if name == "sine":
        return [(-0.1 + 1.25 * i / 12, lane + 0.15 * math.sin(i / 12 * math.pi * 4)) for i in range(13)]
    if name == "dive":
        return [(-0.1, lane), (0.25, lane)]
    if name == "loop":
        cu, r = 0.45, 0.15
        pts = [(-0.1, lane)]
        for i in range(17):
            a = math.pi + 2 * math.pi * i / 16
            pts.append((cu + r * math.cos(a), lane + r * math.sin(a)))
        pts.append((-0.15, lane))
        return pts
    if name == "swoop":
        fr, to = (-0.1, 1.1) if lane < 0.5 else (1.1, -0.1)
        return [(-0.05 + 0.7 * math.sin(i / 10 * math.pi), fr + (to - fr) * i / 10) for i in range(11)]
    return [(-0.1, lane), (1.15, lane)]


def path_points(path, direction, sw, sh, lane=0.5):
    """Puntos en pantalla de una trayectoria (= Paths.points)."""
    if isinstance(path, list):
        return [(p[0], p[1]) for p in path]
    return [to_screen(direction, u, v, sw, sh) for u, v in _preset_uv(path or "straight", lane)]


def scroll_span(level, sw, sh):
    """Recorrido total de la cámara (px)."""
    ts = level.get("tile_size", 32)
    direction, _ = scroll_of(level)
    if direction in ("up", "down"):
        return max(0, level["height"] * ts - sh)
    return max(0, level["width"] * ts - sw)


def wave_camera(level, at, sw, sh):
    """Esquina de la cámara cuando sale una oleada (cam.travel = at)."""
    ts = level.get("tile_size", 32)
    ww, wh = level["width"] * ts, level["height"] * ts
    mx, my = max(0, ww - sw), max(0, wh - sh)
    at = max(0, min(at, scroll_span(level, sw, sh)))
    direction, _ = scroll_of(level)
    if direction == "up":
        return 0, my - at
    if direction == "down":
        return 0, at
    if direction == "left":
        return mx - at, 0
    return at, 0


def wave_edge(level, at, sw, sh):
    """Línea del borde de delante de la pantalla cuando sale la oleada:
    ("h", y) en un avance vertical, ("v", x) en uno horizontal."""
    cx, cy = wave_camera(level, at, sw, sh)
    direction, _ = scroll_of(level)
    if direction == "up":
        return "h", cy
    if direction == "down":
        return "h", cy + sh
    if direction == "left":
        return "v", cx
    return "v", cx + sw


def at_from_point(level, wx, wy, sw, sh):
    """`at` de una oleada cuyo borde de delante pasa por el punto (wx, wy)."""
    ts = level.get("tile_size", 32)
    ww, wh = level["width"] * ts, level["height"] * ts
    direction, _ = scroll_of(level)
    if direction == "up":
        at = (wh - sh) - wy
    elif direction == "down":
        at = wy - sh
    elif direction == "left":
        at = (ww - sw) - wx
    else:
        at = wx - sw
    return int(max(0, min(scroll_span(level, sw, sh), round(at / 8) * 8)))


def make_wave(level, at, enemy):
    wave = {"at": at, "enemy": enemy, "count": 5, "interval": 0.3, "path": "straight", "lane": 0.5}
    level.setdefault("waves", []).append(wave)
    level["waves"].sort(key=lambda w: w.get("at", 0))
    return level["waves"].index(wave)


def draw_waves(d, level, vx, vy, sw, sh, selected=None):
    """Marcadores de las oleadas (una línea donde entran) y, la elegida, el
    marco de la pantalla en ese momento con su trayectoria."""
    ts = level.get("tile_size", 32)
    ww, wh = level["width"] * ts, level["height"] * ts
    direction, _ = scroll_of(level)
    for i, w in enumerate(level.get("waves", [])):
        sel = selected == i
        col = (255, 204, 51, 255) if sel else (255, 0, 77, 220)
        axis, pos = wave_edge(level, w.get("at", 0), sw, sh)
        label = f"{i + 1}: {w.get('enemy', '?')} x{w.get('count', 1)} ({w.get('at', 0)} px)"
        if axis == "h":
            d.line([0 - vx, pos - vy, ww - vx, pos - vy], fill=col, width=3 if sel else 2)
            d.text((8 - vx + 40 * (i % 3), pos - vy + 4), label, fill=(255, 255, 255, 240))
        else:
            d.line([pos - vx, 0 - vy, pos - vx, wh - vy], fill=col, width=3 if sel else 2)
            d.text((pos - vx + 4, 8 - vy + 14 * (i % 4)), label, fill=(255, 255, 255, 240))
        if not sel:
            continue
        cx, cy = wave_camera(level, w.get("at", 0), sw, sh)
        d.rectangle([cx - vx, cy - vy, cx + sw - vx - 1, cy + sh - vy - 1], outline=(255, 204, 51, 200), width=1)
        lane, step = w.get("lane", 0.5), w.get("lane_step", 0)
        for n in range(max(1, int(w.get("count", 1)))):
            pts = path_points(w.get("path", "straight"), direction, sw, sh, lane + n * step)
            pts = [(cx + x - vx, cy + y - vy) for x, y in pts]
            c = (41, 173, 255, 230) if n == 0 else (41, 173, 255, 90)
            for a, b in zip(pts, pts[1:]):
                d.line([a[0], a[1], b[0], b[1]], fill=c, width=2)
            if n == 0:
                for k, (px, py) in enumerate(pts):
                    d.ellipse([px - 3, py - 3, px + 3, py + 3], fill=c)
                    if isinstance(w.get("path"), list):
                        d.text((px + 5, py - 12), str(k + 1), fill=(255, 255, 255, 230))
            if not step:
                break


def rect_tiles(a, b):
    """Celdas de un rectángulo entre dos celdas (incluidas)."""
    (x0, y0), (x1, y1) = a, b
    return [(x, y) for y in range(min(y0, y1), max(y0, y1) + 1) for x in range(min(x0, x1), max(x0, x1) + 1)]


def make_mechanism(level, mtype, a, b=None, character=None):
    """Mecanismo nuevo arrastrado de la celda a a la b (o en a)."""
    b = b or a
    mid = new_id(mtype, used_ids(level))
    if mtype == "door":
        return {"id": mid, "type": "door", "tiles": [[x, y] for x, y in rect_tiles(a, b)],
                "state": "closed", "open": "slide_up"}
    if mtype == "spikes":
        x0, x1 = min(a[0], b[0]), max(a[0], b[0])
        return {"id": mid, "type": "spikes", "x": x0, "y": a[1], "length": x1 - x0 + 1, "state": "hidden"}
    if mtype == "button":
        return {"id": mid, "type": "button", "x": a[0], "y": a[1], "press": "both"}
    if mtype == "spawner":
        return {"id": mid, "type": "spawner", "x": a[0], "y": a[1], "character": character or ""}
    if mtype in ("platform", "falling"):
        x0, x1 = min(a[0], b[0]), max(a[0], b[0])
        if mtype == "falling":
            return {"id": mid, "type": "falling", "x": x0, "y": a[1], "w": x1 - x0 + 1, "shake": 0.5, "respawn": 3}
        return {"id": mid, "type": "platform", "x": x0, "y": a[1], "w": x1 - x0 + 1,
                "path": [[x0, a[1]], [x0 + 4, a[1]]], "speed": 60, "wait": 0.5, "loop": "pingpong",
                "start": "always"}
    raise ValueError(mtype)


def make_group(level, tiles):
    """Grupo con las baldosas dadas (dicts del nivel)."""
    return {"id": new_id("group", used_ids(level)), "type": "group", "state": "visible",
            "tiles": sorted((dict(t) for t in tiles), key=lambda t: (t["y"], t["x"]))}


def make_trigger(level, a, b):
    x0, y0 = min(a[0], b[0]), min(a[1], b[1])
    w, h = abs(a[0] - b[0]) + 1, abs(a[1] - b[1]) + 1
    return {"id": new_id("trigger", used_ids(level)), "when": "player_enters", "zone": [x0, y0, w, h],
            "once": True, "do": []}


def bounds(m, ts):
    """Caja en píxeles de un mecanismo (como Mechanisms.bounds)."""
    if m.get("tiles"):
        xs = [t["x"] if isinstance(t, dict) else t[0] for t in m["tiles"]]
        ys = [t["y"] if isinstance(t, dict) else t[1] for t in m["tiles"]]
        return min(xs) * ts, min(ys) * ts, (max(xs) - min(xs) + 1) * ts, (max(ys) - min(ys) + 1) * ts
    return m.get("x", 0) * ts, m.get("y", 0) * ts, m.get("length", m.get("w", 1)) * ts, ts


def zone_box(t, ts):
    z = t.get("zone")
    return (z[0] * ts, z[1] * ts, z[2] * ts, z[3] * ts) if z else None


def move_mechanism(m, dx, dy):
    """Desplaza un mecanismo dx, dy celdas."""
    for p in m.get("path", []):
        p[0] += dx
        p[1] += dy
    if m.get("tiles"):
        for t in m["tiles"]:
            if isinstance(t, dict):
                t["x"] += dx
                t["y"] += dy
            else:
                t[0] += dx
                t[1] += dy
    else:
        m["x"] += dx
        m["y"] += dy


def rename(level, old, new):
    """Cambia un id y todas las referencias a él (botones y destinos)."""
    for m in level.get("mechanisms", []):
        if m["id"] == old:
            m["id"] = new
    for t in level.get("triggers", []):
        if t["id"] == old:
            t["id"] = new
        if t.get("button") == old:
            t["button"] = new
        for a in t.get("do", []):
            if a.get("target") == old:
                a["target"] = new


def preview_states(level, trigger_id):
    """Estado de cada mecanismo después de que salte el disparador (y los que
    active en cadena con enable no cuentan: solo sus acciones directas)."""
    mechs = {m["id"]: m for m in level.get("mechanisms", [])}
    states = {mid: m.get("state", INITIAL_STATE.get(m["type"], "up")) for mid, m in mechs.items()}
    trig = next((t for t in level.get("triggers", []) if t["id"] == trigger_id), None)
    if trig and trig.get("when") == "button" and trig.get("button") in states:
        states[trig["button"]] = "down"
    for a in (trig or {}).get("do", []):
        m = mechs.get(a.get("target"))
        if not m:
            continue
        ops = OPS_BY_TYPE.get(m["type"], {})
        if a["action"] == "toggle" and m["type"] in TOGGLE:
            states[m["id"]] = TOGGLE[m["type"]][states[m["id"]]]
        elif ops.get(a["action"]):
            states[m["id"]] = ops[a["action"]]
    return states


# --- Dibujo ------------------------------------------------------------------

def _arrow(draw, x0, y0, x1, y1, color):
    draw.line([x0, y0, x1, y1], fill=color, width=2)
    ang = math.atan2(y1 - y0, x1 - x0)
    for da in (2.6, -2.6):
        draw.line([x1, y1, x1 + 9 * math.cos(ang + da), y1 + 9 * math.sin(ang + da)], fill=color, width=2)


def _center(box):
    x, y, w, h = box
    return x + w / 2, y + h / 2


def draw_overlay(img, paste, level, ts, vx, vy, tile_imgs, tile_key, selected=None, preview=None, screen=(640, 360)):
    """Dibuja mecanismos, zonas de disparadores y cables sobre `img` (la vista
    del editor, en píxeles del mundo desplazados por vx, vy). paste(im, x, y)
    pega una imagen en coordenadas de la vista (recortando lo que sobra).
    preview = estados de preview_states (o None: los iniciales).

    Lo semitransparente se dibuja en una capa aparte que luego se compone
    encima: ImageDraw no mezcla sobre una imagen RGBA, sustituye los píxeles
    (y en pantalla se verían oscuros)."""
    from PIL import Image
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    mechs = level.get("mechanisms", [])
    sel_kind, sel_i = (selected[0], selected[1]) if selected and len(selected) == 2 else (None, None)

    def state_of(m):
        if preview and m["id"] in preview:
            return preview[m["id"]]
        return m.get("state", INITIAL_STATE.get(m["type"], "up"))

    for i, m in enumerate(mechs):
        x, y, w, h = bounds(m, ts)
        x, y = x - vx, y - vy
        st = state_of(m)
        t = m["type"]
        if t == "group":
            for tile in m.get("tiles", []):
                im = tile_imgs.get(tile_key(tile))
                if im is not None:
                    if st == "hidden":
                        im = im.copy()
                        im.putalpha(im.getchannel("A").point(lambda v: v // 4))
                    paste(im, tile["x"] * ts - vx, tile["y"] * ts - vy)
            d.rectangle([x, y, x + w - 1, y + h - 1], outline=(255, 120, 200, 255))
        elif t == "door":
            fill = (150, 98, 52, 230) if st == "closed" else (150, 98, 52, 60)
            d.rectangle([x, y, x + w - 1, y + h - 1], fill=fill, outline=(40, 30, 30, 255), width=2)
            for px in range(int(x) + 6, int(x + w) - 4, 8):
                d.line([px, y + 2, px, y + h - 3], fill=(95, 60, 90, 255 if st == "closed" else 80))
        elif t == "spikes":
            base = y + ts
            d.rectangle([x, base - 3, x + w - 1, base - 1], fill=(95, 87, 79, 255))
            sh = ts * 0.6 if st == "out" else ts * 0.2
            a = 255 if st == "out" else 140
            for k in range(int(m.get("length", 1)) * 2):
                sx = x + k * ts / 2
                d.polygon([(sx + 1, base - 3), (sx + ts / 4, base - 3 - sh), (sx + ts / 2 - 1, base - 3)],
                          fill=(194, 195, 199, a), outline=(95, 87, 79, a))
        elif t == "button":
            base = y + ts
            d.rectangle([x + ts * 0.1, base - 4, x + ts * 0.9, base - 1], fill=(95, 87, 79, 255))
            cap = 2 if st == "down" else 7
            color = (0, 228, 54, 255) if st == "down" else (255, 0, 77, 255)
            d.rectangle([x + ts * 0.25, base - 4 - cap, x + ts * 0.75, base - 5], fill=color)
        elif t == "spawner":
            cx, cy = x + ts / 2, y + ts / 2
            d.ellipse([cx - 12, cy - 12, cx + 12, cy + 12], outline=(255, 119, 168, 255), width=2)
            d.text((cx - 3, cy - 6), "S", fill=(255, 119, 168, 255))
            d.text((x, y + ts + 1), m.get("character", "?"), fill=(255, 255, 255, 220))
        elif t == "platform":
            # El camino: líneas entre los puntos (donde estará su esquina) y
            # la plataforma en su sitio de salida.
            path = m.get("path", [])
            pts = [(p[0] * ts - vx + w / 2, p[1] * ts - vy + 5) for p in path]
            for (ax, ay), (bx, by) in zip(pts, pts[1:] + (pts[:1] if m.get("loop") == "loop" else [])):
                d.line([ax, ay, bx, by], fill=(255, 163, 0, 200), width=2)
            for k, (px, py) in enumerate(pts):
                d.ellipse([px - 4, py - 4, px + 4, py + 4], fill=(255, 163, 0, 255))
                d.text((px + 5, py - 12), str(k + 1), fill=(255, 255, 255, 230))
            d.rectangle([x, y, x + w - 1, y + 9], fill=(150, 98, 52, 255), outline=(0, 0, 0, 255))
            d.line([x, y, x + w - 1, y], fill=(255, 163, 0, 255))
        elif t == "falling":
            d.rectangle([x, y, x + w - 1, y + h - 1], fill=(194, 195, 199, 255))
            for bx in range(int(x), int(x + w), ts):
                d.rectangle([bx, y, bx + ts - 1, y + ts - 1], outline=(95, 87, 79, 255))
                d.line([bx + 4, y + 4, bx + ts - 5, y + ts - 5], fill=(95, 87, 79, 255))
        label_color = (255, 204, 51, 255) if (sel_kind == "mech" and sel_i == i) else (255, 255, 255, 230)
        d.text((x + 2, y - 11), m["id"], fill=label_color)
        if sel_kind == "mech" and sel_i == i:
            d.rectangle([x - 2, y - 2, x + w + 1, y + h + 1], outline=(255, 204, 51, 255), width=2)

    # Rutas de patrulla de los centinelas: puntos (centro de su baldosa) unidos,
    # y de vuelta al primero.
    for o in level.get("objects", []):
        route = o.get("route")
        if route:
            pts = [(p[0] * ts + ts / 2 - vx, p[1] * ts + ts / 2 - vy) for p in route]
            for (ax, ay), (bx, by) in zip(pts, pts[1:] + pts[:1]):
                d.line([ax, ay, bx, by], fill=(41, 173, 255, 200), width=2)
            for k, (px, py) in enumerate(pts):
                d.ellipse([px - 4, py - 4, px + 4, py + 4], fill=(41, 173, 255, 255))
                d.text((px + 5, py - 12), str(k + 1), fill=(255, 255, 255, 230))

    # Luces: su alcance (círculo o cono) y un sol en el centro.
    for i, l in enumerate((level.get("lighting") or {}).get("lights", [])):
        x, y, r = l["x"] - vx, l["y"] - vy, l.get("radius", 120)
        sel = sel_kind == "light" and sel_i == i
        col = (255, 204, 51, 255) if sel else (255, 236, 39, 160)
        if l.get("type") == "spot":
            for a in (l.get("direction", 90) - l.get("cone", 40) / 2, l.get("direction", 90) + l.get("cone", 40) / 2):
                d.line([x, y, x + r * math.cos(math.radians(a)), y + r * math.sin(math.radians(a))], fill=col, width=2)
            d.arc([x - r, y - r, x + r, y + r], l.get("direction", 90) - l.get("cone", 40) / 2,
                  l.get("direction", 90) + l.get("cone", 40) / 2, fill=col, width=2)
        else:
            d.ellipse([x - r, y - r, x + r, y + r], outline=col, width=2 if sel else 1)
        d.ellipse([x - 7, y - 7, x + 7, y + 7], fill=(255, 236, 39, 255), outline=(0, 0, 0, 255))
        d.text((x + 9, y - 6), l.get("id", ""), fill=(255, 255, 255, 230))

    for i, en in enumerate(level.get("entries", [])):
        x, y = en["x"] - vx, en["y"] - vy
        sel = sel_kind == "entry" and sel_i == i
        color = (255, 204, 51, 255) if sel else (0, 228, 54, 255)
        d.polygon([(x - 8, y - 18), (x + 8, y - 18), (x, y - 4)], fill=color)
        d.line([x - 10, y - 1, x + 10, y - 1], fill=color, width=2)
        d.text((x - 20, y - 32), en["id"], fill=(255, 255, 255, 240))
    for i, ex in enumerate(level.get("exits", [])):
        z = ex.get("zone")
        if not z:
            continue
        x, y, w, h = z[0] * ts - vx, z[1] * ts - vy, z[2] * ts, z[3] * ts
        sel = sel_kind == "exit" and sel_i == i
        d.rectangle([x, y, x + w - 1, y + h - 1], fill=(255, 119, 168, 50),
                    outline=(255, 204, 51, 255) if sel else (255, 119, 168, 255), width=2)
        d.text((x + 3, y + 3), f"→ {ex.get('to') or '?'}" + (f" ({ex['entry']})" if ex.get("entry") else ""),
               fill=(255, 255, 255, 240))

    by_id = {m["id"]: m for m in mechs}
    for i, t in enumerate(level.get("triggers", [])):
        zb = zone_box(t, ts)
        sel = sel_kind == "trigger" and sel_i == i
        if zb:
            x, y, w, h = zb[0] - vx, zb[1] - vy, zb[2], zb[3]
            d.rectangle([x, y, x + w - 1, y + h - 1], fill=(41, 173, 255, 45),
                        outline=(255, 204, 51, 255) if sel else (41, 173, 255, 255), width=2 if sel else 1)
            d.text((x + 3, y + 3), f"{t['id']}", fill=(255, 255, 255, 240))
        # Cables: de la zona (o del botón) a cada destino.
        if t.get("when") == "button" and t.get("button") in by_id:
            src = _center(bounds(by_id[t["button"]], ts))
        elif zb:
            src = _center(zb)
        else:
            src = None
        if src is None:
            continue
        for a in t.get("do", []):
            target = by_id.get(a.get("target"))
            if target is None:
                continue
            tx, ty = _center(bounds(target, ts))
            color = (255, 204, 51, 255) if sel else (255, 163, 0, 200)
            _arrow(d, src[0] - vx, src[1] - vy, tx - vx, ty - vy, color)
    if (level.get("view") or {}).get("mode") == "autoscroll":
        draw_waves(d, level, vx, vy, screen[0], screen[1], sel_i if sel_kind == "wave" else None)
    img.alpha_composite(layer)


# --- Panel de propiedades ----------------------------------------------------

class MechPanel(ttk.LabelFrame):
    """Propiedades del mecanismo o disparador seleccionado. `editor` es el
    LevelEditor: usa editor.level, push_undo, mark_dirty, request_render,
    editor.characters y editor.preview."""

    def __init__(self, parent, editor):
        super().__init__(parent, text="Mecanismo / disparador", padding=6)
        self.editor = editor
        self.kind = None
        self.index = None
        self.action_index = None
        self.body = ttk.Frame(self)
        self.body.pack(fill="both", expand=True)
        self.show(None, None)

    # Lo seleccionado.
    def item(self):
        lv = self.editor.level or {}
        if self.kind == "mech":
            return lv.get("mechanisms", [])[self.index]
        if self.kind == "trigger":
            return lv.get("triggers", [])[self.index]
        if self.kind == "entry":
            return lv.get("entries", [])[self.index]
        if self.kind == "object":
            return lv.get("objects", [])[self.index]
        if self.kind == "light":
            return (lv.get("lighting") or {}).get("lights", [])[self.index]
        if self.kind == "exit":
            return lv.get("exits", [])[self.index]
        if self.kind == "wave":
            return lv.get("waves", [])[self.index]
        return None

    def changed(self, rebuild=False):
        self.editor.mark_dirty()
        self.editor.request_render()
        if rebuild:
            self.show(self.kind, self.index, keep_action=True)

    def _clear(self):
        for w in self.body.winfo_children():
            w.destroy()

    def _row(self, label):
        r = ttk.Frame(self.body)
        r.pack(fill="x", pady=2)
        ttk.Label(r, text=label, width=14).pack(side="left")
        return r

    def _combo(self, label, values, names, current, on_set, width=22):
        r = self._row(label)
        box = ttk.Combobox(r, state="readonly", width=width, values=[names.get(v, v) for v in values])
        if current in values:
            box.current(values.index(current))
        box.pack(side="left")

        def picked(_e=None):
            self.editor.push_undo()
            on_set(values[box.current()])
            self.changed(rebuild=True)
        box.bind("<<ComboboxSelected>>", picked)
        return box

    def _number(self, label, value, lo, hi, step, on_set):
        r = self._row(label)
        var = tk.StringVar(value=f"{value:g}")
        sp = ttk.Spinbox(r, from_=lo, to=hi, increment=step, width=7, textvariable=var)
        sp.pack(side="left")

        def commit(_e=None):
            try:
                v = float(var.get())
            except ValueError:
                return
            v = max(lo, min(hi, v))
            self.editor.push_undo()
            on_set(int(v) if float(step).is_integer() else v)
            self.changed()
        sp.configure(command=commit)
        sp.bind("<Return>", commit)
        sp.bind("<FocusOut>", commit)
        return sp

    def _check(self, label, value, on_set):
        var = tk.BooleanVar(value=value)

        def toggled():
            self.editor.push_undo()
            on_set(bool(var.get()))
            self.changed()
        ttk.Checkbutton(self.body, text=label, variable=var, command=toggled).pack(anchor="w")

    def _id_row(self, item):
        r = self._row("Nombre")
        var = tk.StringVar(value=item["id"])
        e = ttk.Entry(r, textvariable=var, width=20)
        e.pack(side="left")

        def commit(_e=None):
            new = var.get().strip()
            if not new or new == item["id"]:
                return
            if new in used_ids(self.editor.level):
                self.editor.set_status(f"Ya hay algo llamado {new}", error=True)
                var.set(item["id"])
                return
            self.editor.push_undo()
            rename(self.editor.level, item["id"], new)
            self.changed()
        e.bind("<Return>", commit)
        e.bind("<FocusOut>", commit)

    def show(self, kind, index, keep_action=False):
        self.kind, self.index = kind, index
        if not keep_action:
            self.action_index = None
        self._clear()
        item = self.item() if kind else None
        if item is None:
            self.configure(text="Mecanismo / disparador")
            ttk.Label(self.body, text="Elige un mecanismo o una zona en el nivel\n(con un pincel de Mecanismos o "
                                      "Disparadores).", foreground="#777", wraplength=260).pack(anchor="w")
            return
        if kind == "mech":
            self._show_mech(item)
        elif kind == "entry":
            self.configure(text="Entrada (mundo de salas)")
            self._id_row(item)
            ttk.Label(self.body, text="Una salida de otra sala puede llevar aquí con este nombre.",
                      foreground="#777", wraplength=260).pack(anchor="w", pady=(6, 0))
        elif kind == "exit":
            self._show_exit(item)
        elif kind == "object" and self.editor.is_shop(item):
            self._show_shop(item)
        elif kind == "object":
            self._show_sentinel(item)
        elif kind == "light":
            self._show_light(item)
        elif kind == "wave":
            self._show_wave(item)
        else:
            self._show_trigger(item)

    def _show_mech(self, m):
        t = m["type"]
        self.configure(text=MECH_TYPES.get(t, t))
        self._id_row(m)
        if t in STATES:
            self._combo("Al empezar", STATES[t], STATE_NAMES, m.get("state", INITIAL_STATE[t]),
                        lambda v: m.__setitem__("state", v))
        if t in ("door", "group", "spikes", "platform", "falling"):
            def set_persistent(on):
                if on:
                    m["persistent"] = True
                else:
                    m.pop("persistent", None)
            self._check("Recuerda su estado (mundo de salas)", m.get("persistent", False), set_persistent)
        if t == "door":
            self._combo("Al abrirse", list(DOOR_OPEN), DOOR_OPEN, m.get("open", "slide_up"),
                        lambda v: m.__setitem__("open", v))

            def set_key(v):
                if v:
                    m["key"] = v
                else:
                    m.pop("key", None)
            self._combo("Cerradura", ["", "red", "blue", "card1", "card2", "card3"],
                        {"": "sin cerradura", "red": "llave roja", "blue": "llave azul", "card1": "tarjeta 1",
                         "card2": "tarjeta 2", "card3": "tarjeta 3"}, m.get("key", ""), set_key)
        elif t == "spikes":
            self._number("Largo (baldosas)", m.get("length", 1), 1, 50, 1, lambda v: m.__setitem__("length", v))
            cyc = m.get("cycle")

            def set_cycle(on):
                if on:
                    m["cycle"] = {"out": 1, "hidden": 2}
                else:
                    m.pop("cycle", None)
                self.show(self.kind, self.index)
            self._check("Salen y entran solos (ciclo)", cyc is not None, set_cycle)
            if cyc:
                self._number("Fuera (s)", cyc.get("out", 1), 0.1, 30, 0.1, lambda v: cyc.__setitem__("out", v))
                self._number("Dentro (s)", cyc.get("hidden", 2), 0.1, 30, 0.1,
                             lambda v: cyc.__setitem__("hidden", v))
        elif t == "button":
            self._combo("Se pulsa al", list(BUTTON_PRESS), BUTTON_PRESS, m.get("press", "both"),
                        lambda v: m.__setitem__("press", v))
        elif t == "platform":
            self._number("Ancho (baldosas)", m.get("w", 1), 1, 20, 1, lambda v: m.__setitem__("w", v))
            self._number("Velocidad (px/s)", m.get("speed", 60), 10, 600, 10, lambda v: m.__setitem__("speed", v))
            self._number("Espera (s)", m.get("wait", 0.5), 0, 10, 0.1, lambda v: m.__setitem__("wait", v))
            self._combo("Recorrido", list(PLATFORM_LOOP), PLATFORM_LOOP, m.get("loop", "pingpong"),
                        lambda v: m.__setitem__("loop", v))
            self._combo("Arranca", list(PLATFORM_START), PLATFORM_START, m.get("start", "always"),
                        lambda v: m.__setitem__("start", v))

            def set_push(on):
                if on:
                    m["push"] = True
                else:
                    m.pop("push", None)
            self._check("Empuja de lado y aplasta contra las paredes", m.get("push", False), set_push)
            ttk.Label(self.body, text="Camino (Mayús + clic en el nivel: añadir un punto):",
                      foreground="#555", wraplength=260).pack(anchor="w", pady=(6, 0))
            for k, p in enumerate(m.get("path", [])):
                r = ttk.Frame(self.body)
                r.pack(fill="x")
                ttk.Label(r, text=f"{k + 1}:  {p[0]}, {p[1]}").pack(side="left")

                def drop(k=k):
                    if len(m["path"]) <= 2:
                        self.editor.set_status("Un camino necesita al menos 2 puntos.", error=True)
                        return
                    self.editor.push_undo()
                    del m["path"][k]
                    if k == 0:
                        m["x"], m["y"] = m["path"][0]
                    self.changed(rebuild=True)
                ttk.Button(r, text="−", width=3, command=drop).pack(side="right")
        elif t == "falling":
            self._number("Ancho (baldosas)", m.get("w", 1), 1, 20, 1, lambda v: m.__setitem__("w", v))
            self._number("Tiembla (s)", m.get("shake", 0.5), 0, 5, 0.1, lambda v: m.__setitem__("shake", v))
            self._number("Vuelve tras (s)", m.get("respawn", 3), 0, 60, 0.5, lambda v: m.__setitem__("respawn", v))
            ttk.Label(self.body, text="0 = no vuelve.", foreground="#777").pack(anchor="w")
        elif t == "spawner":
            enemies = [cid for cid, c in self.editor.characters.items() if c.get("type") == "enemy"]
            names = {cid: spritelib.tr(self.editor.characters[cid].get("name")) or cid for cid in enemies}
            self._combo("Personaje", enemies, names, m.get("character"), lambda v: m.__setitem__("character", v))
        uses = [tr["id"] for tr in self.editor.level.get("triggers", [])
                if tr.get("button") == m["id"] or any(a.get("target") == m["id"] for a in tr.get("do", []))]
        ttk.Label(self.body, text=("Lo usan: " + ", ".join(uses)) if uses else "Ningún disparador lo usa todavía.",
                  foreground="#777", wraplength=260).pack(anchor="w", pady=(6, 0))

    def _show_light(self, l):
        self.configure(text="Foco" if l.get("type") == "spot" else "Luz")
        self._id_row(l)
        self._number("Radio (px)", l.get("radius", 120), 16, 1000, 8, lambda v: l.__setitem__("radius", v))
        self._number("Intensidad", l.get("intensity", 1), 0, 3, 0.1, lambda v: l.__setitem__("intensity", v))
        self._number("Parpadeo (0-1)", l.get("flicker", 0), 0, 1, 0.05, lambda v: l.__setitem__("flicker", v))
        colors = {"blanca": [255, 255, 255], "cálida": [255, 220, 160], "antorcha": [255, 170, 90],
                  "lámpara": [255, 200, 120], "fuego": [255, 140, 60],
                  "fría (luna)": [150, 180, 255], "verde": [120, 255, 140], "roja": [255, 80, 80]}
        current = next((k for k, v in colors.items() if v == list(l.get("color", []))), None)
        self._combo("Color", list(colors), {}, current, lambda v: l.__setitem__("color", colors[v]))
        if l.get("type") == "spot":
            self._number("Dirección (°)", l.get("direction", 90), -360, 360, 15, lambda v: l.__setitem__("direction", v))
            self._number("Apertura (°)", l.get("cone", 40), 5, 180, 5, lambda v: l.__setitem__("cone", v))
            self._number("Borde suave (0-1)", l.get("softness", 0.3), 0, 1, 0.05,
                         lambda v: l.__setitem__("softness", v))
        if l.get("type") == "spot":
            ttk.Label(self.body, text="0° = derecha, 90° = abajo, 180° = izquierda, 270° = arriba.",
                      foreground="#777").pack(anchor="w")

    def _show_wave(self, w):
        """Una oleada del autoscroll (core/waves.lua)."""
        self.configure(text=f"Oleada {self.index + 1}")
        enemies = [cid for cid, c in self.editor.characters.items()
                   if c.get("type") == "enemy" and "autoscroll" in c.get("views", [])]
        names = {cid: spritelib.tr(self.editor.characters[cid].get("name")) or cid for cid in enemies}
        self._combo("Enemigo", enemies, names, w.get("enemy"), lambda v: w.__setitem__("enemy", v))
        sw, sh = self.editor.screen_size()
        self._number("Sale a los (px)", w.get("at", 0), 0, scroll_span(self.editor.level, sw, sh), 8,
                     lambda v: w.__setitem__("at", v))
        self._number("Cuántos", w.get("count", 1), 1, 50, 1, lambda v: w.__setitem__("count", v))
        self._number("Uno cada (s)", w.get("interval", 0.3), 0.05, 10, 0.05, lambda v: w.__setitem__("interval", v))
        custom = isinstance(w.get("path"), list)
        options = list(PATH_PRESETS) + ["custom"]
        pnames = dict(PATH_PRESETS, custom="a mano (puntos)")

        def set_path(v):
            if v == "custom":
                if not isinstance(w.get("path"), list):
                    direction, _ = scroll_of(self.editor.level)
                    pts = path_points(w.get("path", "straight"), direction, sw, sh, w.get("lane", 0.5))
                    w["path"] = [[round(x), round(y)] for x, y in pts]
            else:
                w["path"] = v
        self._combo("Trayectoria", options, pnames, "custom" if custom else w.get("path", "straight"), set_path)
        if not custom:
            self._number("Carril (0-1)", w.get("lane", 0.5), 0, 1, 0.05, lambda v: w.__setitem__("lane", v))
        self._number("Separación (0-1)", w.get("lane_step", 0), -0.5, 0.5, 0.05,
                     lambda v: w.__setitem__("lane_step", v) if v else w.pop("lane_step", None))
        self._combo("Al acabar", list(WAVE_AFTER), WAVE_AFTER, w.get("after", "leave"),
                    lambda v: w.__setitem__("after", v))
        if custom:
            ttk.Label(self.body, text="Puntos, en px de la pantalla (Mayús + clic dentro del marco amarillo: "
                                      "añadir uno):", foreground="#555", wraplength=260).pack(anchor="w", pady=(6, 0))
            for k, p in enumerate(w["path"]):
                r = ttk.Frame(self.body)
                r.pack(fill="x")
                ttk.Label(r, text=f"{k + 1}:  {p[0]}, {p[1]}").pack(side="left")

                def drop(k=k):
                    if len(w["path"]) <= 2:
                        self.editor.set_status("Una trayectoria necesita al menos 2 puntos.", error=True)
                        return
                    self.editor.push_undo()
                    del w["path"][k]
                    self.changed(rebuild=True)
                ttk.Button(r, text="−", width=3, command=drop).pack(side="right")
        ttk.Label(self.body, text="La línea roja es el borde de la pantalla cuando sale la oleada; arrástrala "
                                  "para cambiar el momento.", foreground="#777", wraplength=260).pack(anchor="w",
                                                                                                     pady=(6, 0))

    def _show_shop(self, o):
        """Un vendedor (objeto con "shop" en elements.json): su lista de artículos."""
        self.configure(text="Vendedor: " + o["type"])
        objects = self.editor.elements.get("objects", {})
        values = ["map", "compass", "life"]
        names = {"map": "Mapa del nivel/zona", "compass": "Brújula", "life": "Ración (+1 vida)"}
        for d in objects.values():
            pick = d.get("pickup")
            if pick and pick not in values and pick != "coin":
                values.append(pick)
                names[pick] = d.get("label", pick)
        items = o.setdefault("items", [])
        ttk.Label(self.body, text="Lo que vende (artículo y precio en monedas):", foreground="#555",
                  wraplength=260).pack(anchor="w", pady=(0, 4))
        for k, entry in enumerate(items):
            f = ttk.Frame(self.body)
            f.pack(fill="x", pady=1)
            box = ttk.Combobox(f, state="readonly", width=18, values=[names.get(v, v) for v in values])
            if entry.get("item") in values:
                box.current(values.index(entry["item"]))
            box.pack(side="left")

            def picked(_e=None, entry=entry, box=box):
                self.editor.push_undo()
                entry["item"] = values[box.current()]
                self.changed()
            box.bind("<<ComboboxSelected>>", picked)
            var = tk.StringVar(value=str(entry.get("price", 5)))
            sp = ttk.Spinbox(f, from_=0, to=999, width=5, textvariable=var)
            sp.pack(side="left", padx=3)

            def price(_e=None, entry=entry, var=var):
                try:
                    v = max(0, int(float(var.get())))
                except ValueError:
                    return
                self.editor.push_undo()
                entry["price"] = v
                self.changed()
            sp.configure(command=price)
            sp.bind("<Return>", price)
            sp.bind("<FocusOut>", price)

            def drop(k=k):
                self.editor.push_undo()
                del items[k]
                self.changed(rebuild=True)
            ttk.Button(f, text="−", width=3, command=drop).pack(side="left")
            once = tk.BooleanVar(value=entry.get("once", False))

            def toggle(entry=entry, once=once):
                self.editor.push_undo()
                if once.get():
                    entry["once"] = True
                else:
                    entry.pop("once", None)
                self.changed()
            ttk.Checkbutton(f, text="una vez", variable=once, command=toggle).pack(side="left")

        def add():
            self.editor.push_undo()
            items.append({"item": "life", "price": 5})
            self.changed(rebuild=True)
        ttk.Button(self.body, text="Añadir artículo", command=add).pack(anchor="w", pady=4)
        ttk.Label(self.body, text="El mapa, la brújula y las mejoras se venden una sola vez. Las monedas se ponen "
                                  "con el objeto Moneda (o que las suelte un enemigo).", foreground="#777",
                  wraplength=260).pack(anchor="w")

    def _show_sentinel(self, o):
        """Un centinela (comportamiento sentinel): su ruta de patrulla."""
        self.configure(text="Centinela: " + o["type"])
        dirs = {"": "a la izquierda", "left": "a la izquierda", "right": "a la derecha", "up": "arriba",
                "down": "abajo"}
        self._combo("Mira (sin ruta)", ["left", "right", "up", "down"], dirs, o.get("dir", "left"),
                    lambda v: o.__setitem__("dir", v))
        self._number("Espera (s)", o.get("wait", 1), 0, 30, 0.5, lambda v: o.__setitem__("wait", v))
        ttk.Label(self.body, text="Ruta (Ctrl + clic en el nivel: añadir un punto):", foreground="#555",
                  wraplength=260).pack(anchor="w", pady=(6, 0))
        for k, p in enumerate(o.get("route", [])):
            r = ttk.Frame(self.body)
            r.pack(fill="x")
            ttk.Label(r, text=f"{k + 1}:  {p[0]}, {p[1]}").pack(side="left")

            def drop(k=k):
                self.editor.push_undo()
                del o["route"][k]
                if not o["route"]:
                    o.pop("route")
                self.changed(rebuild=True)
            ttk.Button(r, text="−", width=3, command=drop).pack(side="right")
        if not o.get("route"):
            ttk.Label(self.body, text="Sin ruta: se queda quieto en su sitio.", foreground="#777").pack(anchor="w")

    def _show_exit(self, ex):
        self.configure(text="Salida (mundo de salas)")
        rooms = world_rooms(self.editor.levels_dir().parent / "worlds")
        self._combo("Lleva a la sala", sorted(rooms), {}, ex.get("to"), lambda v: ex.__setitem__("to", v))
        entries = []
        target_level = rooms.get(ex.get("to"))
        if target_level:
            import json
            try:
                data = json.loads((self.editor.levels_dir() / f"{target_level}.json").read_text())
                entries = [e["id"] for e in data.get("entries", [])]
            except (OSError, ValueError):
                pass
        self._combo("Entrada", [""] + entries, {"": "(la primera / su inicio)"}, ex.get("entry", ""),
                    lambda v: ex.__setitem__("entry", v))
        ttk.Label(self.body, text="Las salidas por los bordes de la sala se ponen en el editor de mundos "
                                  "(tools/world-editor.py).", foreground="#777", wraplength=260).pack(
            anchor="w", pady=(6, 0))

    def _show_trigger(self, t):
        self.configure(text="Disparador")
        self._id_row(t)
        self._combo("Cuando", list(WHEN_NAMES), WHEN_NAMES, t.get("when", "player_enters"),
                    lambda v: t.__setitem__("when", v))
        when = t.get("when", "player_enters")
        mechs = self.editor.level.get("mechanisms", [])
        if when == "button":
            buttons = [m["id"] for m in mechs if m["type"] == "button"]
            self._combo("Botón", buttons, {}, t.get("button"), lambda v: t.__setitem__("button", v))
        if when == "timer":
            self._number("Segundos", t.get("seconds", 1), 0, 600, 0.5, lambda v: t.__setitem__("seconds", v))
        self._check("Solo una vez", t.get("once", True), lambda v: t.__setitem__("once", v))
        self._check("Activo desde el principio", t.get("enabled", True), lambda v: t.__setitem__("enabled", v))

        ttk.Label(self.body, text="Hace, en orden:", font=("TkDefaultFont", 9, "bold")).pack(anchor="w", pady=(8, 2))
        lb = tk.Listbox(self.body, height=6, exportselection=False)
        lb.pack(fill="x")
        for a in t.get("do", []):
            text = ACTION_NAMES.get(a["action"], a["action"])
            if a.get("target"):
                text += f" → {a['target']}"
            if a.get("name"):
                text += f" ({a['name']})"
            if a.get("delay"):
                text += f"  +{a['delay']:g} s"
            lb.insert("end", text)
        if self.action_index is not None and self.action_index < lb.size():
            lb.selection_set(self.action_index)

        def select(_e=None):
            sel = lb.curselection()
            self.action_index = sel[0] if sel else None
            self.show(self.kind, self.index, keep_action=True)
        lb.bind("<<ListboxSelect>>", select)

        row = ttk.Frame(self.body)
        row.pack(fill="x", pady=2)

        def add():
            self.editor.push_undo()
            target = next((m["id"] for m in mechs), None)
            t.setdefault("do", []).append({"action": "toggle", "target": target} if target else {"action": "sfx",
                                                                                                    "name": ""})
            self.action_index = len(t["do"]) - 1
            self.changed(rebuild=True)

        def remove():
            if self.action_index is None:
                return
            self.editor.push_undo()
            del t["do"][self.action_index]
            self.action_index = None
            self.changed(rebuild=True)

        def move(dlt):
            i = self.action_index
            if i is None or not 0 <= i + dlt < len(t["do"]):
                return
            self.editor.push_undo()
            t["do"][i], t["do"][i + dlt] = t["do"][i + dlt], t["do"][i]
            self.action_index = i + dlt
            self.changed(rebuild=True)
        for text, cmd in (("+", add), ("−", remove), ("▲", lambda: move(-1)), ("▼", lambda: move(1))):
            ttk.Button(row, text=text, width=3, command=cmd).pack(side="left", padx=1)

        if self.action_index is not None and self.action_index < len(t.get("do", [])):
            self._show_action(t["do"][self.action_index], mechs)

        preview_on = self.editor.preview == t["id"]
        ttk.Button(self.body, text="Dejar de probar" if preview_on else "Probar este disparador",
                   command=self.toggle_preview).pack(anchor="w", pady=(8, 0))

    def _show_action(self, a, mechs):
        frame = ttk.LabelFrame(self.body, text="Acción", padding=4)
        frame.pack(fill="x", pady=4)
        old_body, self.body = self.body, frame
        try:
            self._combo("Qué", ACTIONS, ACTION_NAMES, a.get("action"), lambda v: a.__setitem__("action", v))
            act = a.get("action")
            if act in ("enable", "disable"):
                targets = [tr["id"] for tr in self.editor.level.get("triggers", [])]
            elif act == "reveal":
                targets = [m["id"] for m in mechs]
            else:
                targets = [m["id"] for m in mechs if act in OPS_BY_TYPE.get(m["type"], {})]
                targets += self._remote_targets(act)
            if act == "cutscene":
                self._combo("Cuál", list_cutscenes(self.editor.levels_dir().parent), {}, a.get("name"),
                            lambda v: a.__setitem__("name", v))
            if act == "light":
                lights = [l["id"] for l in (self.editor.level.get("lighting") or {}).get("lights", []) if l.get("id")]
                self._combo("Ambiente", ["", "day", "dusk", "night", "dark"], {"": "(no cambiar)", **PRESET_NAMES},
                            a.get("preset", ""), lambda v: a.__setitem__("preset", v) if v else a.pop("preset", None))
                self._combo("Luz", [""] + lights, {"": "(ninguna)"}, a.get("target", ""),
                            lambda v: a.__setitem__("target", v) if v else a.pop("target", None))
                self._check("Encendida", a.get("on", True), lambda v: a.__setitem__("on", v))
            if act not in ("sfx", "music", "shake", "flash", "cutscene", "light"):
                self._combo("Sobre", targets, {}, a.get("target"), lambda v: a.__setitem__("target", v))
            self._number("Retardo (s)", a.get("delay", 0), 0, 60, 0.1, lambda v: a.__setitem__("delay", v))
            if act == "reveal":
                self._combo("Modo", REVEAL_MODES, {}, a.get("mode", "auto"), lambda v: a.__setitem__("mode", v))
                self._number("Tiempo (s)", a.get("time", 1), 0.1, 10, 0.1, lambda v: a.__setitem__("time", v))
            if act == "music":
                import spritelib
                tracks = ["none"] + spritelib.list_music()
                self._combo("Pista", tracks, {"none": "(silencio)"}, a.get("name", "none"),
                            lambda v: a.__setitem__("name", v))
            if act == "sfx":
                r = self._row("Nombre")
                var = tk.StringVar(value=a.get("name", ""))
                e = ttk.Entry(r, textvariable=var, width=18)
                e.pack(side="left")

                def commit(_e=None):
                    self.editor.push_undo()
                    a["name"] = var.get().strip()
                    self.changed()
                e.bind("<Return>", commit)
                e.bind("<FocusOut>", commit)
            if act == "shake":
                self._number("Tiempo (s)", a.get("time", 0.3), 0.05, 5, 0.05, lambda v: a.__setitem__("time", v))
                self._number("Fuerza (px)", a.get("amount", 4), 1, 20, 1, lambda v: a.__setitem__("amount", v))
        finally:
            self.body = old_body

    def _remote_targets(self, act):
        """Mecanismos de otras salas del mismo mundo ("sala:id"): un botón
        aquí puede abrir una puerta allí (se aplica al entrar en esa sala)."""
        levels = self.editor.levels_dir()
        return remote_targets(levels.parent / "worlds", levels, self.editor.level_name, act)

    def toggle_preview(self):
        t = self.item()
        self.editor.preview = None if self.editor.preview == t["id"] else t["id"]
        self.editor.request_render()
        self.show(self.kind, self.index, keep_action=True)
