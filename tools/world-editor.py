#!/usr/bin/env python3
"""Editor de mundos de salas (core/world.lua) y de las reglas del juego
(data/game.json). Ver docs/tecnica/mundos.md.

  tools/world-editor.py [--game game_poc] [--world demo_mundo]

Pestaña "Mundo":
  - las salas son rectángulos en la rejilla del mapa del mundo (arrástralas
    para moverlas); cada una es un nivel del editor de niveles;
  - a la derecha, la sala elegida: su nivel, su tamaño en el mapa, su zona y
    sus salidas por los bordes (a qué sala y a qué entrada);
  - las flechas son las salidas (las de los bordes, continuas; las de las
    zonas del nivel, de puntos); abajo, los avisos: salidas a salas que no
    existen, salas a las que no se puede llegar, niveles que faltan.
Pestaña "Juego": jugadores (máximo, fuego amigo, vidas compartidas) y el
mapa (modo, actualización, brújula, minimapa).

Guarda src/data/worlds/<mundo>.json (y worlds/index.json) y src/data/game.json.
"""

import argparse
import copy
import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import tkinter as tk
    from tkinter import messagebox, simpledialog, ttk
    import spritelib
    from tkwidgets import LangPicker
except ImportError as e:  # pragma: no cover
    sys.exit(f"Falta una dependencia ({e}). Ejecuta: scripts/install-deps.sh world-editor")

NAME_RE = re.compile(r"^[a-z0-9_]+$")
EDGES = {"left": "Izquierda", "right": "Derecha", "top": "Arriba", "bottom": "Abajo"}
TRANSITIONS = {"slide": "Desplazar la pantalla", "fade": "Fundido a negro", "cut": "Corte"}
COLORS = ["DARK_BLUE", "DARK_PURPLE", "DARK_GREEN", "BROWN", "DARK_GRAY", "RED", "ORANGE", "INDIGO"]
PICO = {"DARK_BLUE": "#1d2b53", "DARK_PURPLE": "#7e2553", "DARK_GREEN": "#008751", "BROWN": "#ab5236",
        "DARK_GRAY": "#5f574f", "RED": "#ff004d", "ORANGE": "#ffa300", "INDIGO": "#83769c"}
LOCKABLE = {"double_jump": "doble salto", "shoot": "disparar", "crouch": "agacharse"}
CELL = 120  # px de cada celda de la rejilla del mapa del mundo


# --- Datos (sin ventana: se prueban en tests/gui/world_editor_smoke.py) ------

def new_world(name, first_level, character=None):
    w = {"name": name, "transition": "slide", "start": {"room": first_level},
         "zones": {}, "rooms": {first_level: {"level": first_level, "map": [0, 0, 1, 1], "exits": []}}}
    if character:
        w["character"] = character
    return w


def free_spot(world):
    """Primera celda libre a la derecha de las salas."""
    x1 = max((r["map"][0] + r["map"][2] for r in world["rooms"].values()), default=0)
    return [x1, 0]


def add_room(world, rid, level):
    world["rooms"][rid] = {"level": level, "map": free_spot(world) + [1, 1], "exits": []}


def rename_room(world, old, new):
    world["rooms"][new] = world["rooms"].pop(old)
    for r in world["rooms"].values():
        for e in r.get("exits", []):
            if e.get("to") == old:
                e["to"] = new
    if world["start"].get("room") == old:
        world["start"]["room"] = new


def set_edge_exit(world, rid, edge, to, entry=None):
    """Pone (o quita, con to vacío) la salida de un borde."""
    exits = [e for e in world["rooms"][rid].get("exits", []) if e.get("edge") != edge]
    if to:
        e = {"edge": edge, "to": to}
        if entry:
            e["entry"] = entry
        exits.append(e)
    world["rooms"][rid]["exits"] = exits


def edge_exit(world, rid, edge):
    return next((e for e in world["rooms"][rid].get("exits", []) if e.get("edge") == edge), None)


def load_level(levels_dir, name):
    try:
        return json.loads((levels_dir / f"{name}.json").read_text())
    except (OSError, ValueError):
        return None


def all_exits(world, rid, levels_dir):
    """Salidas de una sala: las de borde (mundo) y las de zona (nivel)."""
    out = list(world["rooms"][rid].get("exits", []))
    lv = load_level(levels_dir, world["rooms"][rid]["level"])
    out += (lv or {}).get("exits", [])
    return out


def problems(world, levels_dir):
    """Avisos: niveles que faltan, salidas a salas que no existen, entradas
    que no existen y salas a las que no se llega desde la de inicio."""
    out = []
    rooms = world["rooms"]
    for rid, r in sorted(rooms.items()):
        if load_level(levels_dir, r["level"]) is None:
            out.append(f"La sala {rid}: no existe el nivel {r['level']}.")
        for e in all_exits(world, rid, levels_dir):
            to = e.get("to")
            if to not in rooms:
                out.append(f"La sala {rid}: una salida lleva a '{to or '?'}', que no existe.")
            elif e.get("entry"):
                lv = load_level(levels_dir, rooms[to]["level"]) or {}
                if e["entry"] not in [en["id"] for en in lv.get("entries", [])]:
                    out.append(f"La sala {rid}: la entrada '{e['entry']}' no está en {to}.")
    start = world.get("start", {}).get("room")
    if start not in rooms:
        out.append("La sala de inicio no existe.")
        return out
    seen, todo = {start}, [start]
    while todo:
        rid = todo.pop()
        for e in all_exits(world, rid, levels_dir):
            if e.get("to") in rooms and e["to"] not in seen:
                seen.add(e["to"])
                todo.append(e["to"])
    for rid in sorted(set(rooms) - seen):
        out.append(f"No se puede llegar a la sala {rid} desde la de inicio.")
    return out


# --- Ventana -----------------------------------------------------------------

class WorldEditor(tk.Tk):
    def __init__(self, game=None, world=None):
        super().__init__()
        self.title("Editor de mundos")
        self.geometry("1400x860")
        self.world = None
        self.world_id = None
        self.room = None          # sala elegida
        self.drag = None
        self.dirty = False
        self._build_ui()
        self.bind("<Control-s>", lambda e: self.save())
        games = spritelib.list_games()
        self.game_box["values"] = games
        if games:
            self.select_game(game if game in games else games[0], world)
        self.protocol("WM_DELETE_WINDOW", self.on_close)

    # Rutas del juego elegido.
    def data_dir(self):
        return spritelib.GAME_DIR / "src/data"

    def worlds_dir(self):
        return self.data_dir() / "worlds"

    def levels_dir(self):
        return self.data_dir() / "levels"

    def list_worlds(self):
        return sorted(p.stem for p in self.worlds_dir().glob("*.json") if p.name != "index.json")

    def list_levels(self):
        return sorted(p.stem for p in self.levels_dir().glob("*.json") if p.name != "index.json")

    def _build_ui(self):
        bar = ttk.Frame(self, padding=4)
        bar.pack(fill="x")
        ttk.Label(bar, text="Juego:").pack(side="left")
        self.game_box = ttk.Combobox(bar, state="readonly", width=12)
        self.game_box.pack(side="left", padx=(2, 10))
        self.game_box.bind("<<ComboboxSelected>>", lambda e: self.select_game(self.game_box.get()))
        ttk.Label(bar, text="Mundo:").pack(side="left")
        self.world_box = ttk.Combobox(bar, state="readonly", width=18)
        self.world_box.pack(side="left", padx=2)
        self.world_box.bind("<<ComboboxSelected>>", lambda e: self.open_world(self.world_box.get()))
        for text, cmd in (("Nuevo mundo…", self.new_world), ("Guardar (Ctrl+S)", self.save),
                          ("Probar", self.play)):
            ttk.Button(bar, text=text, command=cmd).pack(side="left", padx=3)
        # El idioma de los textos (el nombre del mundo y de las zonas, el título).
        self.lang_picker = LangPicker(bar, self.on_lang)
        self.status = ttk.Label(bar, text="", foreground="#555")
        self.status.pack(side="left", padx=10)

        self.tabs = ttk.Notebook(self)
        self.tabs.pack(fill="both", expand=True)
        self.world_tab = ttk.Frame(self.tabs, padding=6)
        self.game_tab = ttk.Frame(self.tabs, padding=10)
        self.tabs.add(self.world_tab, text="  Mundo  ")
        self.tabs.add(self.game_tab, text="  Juego (data/game.json)  ")

        # Mundo: rejilla a la izquierda, panel a la derecha, avisos abajo.
        top = ttk.Frame(self.world_tab)
        top.pack(fill="x")
        ttk.Label(top, text="Nombre").pack(side="left")
        self.name_var = tk.StringVar()
        e = ttk.Entry(top, textvariable=self.name_var, width=28)
        e.pack(side="left", padx=4)
        e.bind("<KeyRelease>", lambda ev: self.on_world_field())
        ttk.Label(top, text="Transición").pack(side="left", padx=(12, 2))
        self.trans_box = ttk.Combobox(top, state="readonly", width=22, values=list(TRANSITIONS.values()))
        self.trans_box.pack(side="left")
        self.trans_box.bind("<<ComboboxSelected>>", lambda ev: self.on_world_field())
        ttk.Button(top, text="Añadir sala…", command=self.add_room).pack(side="left", padx=(16, 3))
        ttk.Button(top, text="Quitar sala", command=self.remove_room).pack(side="left", padx=3)
        ttk.Button(top, text="Empezar aquí", command=self.set_start).pack(side="left", padx=3)
        ttk.Button(top, text="Zonas…", command=self.edit_zones).pack(side="left", padx=3)
        # Metroidvania: habilidades bloqueadas hasta coger su mejora.
        ttk.Label(top, text="   Hay que conseguir:").pack(side="left")
        self.locked_vars = {}
        for ab, label in LOCKABLE.items():
            var = tk.BooleanVar()
            ttk.Checkbutton(top, text=label, variable=var, command=self.on_locked).pack(side="left")
            self.locked_vars[ab] = var

        mid = ttk.Frame(self.world_tab)
        mid.pack(fill="both", expand=True, pady=6)
        self.canvas = tk.Canvas(mid, background="#1a1c24", highlightthickness=0)
        self.canvas.pack(side="left", fill="both", expand=True)
        self.canvas.bind("<ButtonPress-1>", self.on_down)
        self.canvas.bind("<B1-Motion>", self.on_drag)
        self.canvas.bind("<ButtonRelease-1>", lambda e: setattr(self, "drag", None))
        self.canvas.bind("<Configure>", lambda e: self.draw())
        self.panel = ttk.LabelFrame(mid, text="Sala", padding=8, width=330)
        self.panel.pack(side="left", fill="y", padx=(8, 0))
        self.panel.pack_propagate(False)
        self.warn = tk.Text(self.world_tab, height=5, foreground="#a33", background="#f6f0f0", relief="flat")
        self.warn.pack(fill="x")

        self._build_game_tab()

    # --- Pestaña Juego ----------------------------------------------------

    def _build_game_tab(self):
        g = self.game_tab
        self.game_vars = {}

        def row(r, label, widget):
            ttk.Label(g, text=label, width=34).grid(row=r, column=0, sticky="w", pady=3)
            widget.grid(row=r, column=1, sticky="w")

        ttk.Label(g, text="Jugadores", font=("TkDefaultFont", 10, "bold")).grid(row=0, column=0, sticky="w")
        v = self.game_vars[("players", "max")] = tk.IntVar(value=1)
        row(1, "Cuántos pueden jugar a la vez (1-4)", ttk.Spinbox(g, from_=1, to=4, textvariable=v, width=5))
        v = self.game_vars[("players", "friendly_fire")] = tk.BooleanVar()
        row(2, "Fuego amigo", ttk.Checkbutton(g, variable=v))
        v = self.game_vars[("players", "shared_lives")] = tk.BooleanVar()
        row(3, "Vidas compartidas", ttk.Checkbutton(g, variable=v))
        v = self.game_vars[("inventory", "enabled")] = tk.BooleanVar()
        f4 = ttk.Frame(g)
        ttk.Checkbutton(f4, variable=v).pack(side="left")
        ttk.Label(f4, text="sigilo: saltar cambia el objeto en la vista desde arriba", foreground="#666").pack(
            side="left", padx=6)
        row(4, "Inventario con objeto equipado", f4)
        ttk.Label(g, text="Mapa", font=("TkDefaultFont", 10, "bold")).grid(row=5, column=0, sticky="w", pady=(12, 0))
        v = self.game_vars[("map", "enabled")] = tk.BooleanVar(value=True)
        row(6, "Hay mapa (botón C / Y)", ttk.Checkbutton(g, variable=v))
        for r, key, label, values in (
                (7, "mode", "Cómo se consigue", ["always", "explore", "item", "item+explore"]),
                (8, "update", "Cuándo se apunta lo visto", ["realtime", "rest"]),
                (9, "compass", "Te ves en el mapa", ["always", "item"]),
                (10, "minimap", "Minimapa", ["corner", "off"])):
            v = self.game_vars[("map", key)] = tk.StringVar()
            row(r, label, ttk.Combobox(g, state="readonly", values=values, textvariable=v, width=16))
        ttk.Label(g, text="always: entero · explore: lo visto · item: con el objeto Mapa · item+explore: las dos "
                          "(Hollow Knight). rest: se apunta al descansar en un banco. item (brújula): solo con la "
                          "Brújula.", foreground="#666", wraplength=700).grid(row=11, column=0, columnspan=2,
                                                                             sticky="w", pady=8)
        ttk.Label(g, text="Pantalla de título", font=("TkDefaultFont", 10, "bold")).grid(row=12, column=0, sticky="w",
                                                                                     pady=(12, 0))
        v = self.game_vars[("info", "title")] = tk.StringVar()
        row(13, "Título del juego", ttk.Entry(g, textvariable=v, width=30))
        v = self.game_vars[("info", "music")] = tk.StringVar()
        self.title_music_box = ttk.Combobox(g, state="readonly", textvariable=v, width=28)
        row(14, "Música del título (vacío = silencio)", self.title_music_box)
        # Logotipo (una imagen de assets/images.json), "Nueva partida" y la
        # lista de niveles (core/kit/scenes/title.lua).
        v = self.game_vars[("info", "logo")] = tk.StringVar()
        self.logo_box = ttk.Combobox(g, state="readonly", textvariable=v, width=28)
        row(15, "Logotipo (vacío = el título escrito)", self.logo_box)
        v = self.game_vars[("info", "start")] = tk.StringVar()
        self.start_box = ttk.Combobox(g, state="readonly", textvariable=v, width=28)
        row(16, "Nueva partida empieza en (vacío = no sale)", self.start_box)
        v = self.game_vars[("info", "level_select")] = tk.BooleanVar(value=True)
        f17 = ttk.Frame(g)
        ttk.Checkbutton(f17, variable=v).pack(side="left")
        ttk.Label(f17, text="desmarcado: solo Nueva partida y Continuar (con el debug, F1, sale igual)",
                  foreground="#666").pack(side="left", padx=6)
        row(17, "Lista de niveles y mundos", f17)
        # Fuentes (tools/fonts.py, docs/tecnica/fuentes.md).
        ttk.Label(g, text="Letras (fuentes)", font=("TkDefaultFont", 10, "bold")).grid(row=18, column=0, sticky="w",
                                                                                     pady=(12, 0))
        self.font_vars = {k: tk.StringVar() for k in ("file", "size", "scale", "title_file", "title_size")}
        self.font_boxes = []
        for r, key, label in ((19, "file", "Fuente del juego (vacío = la de Usagi)"),
                              (21, "title_file", "Fuente de los títulos (vacío = la misma)")):
            box = ttk.Combobox(g, state="readonly", textvariable=self.font_vars[key], width=28)
            self.font_boxes.append(box)
            row(r, label, box)
        row(20, "  su tamaño de diseño (px) y escala", self._pair(g, "size", "scale"))
        row(22, "  su tamaño de diseño (px)", ttk.Spinbox(g, from_=4, to=64, textvariable=self.font_vars["title_size"],
                                                         width=5))
        self.bake_button = ttk.Button(g, text="Preparar las letras (fonts.py + pack-sprites.py)",
                                      command=self.bake_fonts)
        self.bake_button.grid(row=23, column=1, sticky="w", pady=4)
        ttk.Label(g, text="Usa el tamaño para el que se dibujó la fuente (monogram 15, Silver 18): a otro, se ve "
                          "borrosa. Escala: 2 con la de Usagi (es pequeña), 1 con una grande. Antes de usar una "
                          "fuente, apunta su licencia en docs/tecnica/fuentes.md.", foreground="#666",
                  wraplength=700).grid(row=24, column=0, columnspan=2, sticky="w")
        # Idiomas (core/i18n.lua, docs/tecnica/idiomas.md).
        ttk.Label(g, text="Idiomas", font=("TkDefaultFont", 10, "bold")).grid(row=26, column=0, sticky="w",
                                                                             pady=(12, 0))
        self.lang_default = tk.StringVar(value="es")
        row(27, "Idioma de partida", ttk.Combobox(g, state="readonly", values=list(spritelib.LANG_NAMES),
                                                  textvariable=self.lang_default, width=6))
        f28 = ttk.Frame(g)
        self.lang_vars = {}
        for code, name in spritelib.LANG_NAMES.items():
            v = self.lang_vars[code] = tk.BooleanVar()
            ttk.Checkbutton(f28, text=name, variable=v).pack(side="left", padx=(0, 6))
        row(28, "El jugador puede elegir", f28)
        ttk.Button(g, text="Guardar data/game.json", command=self.save_game).grid(row=29, column=1, sticky="w")

    def _pair(self, parent, a, b):
        f = ttk.Frame(parent)
        ttk.Spinbox(f, from_=4, to=64, textvariable=self.font_vars[a], width=5).pack(side="left")
        ttk.Spinbox(f, from_=1, to=8, textvariable=self.font_vars[b], width=4).pack(side="left", padx=6)
        return f

    def bake_fonts(self):
        """Guarda game.json, hornea las letras (tools/fonts.py) y las empaqueta
        (pack-sprites). En este mismo proceso: también funciona con las
        herramientas compiladas."""
        import fonts as fontlib
        if not self.save_game():
            return
        log = []
        try:
            fontlib.prepare(str(spritelib.ROOT / "bin/usagi"), log=log.append)
            spritelib.pack_all(log=log.append)
        except (FileNotFoundError, RuntimeError, ValueError, OSError) as e:
            self.set_status(f"No se pudieron preparar las letras: {e}")
            return
        self.set_status("Letras preparadas: src/font.png y sprites.png")

    def game_json_path(self):
        return self.data_dir() / "game.json"

    def load_game(self):
        try:
            data = json.loads(self.game_json_path().read_text())
        except (OSError, ValueError):
            data = {}
        defaults = {("players", "max"): 1, ("players", "friendly_fire"): False, ("players", "shared_lives"): False,
                    ("map", "enabled"): True, ("map", "mode"): "always", ("map", "update"): "realtime",
                    ("map", "compass"): "always", ("map", "minimap"): "corner", ("info", "title"): "USAGI CORE",
                    ("info", "music"): "", ("inventory", "enabled"): False, ("info", "logo"): "",
                    ("info", "start"): "", ("info", "level_select"): True}
        self.title_music_box.configure(values=[""] + spritelib.list_music())
        self.logo_box.configure(values=[""] + sorted(spritelib.load_images_def().get("images", {})))
        self.start_box.configure(values=[""] + [f"world:{w}" for w in self.list_worlds()] + self.list_levels())
        for (sec, key), var in self.game_vars.items():
            v = data.get(sec, {}).get(key, defaults[(sec, key)])
            var.set(spritelib.tr(v) if (sec, key) == ("info", "title") else v)
        self.game_data = data
        lang = data.get("languages") or {}
        self.lang_default.set(lang.get("default", "es"))
        avail = lang.get("available") or [self.lang_default.get()]
        for code, v in self.lang_vars.items():
            v.set(code in avail)
        import fonts as fontlib  # tools/fonts.py
        names = [""] + fontlib.available()
        for box in self.font_boxes:
            box.configure(values=names)
        f = data.get("font") or {}
        title = (f.get("fonts") or {}).get(f.get("title") or "", {})
        self.font_vars["file"].set(f.get("file", ""))
        self.font_vars["size"].set(f.get("size", 16))
        self.font_vars["scale"].set(f.get("scale", 2))
        self.font_vars["title_file"].set(title.get("file", ""))
        self.font_vars["title_size"].set(title.get("size", 16))

    def save_game(self):
        data = copy.deepcopy(getattr(self, "game_data", {}))
        for (sec, key), var in self.game_vars.items():
            v = var.get()
            if (sec, key) == ("info", "title"):   # en el idioma que se edita
                v = spritelib.set_tr((self.game_data or {}).get("info", {}).get("title") if hasattr(self, "game_data")
                                     else None, v)
            data.setdefault(sec, {})[key] = v
        # Los idiomas: el de partida siempre está entre los que se eligen.
        avail = [c for c, v in self.lang_vars.items() if v.get()]
        default = self.lang_default.get() or "es"
        if default not in avail:
            avail.insert(0, default)
        if avail == ["es"] and default == "es":
            data.pop("languages", None)
        else:
            data["languages"] = {"default": default, "available": avail}
        # El marcador tiene sitio para 4 (core/config.lua, Config.MAX_PLAYERS).
        try:
            data["players"]["max"] = max(1, min(4, int(data["players"]["max"])))
        except (TypeError, ValueError):
            data["players"]["max"] = 1
        for key in ("music", "logo", "start"):       # vacío = sin él
            if not data.get("info", {}).get(key):
                data["info"].pop(key, None)
        if data["info"].get("level_select") is True:  # lo normal: no hace falta escribirlo
            data["info"].pop("level_select")
        fv = {k: v.get() for k, v in self.font_vars.items()}
        try:
            font = {"scale": int(fv["scale"] or 2)}
            if fv["file"]:
                font.update({"file": fv["file"], "size": int(fv["size"] or 16)})
            if fv["title_file"]:
                font["fonts"] = {"titulo": {"file": fv["title_file"], "size": int(fv["title_size"] or 16)}}
                font["title"] = "titulo"
        except ValueError:
            self.set_status("Los tamaños de las letras tienen que ser números")
            return False
        data["font"] = font
        self.game_json_path().write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
        self.game_data = data
        # Puede haber cambiado la lista de idiomas.
        self.lang_picker.refresh()
        if self.lang_picker.visible:
            self.lang_picker.pack(side="left", padx=(10, 2), before=self.status)
        else:
            self.lang_picker.pack_forget()
        self.set_status("Guardado data/game.json")
        return True

    # --- Mundos -----------------------------------------------------------

    def set_status(self, text):
        self.status.configure(text=text)

    def select_game(self, game, world=None):
        spritelib.use_game(game)
        self.game_box.set(game)
        self.lang_picker.refresh()
        if self.lang_picker.visible:
            self.lang_picker.pack(side="left", padx=(10, 2), before=self.status)
        else:
            self.lang_picker.pack_forget()
        self.load_game()
        worlds = self.list_worlds()
        self.world_box["values"] = worlds
        if worlds:
            self.open_world(world if world in worlds else worlds[0])
        else:
            self.world = None
            self.draw()

    def open_world(self, wid):
        self.world = json.loads((self.worlds_dir() / f"{wid}.json").read_text())
        self.world.setdefault("zones", {})
        self.world.setdefault("start", {})
        self.world_id = wid
        self.world_box.set(wid)
        self.room = self.world.get("start", {}).get("room")
        self.dirty = False
        self.load_world_fields()
        self.show_room()
        self.draw()

    def load_world_fields(self):
        self.name_var.set(spritelib.tr(self.world.get("name")) or self.world_id)
        for ab, var in self.locked_vars.items():
            var.set(ab in self.world.get("locked", []))
        self.trans_box.set(TRANSITIONS.get(self.world.get("transition", "fade")))

    def on_world_field(self):
        if not self.world:
            return
        self.world["name"] = spritelib.set_tr(self.world.get("name"), self.name_var.get())
        names = {v: k for k, v in TRANSITIONS.items()}
        self.world["transition"] = names.get(self.trans_box.get(), "fade")
        self.mark_dirty()

    def on_lang(self):
        """Otro idioma: los textos en ese idioma."""
        self.load_game()
        if self.world:
            self.name_var.set(spritelib.tr(self.world.get("name")) or self.world_id)

    def on_locked(self):
        if not self.world:
            return
        locked = [ab for ab, var in self.locked_vars.items() if var.get()]
        if locked:
            self.world["locked"] = locked
        else:
            self.world.pop("locked", None)
        self.mark_dirty()

    def mark_dirty(self):
        self.dirty = True
        self.title("Editor de mundos *")

    def new_world(self):
        name = simpledialog.askstring("Nuevo mundo", "Nombre del archivo (a-z, 0-9 y _):", parent=self)
        if not name or not NAME_RE.match(name.strip()):
            return
        levels = self.list_levels()
        if not levels:
            messagebox.showerror("Sin niveles", "Haz antes algún nivel con el editor de niveles.")
            return
        self.create_world(name.strip(), levels[0])

    def create_world(self, wid, first_level):
        self.world = new_world(wid, first_level)
        self.world_id = wid
        self.room = first_level
        self.save()
        self.world_box["values"] = self.list_worlds()
        self.world_box.set(wid)
        self.load_world_fields()
        self.show_room()
        self.draw()

    def add_room(self, level=None, rid=None):
        if not self.world:
            return
        if level is None:
            level = simpledialog.askstring("Añadir sala", "Nivel de la sala (nombre del archivo):\n"
                                           + ", ".join(self.list_levels()), parent=self)
            if not level:
                return
        rid = rid or level
        if rid in self.world["rooms"]:
            messagebox.showerror("Ya existe", f"Ya hay una sala {rid}.")
            return
        add_room(self.world, rid, level)
        self.room = rid
        self.mark_dirty()
        self.show_room()
        self.draw()

    def remove_room(self):
        if not self.world or not self.room or len(self.world["rooms"]) <= 1:
            return
        del self.world["rooms"][self.room]
        self.room = next(iter(self.world["rooms"]))
        self.mark_dirty()
        self.show_room()
        self.draw()

    def set_start(self):
        if self.world and self.room:
            self.world["start"] = {"room": self.room}
            self.mark_dirty()
            self.draw()

    def edit_zones(self):
        if not self.world:
            return
        name = simpledialog.askstring("Zona nueva", "Id de la zona (a-z, 0-9 y _):", parent=self)
        if not name or not NAME_RE.match(name.strip()):
            return
        title = simpledialog.askstring("Zona nueva", "Nombre para mostrar:", parent=self) or name
        color = COLORS[len(self.world["zones"]) % len(COLORS)]
        self.world["zones"][name.strip()] = {"name": spritelib.set_tr(None, title), "color": color}
        self.mark_dirty()
        self.show_room()

    # --- Panel de la sala -------------------------------------------------

    def show_room(self):
        for w in self.panel.winfo_children():
            w.destroy()
        if not self.world or self.room not in self.world["rooms"]:
            ttk.Label(self.panel, text="Elige una sala en el mapa.").pack(anchor="w")
            return
        r = self.world["rooms"][self.room]
        self.panel.configure(text=f"Sala {self.room}" + ("  (inicio)" if self.world["start"].get("room") == self.room
                                                         else ""))

        def line(label):
            f = ttk.Frame(self.panel)
            f.pack(fill="x", pady=2)
            ttk.Label(f, text=label, width=14).pack(side="left")
            return f

        f = line("Nivel")
        lvl = ttk.Combobox(f, state="readonly", values=self.list_levels(), width=24)
        lvl.set(r["level"])
        lvl.pack(side="left")

        def set_level(_e=None):
            r["level"] = lvl.get()
            self.mark_dirty()
            self.draw()
        lvl.bind("<<ComboboxSelected>>", set_level)

        f = line("Tamaño (mapa)")
        for i, label in ((2, "ancho"), (3, "alto")):
            var = tk.IntVar(value=r["map"][i])

            def set_size(i=i, var=var):
                try:
                    r["map"][i] = max(1, int(var.get()))
                except (tk.TclError, ValueError):
                    return
                self.mark_dirty()
                self.draw()
            ttk.Spinbox(f, from_=1, to=10, width=4, textvariable=var, command=set_size).pack(side="left")
            ttk.Label(f, text=label).pack(side="left", padx=(2, 8))

        f = line("Zona")
        zones = [""] + sorted(self.world["zones"])
        zb = ttk.Combobox(f, state="readonly", values=["(sin zona)"] + zones[1:], width=24)
        zb.set(r.get("zone") or "(sin zona)")
        zb.pack(side="left")

        def set_zone(_e=None):
            z = zb.get()
            if z == "(sin zona)":
                r.pop("zone", None)
            else:
                r["zone"] = z
            self.mark_dirty()
            self.draw()
        zb.bind("<<ComboboxSelected>>", set_zone)

        ttk.Label(self.panel, text="Salidas por los bordes", font=("TkDefaultFont", 9, "bold")).pack(
            anchor="w", pady=(10, 2))
        rooms = ["—"] + sorted(k for k in self.world["rooms"] if k != self.room)
        for edge, label in EDGES.items():
            ex = edge_exit(self.world, self.room, edge) or {}
            f = line(label)
            to_box = ttk.Combobox(f, state="readonly", values=rooms, width=12)
            to_box.set(ex.get("to") or "—")
            to_box.pack(side="left")
            target = self.world["rooms"].get(ex.get("to") or "")
            entries = [""] + [e["id"] for e in (load_level(self.levels_dir(), target["level"]) or {}).get(
                "entries", [])] if target else [""]
            en_box = ttk.Combobox(f, state="readonly", values=entries, width=10)
            en_box.set(ex.get("entry") or "")
            en_box.pack(side="left", padx=4)

            def changed(_e=None, edge=edge, to_box=to_box, en_box=en_box):
                to = to_box.get()
                set_edge_exit(self.world, self.room, edge, "" if to == "—" else to, en_box.get() or None)
                self.mark_dirty()
                self.show_room()
                self.draw()
            to_box.bind("<<ComboboxSelected>>", changed)
            en_box.bind("<<ComboboxSelected>>", changed)
        ttk.Label(self.panel, text="Sin entrada: se llega por el borde contrario, a la misma altura. Las salidas "
                                   "por una zona (puertas, cuevas) y las entradas se ponen en el editor de niveles.",
                  foreground="#777", wraplength=300).pack(anchor="w", pady=(8, 0))

    # --- Rejilla del mapa del mundo ----------------------------------------

    def room_at(self, x, y):
        for rid, r in self.world["rooms"].items():
            mx, my, mw, mh = r["map"]
            if mx * CELL + 20 <= x < (mx + mw) * CELL + 20 and my * CELL + 20 <= y < (my + mh) * CELL + 20:
                return rid
        return None

    def on_down(self, e):
        if not self.world:
            return
        rid = self.room_at(e.x, e.y)
        if rid:
            self.room = rid
            r = self.world["rooms"][rid]
            self.drag = (rid, e.x, e.y, r["map"][0], r["map"][1])
            self.show_room()
            self.draw()

    def on_drag(self, e):
        if not self.drag:
            return
        rid, x0, y0, mx, my = self.drag
        r = self.world["rooms"][rid]
        nx, ny = max(0, mx + round((e.x - x0) / CELL)), max(0, my + round((e.y - y0) / CELL))
        if [nx, ny] != r["map"][:2]:
            r["map"][0], r["map"][1] = nx, ny
            self.mark_dirty()
            self.draw()

    def draw(self):
        c = self.canvas
        c.delete("all")
        if not self.world:
            return
        w, h = c.winfo_width(), c.winfo_height()
        for gx in range(20, w, CELL):
            c.create_line(gx, 20, gx, h, fill="#2a2d38")
        for gy in range(20, h, CELL):
            c.create_line(20, gy, w, gy, fill="#2a2d38")

        def center(rid):
            mx, my, mw, mh = self.world["rooms"][rid]["map"]
            return 20 + (mx + mw / 2) * CELL, 20 + (my + mh / 2) * CELL

        for rid, r in self.world["rooms"].items():
            mx, my, mw, mh = r["map"]
            zone = self.world["zones"].get(r.get("zone") or "", {})
            fill = PICO.get(zone.get("color", ""), "#3a3f52")
            x0, y0 = 20 + mx * CELL, 20 + my * CELL
            c.create_rectangle(x0 + 2, y0 + 2, x0 + mw * CELL - 2, y0 + mh * CELL - 2, fill=fill,
                               outline="#ffcc33" if rid == self.room else "#c2c3c7", width=3 if rid == self.room else 1)
            c.create_text(x0 + 6, y0 + 6, anchor="nw", text=rid, fill="#fff", font=("TkDefaultFont", 9, "bold"))
            c.create_text(x0 + 6, y0 + 22, anchor="nw", text=r["level"], fill="#ccc", font=("TkDefaultFont", 8))
            if self.world["start"].get("room") == rid:
                c.create_text(x0 + mw * CELL - 8, y0 + 6, anchor="ne", text="★", fill="#ffcc33")
        for rid in self.world["rooms"]:
            for e in all_exits(self.world, rid, self.levels_dir()):
                if e.get("to") in self.world["rooms"]:
                    (ax, ay), (bx, by) = center(rid), center(e["to"])
                    # Ida y vuelta: cada flecha un poco a un lado para que no se pisen.
                    dx, dy = bx - ax, by - ay
                    n = max(1.0, (dx * dx + dy * dy) ** 0.5)
                    ox, oy = -dy / n * 6, dx / n * 6
                    c.create_line(ax + ox, ay + oy, bx + ox, by + oy, arrow="last", fill="#ffa300", width=2,
                                  dash=() if e.get("edge") else (4, 3))
        self.warn.delete("1.0", "end")
        issues = problems(self.world, self.levels_dir())
        self.warn.configure(foreground="#a33" if issues else "#286", background="#f6f0f0" if issues else "#eef6f0")
        self.warn.insert("end", "\n".join(issues) if issues else "Sin avisos: todas las salas se alcanzan y "
                                                                 "todas las salidas llevan a algún sitio.")

    # --- Guardar y probar ---------------------------------------------------

    def save(self):
        if not self.world:
            return False
        d = self.worlds_dir()
        d.mkdir(parents=True, exist_ok=True)
        (d / f"{self.world_id}.json").write_text(json.dumps(self.world, indent=1, ensure_ascii=False) + "\n")
        (d / "index.json").write_text(json.dumps({"worlds": self.list_worlds()}, indent=1) + "\n")
        self.dirty = False
        self.title("Editor de mundos")
        self.set_status(f"Guardado data/worlds/{self.world_id}.json")
        return True

    def play(self):
        if self.save():
            subprocess.Popen([str(spritelib.ROOT / "tools/dev.sh"), spritelib.GAME, "--world", self.world_id])

    def on_close(self):
        if self.dirty and messagebox.askyesno("Cambios sin guardar", "¿Guardar el mundo antes de salir?"):
            self.save()
        self.destroy()


def main():
    parser = argparse.ArgumentParser(description="Editor de mundos de salas y de las reglas del juego.")
    parser.add_argument("--game", help="carpeta dentro de games/")
    parser.add_argument("--world", help="mundo a abrir (nombre del archivo, sin .json)")
    args = parser.parse_args()
    if not spritelib.list_games():
        sys.exit("No hay juegos en games/.")
    WorldEditor(args.game, args.world).mainloop()


if __name__ == "__main__":
    main()
