#!/usr/bin/env python3
"""Editor de niveles al estilo Mario Maker.

Se pinta con el ratón sobre el nivel:
  - clic izquierdo: poner el elemento elegido en la paleta (arrastrando se
    pintan varias baldosas); sobre un objeto o decorado ya puesto, moverlo
  - clic derecho: borrar lo que hay debajo (arrastrando, borra varias baldosas)
  - botón central o espacio + arrastrar: desplazar la vista; rueda: vertical,
    Mayús + rueda: horizontal; Ctrl + rueda: zoom

Modos (arriba a la izquierda):
  - Delante: terreno, pendientes, plataformas, bloques, objetos (inicio del
    jugador, meta, enemigos) y decorados (detrás o delante de los personajes)
  - Fondo: capas de parallax. Cada capa tiene un factor (0 = quieta,
    1 = se mueve como el mundo) y una distancia de repetición; sus elementos
    se colocan tal y como se verán con la cámara en la posición actual

Las pendientes no tienen dibujo propio: se calculan deformando la baldosa
del terreno (tools/spritelib.py, make_slope). Las suaves ocupan dos baldosas.

Guarda en games/<juego>/src/data/levels/<nombre>.json (formato en
core/level.lua y docs/tecnica/niveles.md) y mantiene levels/index.json. "Probar"
guarda y abre el juego directamente en el nivel; con el juego abierto, cada
vez que guardas el nivel se recarga en vivo.

Uso:
  tools/level-editor.py [--game game_poc] [--level level1]

Dependencias: scripts/install-deps.sh level-editor
Documentación: docs/tecnica/herramientas.md y docs/tecnica/niveles.md
"""

import argparse
import copy
import json
import math
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import tkinter as tk
    from tkinter import messagebox, simpledialog, ttk
    from PIL import Image, ImageDraw, ImageTk
    import spritelib
    import levelmech as lm
    from tkwidgets import LangPicker, NumberSlider
except ImportError as e:  # pragma: no cover - mensaje para el usuario
    sys.exit(f"Falta una dependencia ({e}). Ejecuta: scripts/install-deps.sh level-editor")


# Paleta de Pico-8 (la de Usagi por defecto): nombre gfx.COLOR_* -> RGB.
PALETTE = {
    "BLACK": (0, 0, 0), "DARK_BLUE": (29, 43, 83), "DARK_PURPLE": (126, 37, 83),
    "DARK_GREEN": (0, 135, 81), "BROWN": (171, 82, 54), "DARK_GRAY": (95, 87, 79),
    "LIGHT_GRAY": (194, 195, 199), "WHITE": (255, 241, 232), "RED": (255, 0, 77),
    "ORANGE": (255, 163, 0), "YELLOW": (255, 236, 39), "GREEN": (0, 228, 54),
    "BLUE": (41, 173, 255), "INDIGO": (131, 118, 156), "PINK": (255, 119, 168),
    "PEACH": (255, 204, 170),
}

# Pendientes que ofrece la paleta: (etiqueta, [(dx, forma), ...]).
SLOPE_BRUSHES = [
    ("Sube 45°", [(0, "slope_r")]),
    ("Baja 45°", [(0, "slope_l")]),
    ("Sube suave", [(0, "slope_r_low"), (1, "slope_r_high")]),
    ("Baja suave", [(0, "slope_l_high"), (1, "slope_l_low")]),
]

NAME_RE = re.compile(r"^[a-z0-9_]+$")
UNDO_LIMIT = 200


def faded(img, alpha):
    """Copia de la imagen con la opacidad multiplicada por `alpha`."""
    out = img.copy()
    out.putalpha(out.getchannel("A").point(lambda v: int(v * alpha)))
    return out


MAP_MODES = {"": "(como el juego: data/game.json)", "always": "Se ve entero", "explore": "Lo que has visto",
             "item": "Con el objeto Mapa", "item+explore": "Mapa + lo que has visto (Hollow Knight)",
             "off": "Sin mapa"}
# Zooms del editor. Los menores de 1 son para los niveles grandes (1080p:
# baldosas de 96 px), para que quepan en la ventana.
ZOOMS = [0.25, 0.33, 0.5, 0.75, 1, 1.5, 2, 3]
CAMERA_LABELS = {"follow": "Sigue al jugador", "screens": "Por pantallas (como Zelda)"}
# "Siguiente nivel" = los créditos del final (data/credits.json).
CREDITS_NEXT = "los créditos (fin del juego)"
VIEW_LABELS = {"side": "Lateral (side): saltos y gravedad", "top": "Desde arriba (top): 8 direcciones",
               "autoscroll": "Autoscroll: matamarcianos (la pantalla avanza sola)"}


def new_level(name, width=None, height=None, ts=32, player=None, view="side", floor=None, wall="grass",
              screen=(640, 360)):
    """Nivel nuevo listo para jugar, con el inicio del jugador (el personaje
    `player`):
      side        suelo de hierba (`wall`) en las dos filas de abajo; 100x12
      top         todo de suelo pisable (`floor`) con un muro alrededor (`wall`); 40x23
      autoscroll  todo de fondo (`floor`), tan ancho (o alto) como la pantalla;
                  avanza hacia arriba si la pantalla es vertical y hacia la
                  derecha si es horizontal; 8 pantallas de largo
    """
    sw, sh = screen
    if view == "autoscroll":
        direction = "up" if sh > sw else "right"
        if direction == "up":
            width, height = width or -(-sw // ts), height or -(-sh // ts) * 8
            start = (width * ts / 2, height * ts - ts * 2)
        else:
            width, height = width or -(-sw // ts) * 8, height or -(-sh // ts)
            start = (ts * 3, height * ts / 2)
        tiles = [{"x": x, "y": y, "t": floor} for y in range(height) for x in range(width)] if floor else []
        objects = [{"type": "player", "character": player, "x": start[0], "y": start[1]}] if player else []
        return {
            "version": 1, "name": name, "view": {"mode": "autoscroll", "direction": direction, "speed": 40},
            "tile_size": ts, "width": width, "height": height, "background": "DARK_BLUE", "map": {"enabled": False},
            "tiles": tiles, "objects": objects, "decor": [], "parallax": [], "waves": [],
        }
    if view == "top":
        width, height = width or 40, height or 23
        tiles = []
        for y in range(height):
            for x in range(width):
                border = x in (0, width - 1) or y in (0, height - 1)
                if border or floor:
                    tiles.append({"x": x, "y": y, "t": wall if border else floor})
        start = (width // 2 * ts + ts / 2, height // 2 * ts + ts)
        background = "DARK_GREEN"
    else:
        width, height = width or 100, height or 12
        tiles = [{"x": x, "y": y, "t": wall} for x in range(width) for y in (height - 2, height - 1)]
        start = (ts * 2, (height - 2) * ts)
        background = "BLUE"
    objects = [{"type": "player", "character": player, "x": start[0], "y": start[1]}] if player else []
    return {
        "version": 1, "name": name, "view": {"mode": view}, "tile_size": ts, "width": width, "height": height,
        "background": background, "tiles": tiles, "objects": objects,
        "decor": [], "parallax": [],
    }


def mech_icon(mtype, ts=32):
    """Icono de la paleta para un mecanismo o la zona de un disparador."""
    img = Image.new("RGBA", (ts, ts), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if mtype == "door":
        d.rectangle([6, 0, ts - 7, ts - 1], fill=(150, 98, 52, 255), outline=(40, 30, 30, 255))
        for x in (11, 16, 21):
            d.line([x, 2, x, ts - 3], fill=(95, 60, 90, 255))
    elif mtype == "spikes":
        d.rectangle([0, ts - 4, ts - 1, ts - 1], fill=(95, 87, 79, 255))
        for k in range(2):
            x = k * ts / 2
            d.polygon([(x + 1, ts - 4), (x + ts / 4, ts * 0.3), (x + ts / 2 - 1, ts - 4)], fill=(194, 195, 199, 255))
    elif mtype == "button":
        d.rectangle([3, ts - 5, ts - 4, ts - 1], fill=(95, 87, 79, 255))
        d.rectangle([8, ts - 12, ts - 9, ts - 6], fill=(255, 0, 77, 255))
    elif mtype == "spawner":
        d.ellipse([4, 4, ts - 5, ts - 5], outline=(255, 119, 168, 255), width=3)
        d.text((ts / 2 - 3, ts / 2 - 6), "S", fill=(255, 119, 168, 255))
    elif mtype == "platform":
        d.rectangle([1, 12, ts - 2, 21], fill=(150, 98, 52, 255), outline=(0, 0, 0, 255))
        d.line([4, 26, ts - 5, 26], fill=(255, 163, 0, 255), width=2)
        d.polygon([(ts - 5, 22), (ts - 1, 26), (ts - 5, 30)], fill=(255, 163, 0, 255))
    elif mtype == "falling":
        d.rectangle([4, 2, ts - 5, ts - 9], fill=(194, 195, 199, 255), outline=(95, 87, 79, 255))
        d.line([ts / 2 - 4, ts - 6, ts / 2 - 4, ts - 1], fill=(255, 255, 255, 255))
        d.line([ts / 2 + 4, ts - 6, ts / 2 + 4, ts - 1], fill=(255, 255, 255, 255))
    elif mtype == "group":
        for x in (2, 17):
            d.rectangle([x, 10, x + 12, 22], fill=(171, 82, 54, 255), outline=(255, 120, 200, 255))
    elif mtype in ("light", "spot"):
        d.ellipse([ts / 2 - 7, ts / 2 - 7, ts / 2 + 7, ts / 2 + 7], fill=(255, 236, 39, 255))
        if mtype == "spot":
            d.polygon([(ts / 2, ts / 2), (4, ts - 2), (ts - 4, ts - 2)], fill=(255, 236, 39, 120))
        else:
            for k in range(8):
                a = k * math.pi / 4
                d.line([ts / 2 + 10 * math.cos(a), ts / 2 + 10 * math.sin(a), ts / 2 + 14 * math.cos(a),
                        ts / 2 + 14 * math.sin(a)], fill=(255, 236, 39, 255), width=2)
    elif mtype == "entry":
        d.polygon([(ts / 2 - 9, 4), (ts / 2 + 9, 4), (ts / 2, ts - 8)], fill=(0, 228, 54, 255))
        d.line([4, ts - 4, ts - 5, ts - 4], fill=(0, 228, 54, 255), width=3)
    elif mtype == "wave":
        # Tres naves en fila y la línea roja de la oleada.
        d.line([0, 4, ts - 1, 4], fill=(255, 0, 77, 255), width=2)
        for k in range(3):
            x, y = 6 + k * 9, 12 + k * 5
            d.polygon([(x, y), (x + 6, y), (x + 3, y + 7)], fill=(255, 236, 39, 255))
    elif mtype == "exit":
        d.rectangle([2, 2, ts - 3, ts - 3], fill=(255, 119, 168, 90), outline=(255, 119, 168, 255), width=2)
        d.line([8, ts / 2, ts - 8, ts / 2], fill=(255, 255, 255, 255), width=2)
        d.polygon([(ts - 12, ts / 2 - 5), (ts - 6, ts / 2), (ts - 12, ts / 2 + 5)], fill=(255, 255, 255, 255))
    else:  # zona de un disparador
        d.rectangle([2, 2, ts - 3, ts - 3], fill=(41, 173, 255, 90), outline=(41, 173, 255, 255), width=2)
        d.text((8, 9), "!?", fill=(255, 255, 255, 255))
    return img


def object_key(o):
    """Clave de un objeto del nivel para la paleta, las imágenes y las cajas:
    "player:<personaje>" para el inicio, el id del personaje para un enemigo
    y el nombre del objeto de elements.json (la meta) para el resto. Con otro
    dibujo ("sprite", core/characters.lua), "<clave>@<dibujo>"."""
    key = f"player:{o.get('character')}" if o["type"] == "player" else o["type"]
    return f"{key}@{o['sprite']}" if o.get("sprite") else key


class Brush:
    """Lo que se va a poner con el clic izquierdo."""

    def __init__(self, kind, key, label, image, **extra):
        self.kind = kind      # "terrain" | "slope" | "tile" | "object" | "decor"
        self.key = key        # id del elemento
        self.label = label
        self.image = image    # PIL, para la paleta y la vista previa
        self.extra = extra    # slope: parts=[(dx, forma)]; object: info


class LevelEditor(tk.Tk):
    def __init__(self, game=None, level=None):
        super().__init__()
        self.title("Editor de niveles")
        self.geometry("1500x900")
        self.minsize(1100, 650)

        self.game = None
        self.level = None
        self.level_name = None
        self.tiles = {}          # (x, y) -> {"x","y","t","s"?}
        self.dirty = False
        self.undo_stack, self.redo_stack = [], []

        self.elements = None
        self.characters = {}     # id -> personaje (src/data/characters/)
        self.tile_imgs, self.decor_imgs = {}, {}
        self.object_imgs = {}
        self.fade_cache = {}
        self.brushes = []
        self.brush = None

        self.view_x = self.view_y = 0.0   # esquina superior izquierda de la vista (mundo)
        self.zoom = 1.0
        self.mode = tk.StringVar(value="front")
        self.layer_index = 0
        self.hover = None        # (wx, wy) del ratón en el mundo
        self.drag = None         # arrastre en curso
        self.selected = None     # ("object"|"decor"|"layer"|"mech"|"trigger", índice[, índice item])
        self.preview = None      # id del disparador cuyo resultado se enseña (Probar este disparador)
        self._render_job = None

        self._build_ui()
        self._bind_keys()
        games = spritelib.list_games()
        self.game_box["values"] = games
        if games:
            self.select_game(game if game in games else games[0], level)

    # --- Interfaz ----------------------------------------------------------------

    def _build_ui(self):
        style = ttk.Style(self)
        if "clam" in style.theme_names():
            style.theme_use("clam")

        bar = ttk.Frame(self, padding=4)
        bar.pack(fill="x")
        ttk.Label(bar, text="Juego:").pack(side="left")
        self.game_box = ttk.Combobox(bar, state="readonly", width=12)
        self.game_box.pack(side="left", padx=(2, 10))
        self.game_box.bind("<<ComboboxSelected>>", lambda e: self.select_game(self.game_box.get()))
        ttk.Label(bar, text="Nivel:").pack(side="left")
        self.level_box = ttk.Combobox(bar, state="readonly", width=16)
        self.level_box.pack(side="left", padx=(2, 4))
        self.level_box.bind("<<ComboboxSelected>>", lambda e: self.open_level(self.level_box.get()))
        for text, cmd in (("Nuevo nivel…", self.new_level), ("Propiedades…", self.edit_properties),
                          ("Guardar (Ctrl+S)", self.save), ("Probar", self.play)):
            ttk.Button(bar, text=text, command=cmd).pack(side="left", padx=3)
        self.debug_var = tk.BooleanVar(value=False)
        ttk.Checkbutton(bar, text="con debug", variable=self.debug_var).pack(side="left", padx=4)
        # El idioma de los textos (el título del nivel, en Propiedades…).
        self.lang_bar = bar
        self.lang_picker = LangPicker(bar, lambda: None)
        ttk.Button(bar, text="Deshacer", command=self.undo).pack(side="left", padx=(12, 2))
        ttk.Button(bar, text="Rehacer", command=self.redo).pack(side="left", padx=2)
        ttk.Label(bar, text="  Zoom").pack(side="left")
        self.zoom_box = ttk.Combobox(bar, state="readonly", width=5, values=[f"{z:g}" for z in ZOOMS])
        self.zoom_box.set("1")
        self.zoom_box.pack(side="left")
        self.zoom_box.bind("<<ComboboxSelected>>", lambda e: self.set_zoom(float(self.zoom_box.get())))
        self.grid_var = tk.BooleanVar(value=True)
        ttk.Checkbutton(bar, text="Rejilla", variable=self.grid_var,
                        command=self.request_render).pack(side="left", padx=6)

        body = ttk.Frame(self)
        body.pack(fill="both", expand=True)
        body.columnconfigure(1, weight=1)
        body.rowconfigure(0, weight=1)

        # Izquierda: modo, capas (en Fondo) y paleta.
        left = ttk.Frame(body, padding=6, width=300)
        left.grid(row=0, column=0, sticky="ns")
        left.grid_propagate(False)
        modes = ttk.LabelFrame(left, text="Editar", padding=4)
        modes.pack(fill="x")
        ttk.Radiobutton(modes, text="Delante (juego)", value="front", variable=self.mode,
                        command=self.on_mode).pack(side="left")
        ttk.Radiobutton(modes, text="Fondo (parallax)", value="back", variable=self.mode,
                        command=self.on_mode).pack(side="left", padx=8)

        self.layers_frame = ttk.LabelFrame(left, text="Capas del fondo (de lejos a cerca)", padding=4)
        self.layer_list = tk.Listbox(self.layers_frame, height=5, exportselection=False)
        self.layer_list.pack(fill="x")
        self.layer_list.bind("<<ListboxSelect>>", self.on_layer_select)
        lrow = ttk.Frame(self.layers_frame)
        lrow.pack(fill="x", pady=2)
        for text, cmd in (("+", self.add_layer), ("−", self.delete_layer),
                          ("▲", lambda: self.move_layer(-1)), ("▼", lambda: self.move_layer(1))):
            ttk.Button(lrow, text=text, width=3, command=cmd).pack(side="left", padx=1)
        ttk.Button(lrow, text="Renombrar", command=self.rename_layer).pack(side="left", padx=4)
        ttk.Label(self.layers_frame, text="Factor (0 quieta · 1 como el mundo)").pack(anchor="w")
        self.factor_var = tk.DoubleVar(value=0.5)
        NumberSlider(self.layers_frame, self.factor_var, 0, 1, 0.05, length=150,
                     command=self.on_layer_props).pack(fill="x")
        ttk.Label(self.layers_frame, text="Repetir cada (px, 0 = no repetir)").pack(anchor="w")
        self.repeat_var = tk.DoubleVar(value=0)
        NumberSlider(self.layers_frame, self.repeat_var, 0, 4000, 10, length=150,
                     command=self.on_layer_props).pack(fill="x")

        self.front_frame = ttk.Frame(left)
        self.decor_front_var = tk.BooleanVar(value=False)
        ttk.Checkbutton(self.front_frame, text="Decorados delante de los personajes",
                        variable=self.decor_front_var).pack(anchor="w", pady=2)
        # Iluminación del nivel: el ambiente (diálogo) y ver o no la vista previa.
        lrow = ttk.Frame(self.front_frame)
        lrow.pack(anchor="w", pady=2)
        self.light_button = ttk.Button(lrow, text="Iluminación…", command=self.edit_lighting)
        self.light_button.pack(side="left")
        self.light_var = tk.BooleanVar(value=True)
        self.light_check = ttk.Checkbutton(lrow, text="Ver iluminación", variable=self.light_var,
                                           command=self.request_render)
        self.light_check.pack(side="left", padx=6)
        # Varios jugadores: cada inicio es de un jugador (slot).
        srow = ttk.Frame(self.front_frame)
        srow.pack(anchor="w", pady=2)
        ttk.Label(srow, text="Inicio del jugador nº").pack(side="left")
        self.slot_var = tk.IntVar(value=1)
        ttk.Spinbox(srow, from_=1, to=8, width=3, textvariable=self.slot_var).pack(side="left", padx=4)

        ttk.Label(left, text="Paleta", font=("TkDefaultFont", 10, "bold")).pack(anchor="w", pady=(6, 0))
        pal = ttk.Frame(left)
        pal.pack(fill="both", expand=True)
        self.palette = tk.Canvas(pal, background="#2b2b33", highlightthickness=0, width=270)
        self.palette.pack(side="left", fill="both", expand=True)
        psb = ttk.Scrollbar(pal, orient="vertical", command=self.palette.yview)
        psb.pack(side="left", fill="y")
        self.palette.configure(yscrollcommand=psb.set)
        self.palette.bind("<Button-1>", self.on_palette_click)
        self.palette.bind("<Button-4>", lambda e: self.palette.yview_scroll(-2, "units"))
        self.palette.bind("<Button-5>", lambda e: self.palette.yview_scroll(2, "units"))
        self.palette.bind("<MouseWheel>", lambda e: self.palette.yview_scroll(-2 if e.delta > 0 else 2, "units"))
        self.brush_label = ttk.Label(left, text="", wraplength=280)
        self.brush_label.pack(anchor="w", pady=4)

        # Centro: el nivel.
        center = ttk.Frame(body)
        center.grid(row=0, column=1, sticky="nsew")
        # Derecha: propiedades del mecanismo o disparador seleccionado.
        right = ttk.Frame(body, padding=6, width=300)
        right.grid(row=0, column=2, sticky="ns")
        right.grid_propagate(False)
        self.mech_panel = lm.MechPanel(right, self)
        self.mech_panel.pack(fill="both", expand=True)
        center.rowconfigure(0, weight=1)
        center.columnconfigure(0, weight=1)
        self.canvas = tk.Canvas(center, background="#101014", highlightthickness=0, cursor="crosshair")
        self.canvas.grid(row=0, column=0, sticky="nsew")
        self.hbar = ttk.Scrollbar(center, orient="horizontal", command=self.on_hscroll)
        self.hbar.grid(row=1, column=0, sticky="ew")
        self.vbar = ttk.Scrollbar(center, orient="vertical", command=self.on_vscroll)
        self.vbar.grid(row=0, column=1, sticky="ns")
        self.status = ttk.Label(center, text="", anchor="w")
        self.status.grid(row=2, column=0, columnspan=2, sticky="ew")

        c = self.canvas
        c.bind("<Configure>", lambda e: self.request_render())
        c.bind("<Motion>", self.on_motion)
        c.bind("<Leave>", lambda e: (setattr(self, "hover", None), self.request_render()))
        c.bind("<ButtonPress-1>", self.on_left_down)
        c.bind("<B1-Motion>", self.on_left_drag)
        c.bind("<ButtonRelease-1>", self.on_left_up)
        c.bind("<ButtonPress-3>", self.on_right_down)
        c.bind("<B3-Motion>", self.on_right_drag)
        c.bind("<ButtonRelease-3>", lambda e: self.end_action())
        c.bind("<ButtonPress-2>", self.on_pan_start)
        c.bind("<B2-Motion>", self.on_pan_drag)
        c.bind("<Button-4>", lambda e: self.on_wheel(e, -1))
        c.bind("<Button-5>", lambda e: self.on_wheel(e, 1))
        c.bind("<MouseWheel>", lambda e: self.on_wheel(e, -1 if e.delta > 0 else 1))

    def _bind_keys(self):
        self.bind("<Control-s>", lambda e: self.save())
        self.bind("<Control-z>", lambda e: self.undo())
        self.bind("<Control-y>", lambda e: self.redo())
        self.bind("<Control-Z>", lambda e: self.redo())
        self.bind("<Delete>", lambda e: self.delete_selected())
        self.bind("<KeyPress-space>", lambda e: setattr(self, "space_down", True))
        self.bind("<KeyRelease-space>", lambda e: setattr(self, "space_down", False))
        for key, dx, dy in (("<Left>", -1, 0), ("<Right>", 1, 0), ("<Up>", 0, -1), ("<Down>", 0, 1)):
            self.bind(key, lambda e, dx=dx, dy=dy: self._key_scroll(dx, dy))
        self.protocol("WM_DELETE_WINDOW", self.on_close)
        self.space_down = False

    def _key_scroll(self, dx, dy):
        if isinstance(self.focus_get(), (tk.Entry, ttk.Entry, ttk.Spinbox, ttk.Combobox, tk.Listbox)):
            return
        self.scroll_by(dx * 96, dy * 96)

    # --- Carga --------------------------------------------------------------------

    def set_status(self, text, error=False):
        self.status.configure(text=text, foreground="#b00" if error else "#333")

    def update_title(self):
        self.title(f"{'*' if self.dirty else ''}Editor de niveles — {self.game or ''} / {self.level_name or ''}")

    def screen_size(self):
        """Tamaño de la pantalla del juego (game_width/game_height de src/usagi.conf)."""
        return spritelib.screen_size()

    def levels_dir(self):
        return spritelib.GAME_DIR / "src/data/levels"

    def write_index(self, d):
        """levels/index.json: los niveles en el MISMO orden que ya tenía (es el
        del menú del título); los nuevos, al final; los borrados, fuera."""
        existing = self.list_levels()
        try:
            old = json.loads((d / "index.json").read_text()).get("levels", [])
        except (OSError, ValueError):
            old = []
        levels = [n for n in old if n in existing] + [n for n in existing if n not in old]
        if levels != old:
            (d / "index.json").write_text(json.dumps({"levels": levels}, indent=2) + "\n")

    def list_levels(self):
        d = self.levels_dir()
        return sorted(p.stem for p in d.glob("*.json") if p.stem != "index") if d.is_dir() else []

    def select_game(self, game, level=None):
        if not self.confirm_discard():
            self.game_box.set(self.game or "")
            return
        spritelib.use_game(game)
        self.game = game
        self.game_box.set(game)
        self.elements = spritelib.load_elements()
        self.lang_picker.refresh()
        if self.lang_picker.visible:
            self.lang_picker.pack(side="left", padx=(10, 2))
        else:
            self.lang_picker.pack_forget()
        if not self.elements:
            messagebox.showerror("Sin elementos", f"Falta games/{game}/assets/elements.json")
            return
        log = []
        self.tile_imgs, self.decor_imgs = spritelib.element_images(self.elements, log=log.append)
        self.characters = {cid: spritelib.load_character(cid) for cid in spritelib.list_characters()}
        self.object_imgs = {}
        self.fade_cache = {}
        levels = self.list_levels()
        self.level_box["values"] = levels
        if levels:
            self.open_level(level if level in levels else levels[0], force=True)
        else:
            self.level_name = None
            self.load_level_data(new_level("nivel", player=self.first_player()), None)
        if log:
            self.set_status(" · ".join(log), error=True)

    def open_level(self, name, force=False):
        if not force and not self.confirm_discard():
            self.level_box.set(self.level_name or "")
            return
        data = json.loads((self.levels_dir() / f"{name}.json").read_text())
        self.load_level_data(data, name)

    def load_level_data(self, data, name):
        self.level = data
        self.level.setdefault("objects", [])
        self.level.setdefault("decor", [])
        self.level.setdefault("parallax", [])
        self.level.setdefault("mechanisms", [])
        self.level.setdefault("triggers", [])
        self.level.setdefault("entries", [])
        self.level.setdefault("exits", [])
        self.level.setdefault("waves", [])
        self.level.setdefault("tile_size", self.elements.get("tile_size", 32))
        self.preview = None
        self.tiles = {(t["x"], t["y"]): t for t in data.get("tiles", [])}
        self.level_name = name
        self.level_box.set(name or "")
        self.undo_stack, self.redo_stack = [], []
        self.dirty = False
        self.selected = None
        self.mech_panel.show(None, None)
        self.layer_index = 0
        # La paleta depende de la vista del nivel (qué personajes pueden salir).
        self.build_brushes()
        self._view_pending = True   # se coloca la vista cuando la ventana ya tiene tamaño
        self.refresh_layers()
        self.on_mode()
        self.update_title()

    # --- Geometría ----------------------------------------------------------------

    def ts(self):
        return self.level.get("tile_size", 32)

    def world_w(self):
        return self.level["width"] * self.ts()

    def world_h(self):
        return self.level["height"] * self.ts()

    def view_w_world(self):
        return max(1, self.canvas.winfo_width()) / self.zoom

    def view_h_world(self):
        return max(1, self.canvas.winfo_height()) / self.zoom

    def to_world(self, ex, ey):
        return self.view_x + ex / self.zoom, self.view_y + ey / self.zoom

    def clamp_view(self):
        # Se puede pasar 64 px de cada borde. Si el nivel es más pequeño que
        # la vista, se puede mover libremente dentro de ese margen.
        for attr, world, view in (("view_x", self.world_w(), self.view_w_world()),
                                  ("view_y", self.world_h(), self.view_h_world())):
            lo = min(-64, world + 64 - view)
            hi = max(-64, world + 64 - view)
            setattr(self, attr, max(lo, min(getattr(self, attr), hi)))

    def update_scrollbars(self):
        ww, wh = self.world_w() + 128, self.world_h() + 128
        x0 = (self.view_x + 64) / ww
        y0 = (self.view_y + 64) / wh
        self.hbar.set(x0, x0 + self.view_w_world() / ww)
        self.vbar.set(y0, y0 + self.view_h_world() / wh)

    def on_hscroll(self, *args):
        self._scroll_cmd(args, horizontal=True)

    def on_vscroll(self, *args):
        self._scroll_cmd(args, horizontal=False)

    def _scroll_cmd(self, args, horizontal):
        if not self.level:
            return
        if args[0] == "moveto":
            total = (self.world_w() if horizontal else self.world_h()) + 128
            value = float(args[1]) * total - 64
            if horizontal:
                self.view_x = value
            else:
                self.view_y = value
        elif args[0] == "scroll":
            step = 96 if args[2] == "units" else (self.view_w_world() if horizontal else self.view_h_world())
            if horizontal:
                self.view_x += int(args[1]) * step
            else:
                self.view_y += int(args[1]) * step
        self.clamp_view()
        self.request_render()

    def scroll_by(self, dx, dy):
        self.view_x += dx
        self.view_y += dy
        self.clamp_view()
        self.request_render()

    def set_zoom(self, z, anchor=None):
        if anchor is None:
            anchor = (self.canvas.winfo_width() / 2, self.canvas.winfo_height() / 2)
        wx, wy = self.to_world(*anchor)
        self.zoom = z
        self.zoom_box.set(str(z).rstrip("0").rstrip(".") if "." in str(z) else str(z))
        self.view_x = wx - anchor[0] / z
        self.view_y = wy - anchor[1] / z
        self.clamp_view()
        self.request_render()

    # --- Paleta -------------------------------------------------------------------

    def view(self):
        return (self.level or {}).get("view", {}).get("mode", "side")

    def build_brushes(self):
        """Paleta según la vista del nivel:
          side  terreno, pendientes, plataformas, bloques
          top   suelos pisables, paredes (terrenos y bloques)
        y, en las dos, objetos, los personajes de esa vista y decorados."""
        el = self.elements
        b = []
        view = self.view()
        if view in ("top", "autoscroll"):
            for name, f in el.get("floors", {}).items():
                if name in self.tile_imgs:
                    b.append(("Suelos (se pisan)" if view == "top" else "Fondo (no choca)",
                              Brush("tile", name, f.get("label", name), self.tile_imgs[name])))
        for name, t in el.get("terrains", {}).items():
            img = self.tile_imgs.get(f"{name}:top")
            if img:
                b.append(("Terreno" if view == "side" else "Paredes",
                          Brush("terrain", name, t.get("label", name), img)))
        for name, t in (el.get("terrains", {}).items() if view == "side" else ()):
            for label, parts in SLOPE_BRUSHES:
                imgs = [self.tile_imgs.get(f"{name}:{shape}") for _, shape in parts]
                if not all(imgs):
                    continue
                ts = imgs[0].width
                preview = Image.new("RGBA", (ts * len(imgs), ts), (0, 0, 0, 0))
                for i, im in enumerate(imgs):
                    preview.alpha_composite(im, (i * ts, 0))
                b.append(("Pendientes", Brush("slope", name, f"{t.get('label', name)}: {label}",
                                              preview, parts=parts)))
        groups = (("platforms", "Plataformas"), ("blocks", "Bloques")) if view == "side" else (("blocks", "Paredes"),)
        for group, cat in groups:
            for name, e in el.get(group, {}).items():
                if name in self.tile_imgs:
                    b.append((cat, Brush("tile", name, e.get("label", name), self.tile_imgs[name])))
        for name, o in el.get("objects", {}).items():
            b.append(("Objetos", Brush("object", name, spritelib.tr(o.get("label")) or name, self.object_image(name), info=o)))
        # Personajes (src/data/characters/, tools/character-editor.py) que
        # pueden aparecer en la vista del nivel.
        for cid, c in self.characters.items():
            if view not in c.get("views", ["side"]):
                continue
            key = f"player:{cid}" if c.get("type") == "player" else cid
            cat = "Inicio del jugador" if c.get("type") == "player" else "Enemigos"
            label = f"Inicio: {spritelib.tr(c.get('name')) or cid}" if c.get("type") == "player" else (spritelib.tr(c.get("name")) or cid)
            b.append((cat, Brush("object", key, label, self.object_image(key), info=self.object_info(key))))
        # Oleadas del autoscroll (core/waves.lua, docs/tecnica/autoscroll.md).
        if view == "autoscroll":
            b.append(("Oleadas", Brush("zone", "wave", "Oleada", mech_icon("wave", self.ts()))))
        # Mecanismos y disparadores (tools/levelmech.py, docs/tecnica/disparadores.md).
        for mtype, label in lm.MECH_TYPES.items():
            b.append(("Mecanismos", Brush("mech", mtype, label, mech_icon(mtype, self.ts()))))
        b.append(("Disparadores", Brush("zone", "zone", "Zona (disparador)", mech_icon("zone", self.ts()))))
        # Mundos de salas (core/world.lua): entradas y salidas por zona.
        b.append(("Luces", Brush("zone", "light_point", "Luz", mech_icon("light", self.ts()))))
        b.append(("Luces", Brush("zone", "light_spot", "Foco", mech_icon("spot", self.ts()))))
        b.append(("Mundo de salas", Brush("zone", "entry", "Entrada", mech_icon("entry", self.ts()))))
        b.append(("Mundo de salas", Brush("zone", "exit", "Salida (zona)", mech_icon("exit", self.ts()))))
        for name, d in el.get("decor", {}).items():
            if name in self.decor_imgs:
                b.append(("Decorados", Brush("decor", name, d.get("label", name), self.decor_imgs[name])))
        self.brushes = b
        self.brush = next((br for _, br in b if br.kind in ("terrain", "tile")), None)

    def visible_brushes(self):
        if self.mode.get() == "back":
            return [("Decorados del fondo", br) for _, br in self.brushes if br.kind == "decor"]
        return self.brushes

    def draw_palette(self):
        c = self.palette
        c.delete("all")
        self.palette_hits = []
        self.palette_imgs = []
        x, y = 8, 6
        cell = 80
        last_cat = None
        for cat, br in self.visible_brushes():
            if cat != last_cat:
                if x > 8:
                    x, y = 8, y + cell + 20
                c.create_text(8, y, text=cat, anchor="nw", fill="#ddd", font=("TkDefaultFont", 9, "bold"))
                y += 18
                last_cat = cat
            if x + cell > 270:
                x, y = 8, y + cell + 20
            thumb = self.thumbnail(br.image, cell - 8)
            photo = ImageTk.PhotoImage(thumb)
            self.palette_imgs.append(photo)
            sel = br is self.brush
            c.create_rectangle(x, y, x + cell - 4, y + cell - 4, outline="#ffcc33" if sel else "#555",
                               width=3 if sel else 1, fill="#3a3a44")
            c.create_image(x + (cell - 4) / 2, y + (cell - 4) / 2, image=photo)
            c.create_text(x + (cell - 4) / 2, y + cell - 2, text=br.label[:16], anchor="n",
                          fill="#bbb", font=("TkDefaultFont", 7))
            self.palette_hits.append((x, y, x + cell, y + cell, br))
            x += cell
        c.configure(scrollregion=(0, 0, 270, y + cell + 24))
        self.brush_label.configure(text=self.brush_help())

    def thumbnail(self, img, size):
        box = img.getchannel("A").getbbox()
        if box:
            img = img.crop(box)
        scale = min(size / img.width, size / img.height, 3)
        img = img.resize((max(1, int(img.width * scale)), max(1, int(img.height * scale))), Image.NEAREST)
        return img

    def brush_help(self):
        br = self.brush
        if not br:
            return ""
        tips = {
            "terrain": ("Arrastra para pintar paredes." if self.view() == "top"
                        else "Arrastra para pintar. La hierba de arriba sale sola."),
            "slope": "Ponla en la fila de encima del suelo más bajo. Las suaves ocupan 2 baldosas.",
            "tile": ("Fondo: no choca (se ve pasar). Bloques: paredes." if self.view() == "autoscroll" else
                     "Suelos: se pisan, no chocan. Bloques: paredes." if self.view() == "top"
                     else "Plataformas: se atraviesan desde abajo. Bloques: sólidos."),
            "object": ("Inicio del jugador nº elegido arriba (uno por jugador). Se apoya por los pies."
                       if br.key.startswith("player:") else
                       "Se apoya en la rejilla por los pies. Clic sobre uno para moverlo."),
            "decor": "Clic para poner; clic sobre uno para moverlo. Mayús: sin ajustar a la rejilla.",
            "mech": {"door": "Arrastra para dibujar la puerta (las celdas que tapa).",
                     "spikes": "Arrastra en horizontal: lo largos que son.",
                     "button": "Clic en la baldosa donde va (se apoya abajo).",
                     "spawner": "Clic donde aparecerá el personaje (lo eliges a la derecha).",
                     "group": "Arrastra sobre baldosas ya pintadas: se convierten en un grupo.",
                     "platform": "Arrastra en horizontal: su ancho. Mayús + clic: puntos de su camino.",
                     "falling": "Arrastra en horizontal: su ancho. Tiembla al pisarlo y cae."}.get(br.key, ""),
            "zone": {"zone": "Arrastra para dibujar la zona. A la derecha: cuándo salta y qué hace.",
                     "entry": "Clic: un sitio por el que se llega a esta sala desde otra (con nombre).",
                     "exit": "Arrastra: una zona (puerta, cueva) que lleva a otra sala. Elígela a la derecha.",
                     "light_point": "Clic: una luz (antorcha, lámpara). Iluminación… elige el ambiente.",
                     "light_spot": "Clic: un foco (un cono de luz). Su dirección y apertura, a la derecha.",
                     "wave": "Clic: una oleada entra cuando el borde de la pantalla llega ahí (línea roja). "
                             "Arrástrala para moverla; elegida, Mayús + clic añade puntos a su trayectoria."
                     }.get(br.key, ""),
        }
        return f"Pincel: {br.label}\n{tips.get(br.kind, '')}\nClic derecho: borrar."

    def on_palette_click(self, event):
        y = self.palette.canvasy(event.y)
        for x0, y0, x1, y1, br in getattr(self, "palette_hits", []):
            if x0 <= event.x <= x1 and y0 <= y <= y1:
                self.brush = br
                self.selected = None
                self.mech_panel.show(None, None)
                self.draw_palette()
                self.request_render()
                return

    def object_info(self, key):
        """Datos de un objeto por su clave (object_key): w, h, label, unique...
        Los personajes salen de su JSON (con la caja de su dibujo, si la
        tiene: Characters.size); el resto, de elements.json."""
        key, _, sprite = key.partition("@")
        cid = key.split(":", 1)[1] if key.startswith("player:") else key
        c = self.characters.get(cid)
        if c:
            size = spritelib.sprite_box(sprite or c.get("sprite")) or c.get("size", {})
            return {"label": spritelib.tr(c.get("name")) or cid, "w": size.get("w", 32), "h": size.get("h", 32),
                    "unique": c.get("type") == "player", "character": cid}
        return self.elements.get("objects", {}).get(key, {})

    def object_image(self, name):
        """Dibujo de un objeto: personaje (sprite o caja), decorado o rectángulo de color."""
        if name in self.object_imgs:
            return self.object_imgs[name]
        o = self.object_info(name)
        img = None
        if o.get("character"):
            img = spritelib.character_preview(self.characters[o["character"]], sprite=name.partition("@")[2] or None)
        elif o.get("decor") and o["decor"] in self.decor_imgs:
            img = self.decor_imgs[o["decor"]]
        if img is None:
            w, h = o.get("w", 32), o.get("h", 32)
            img = Image.new("RGBA", (w, h), tuple(o.get("color", (255, 0, 255))) + (255,))
            d = ImageDraw.Draw(img)
            d.rectangle([0, 0, w - 1, h - 1], outline=(0, 0, 0, 255))
            d.text((3, 3), name[:6], fill=(0, 0, 0, 255))
        self.object_imgs[name] = img
        return img

    # --- Capas de fondo -------------------------------------------------------

    def refresh_layers(self):
        self.layer_list.delete(0, "end")
        for layer in self.level.get("parallax", []):
            self.layer_list.insert("end", f"{layer.get('name', 'capa')}  (×{layer.get('factor', 0.5):g})")
        layers = self.level.get("parallax", [])
        if layers:
            self.layer_index = max(0, min(self.layer_index, len(layers) - 1))
            self.layer_list.selection_set(self.layer_index)
            self.factor_var.set(layers[self.layer_index].get("factor", 0.5))
            self.repeat_var.set(layers[self.layer_index].get("repeat", 0))

    def current_layer(self):
        layers = self.level.get("parallax", [])
        return layers[self.layer_index] if 0 <= self.layer_index < len(layers) else None

    def on_layer_select(self, _e=None):
        sel = self.layer_list.curselection()
        if sel:
            self.layer_index = sel[0]
            self.selected = None
            self.refresh_layers()
            self.request_render()

    def on_layer_props(self):
        layer = self.current_layer()
        if not layer:
            return
        f, r = round(float(self.factor_var.get()), 2), int(self.repeat_var.get())
        if layer.get("factor") != f or layer.get("repeat", 0) != r:
            self.push_undo()
            layer["factor"], layer["repeat"] = f, r
            self.mark_dirty()
            self.layer_list.delete(self.layer_index)
            self.layer_list.insert(self.layer_index, f"{layer.get('name', 'capa')}  (×{f:g})")
            self.layer_list.selection_set(self.layer_index)
            self.request_render()

    def add_layer(self):
        name = simpledialog.askstring("Nueva capa", "Nombre de la capa:", initialvalue="Capa", parent=self)
        if not name:
            return
        self.push_undo()
        layers = self.level["parallax"]
        layers.append({"name": name, "factor": 0.5, "repeat": 0, "items": []})
        self.layer_index = len(layers) - 1
        self.mark_dirty()
        self.refresh_layers()
        self.request_render()

    def delete_layer(self):
        layer = self.current_layer()
        if not layer or not messagebox.askyesno("Borrar capa", f"¿Borrar la capa '{layer.get('name')}'?"):
            return
        self.push_undo()
        del self.level["parallax"][self.layer_index]
        self.layer_index = max(0, self.layer_index - 1)
        self.mark_dirty()
        self.refresh_layers()
        self.request_render()

    def move_layer(self, d):
        layers = self.level["parallax"]
        i, j = self.layer_index, self.layer_index + d
        if 0 <= i < len(layers) and 0 <= j < len(layers):
            self.push_undo()
            layers[i], layers[j] = layers[j], layers[i]
            self.layer_index = j
            self.mark_dirty()
            self.refresh_layers()
            self.request_render()

    def rename_layer(self):
        layer = self.current_layer()
        if not layer:
            return
        name = simpledialog.askstring("Renombrar capa", "Nombre:", initialvalue=layer.get("name", ""), parent=self)
        if name:
            self.push_undo()
            layer["name"] = name
            self.mark_dirty()
            self.refresh_layers()

    def on_mode(self):
        if self.mode.get() == "back":
            self.front_frame.pack_forget()
            self.layers_frame.pack(fill="x", pady=6, after=self.layers_frame.master.winfo_children()[0])
            if self.brush and self.brush.kind != "decor":
                self.brush = next((br for _, br in self.brushes if br.kind == "decor"), None)
        else:
            self.layers_frame.pack_forget()
            self.front_frame.pack(fill="x", pady=4, after=self.front_frame.master.winfo_children()[0])
        self.selected = None
        self.mech_panel.show(None, None)
        self.draw_palette()
        self.request_render()

    # --- Deshacer -----------------------------------------------------------------

    def snapshot(self):
        level = copy.deepcopy(self.level)
        level["tiles"] = [dict(t) for t in self.tiles.values()]
        return level

    def push_undo(self):
        self.undo_stack.append(self.snapshot())
        if len(self.undo_stack) > UNDO_LIMIT:
            self.undo_stack.pop(0)
        self.redo_stack.clear()

    def restore(self, level):
        self.level = level
        self.tiles = {(t["x"], t["y"]): t for t in level.get("tiles", [])}
        self.selected = None
        self.mech_panel.show(None, None)
        self.refresh_layers()
        self.mark_dirty()
        self.request_render()

    def undo(self):
        if self.undo_stack:
            self.redo_stack.append(self.snapshot())
            self.restore(self.undo_stack.pop())

    def redo(self):
        if self.redo_stack:
            self.undo_stack.append(self.snapshot())
            self.restore(self.redo_stack.pop())

    def mark_dirty(self):
        self.dirty = True
        self.update_title()

    # --- Búsqueda de cosas bajo el ratón ---------------------------------------

    def object_box(self, o):
        info = self.object_info(object_key(o))
        img = self.object_image(object_key(o))
        w, h = img.size
        w, h = max(w, info.get("w", 32)), max(h, info.get("h", 32))
        return o["x"] - w / 2, o["y"] - h, w, h

    def decor_box(self, d):
        img = self.decor_imgs.get(d["id"])
        w, h = img.size if img else (32, 32)
        return d["x"], d["y"], w, h

    def layer_offset(self, layer):
        f = layer.get("factor", 0.5)
        return -self.view_x * f, -self.view_y * f

    def item_screen_positions(self, layer, item):
        """Posiciones (en coordenadas del mundo visibles) de un elemento de capa,
        con sus repeticiones."""
        ox, oy = self.layer_offset(layer)
        img = self.decor_imgs.get(item["id"])
        w = img.width if img else 32
        rep = layer.get("repeat", 0)
        x = item["x"] + ox
        y = item["y"] + oy
        if rep > 0:
            x = x - math.floor((x + w) / rep) * rep
            out = []
            while x < self.view_w_world():
                out.append((x, y))
                x += rep
            return out
        return [(x, y)]

    def hit(self, wx, wy):
        if self.mode.get() == "back":
            layer = self.current_layer()
            if not layer:
                return None
            sx, sy = wx - self.view_x, wy - self.view_y
            for i in range(len(layer.get("items", [])) - 1, -1, -1):
                it = layer["items"][i]
                img = self.decor_imgs.get(it["id"])
                w, h = img.size if img else (32, 32)
                for x, y in self.item_screen_positions(layer, it):
                    if x <= sx <= x + w and y <= sy <= y + h:
                        return ("layer", self.layer_index, i)
            return None
        for i in range(len(self.level["objects"]) - 1, -1, -1):
            x, y, w, h = self.object_box(self.level["objects"][i])
            if x <= wx <= x + w and y <= wy <= y + h:
                return ("object", i)
        for i in range(len(self.level["decor"]) - 1, -1, -1):
            x, y, w, h = self.decor_box(self.level["decor"][i])
            if x <= wx <= x + w and y <= wy <= y + h:
                return ("decor", i)
        return None

    def is_shop(self, o):
        """¿Es un vendedor (un objeto con "shop" en elements.json)?"""
        return bool((self.elements.get("objects", {}).get(o.get("type")) or {}).get("shop"))

    def is_sentinel(self, o):
        """¿Es un centinela (comportamiento sentinel, con ruta de patrulla)?"""
        c = self.characters.get(o.get("type"))
        return bool(c and c.get("behavior") == "sentinel")

    def hit_mech(self, wx, wy):
        """Mecanismo o zona de disparador bajo el ratón: ("mech", i) o
        ("trigger", i). Los mecanismos ganan; entre zonas, la más pequeña."""
        ts = self.ts()
        for i in range(len(self.level["mechanisms"]) - 1, -1, -1):
            x, y, w, h = lm.bounds(self.level["mechanisms"][i], ts)
            if self.level["mechanisms"][i]["type"] == "spawner":
                y, h = y - 12, h + 12
            if x <= wx < x + w and y - 12 <= wy < y + h:
                return ("mech", i)
        light = self.hit_light(wx, wy)
        if light:
            return light
        if self.view() == "autoscroll":
            sw, sh = self.screen_size()
            for i in range(len(self.level["waves"]) - 1, -1, -1):
                axis, pos = lm.wave_edge(self.level, self.level["waves"][i].get("at", 0), sw, sh)
                if abs((wy if axis == "h" else wx) - pos) <= 6:
                    return ("wave", i)
        for i, en in enumerate(self.level["entries"]):
            if abs(wx - en["x"]) <= 12 and en["y"] - 34 <= wy <= en["y"] + 2:
                return ("entry", i)
        best = None
        for i, ex in enumerate(self.level["exits"]):
            z = ex.get("zone")
            if z and z[0] * ts <= wx < (z[0] + z[2]) * ts and z[1] * ts <= wy < (z[1] + z[3]) * ts:
                return ("exit", i)
        for i, t in enumerate(self.level["triggers"]):
            zb = lm.zone_box(t, ts)
            if zb and zb[0] <= wx < zb[0] + zb[2] and zb[1] <= wy < zb[1] + zb[3]:
                if best is None or zb[2] * zb[3] < best[0]:
                    best = (zb[2] * zb[3], i)
        return ("trigger", best[1]) if best else None

    def hit_light(self, wx, wy):
        """La luz cuyo sol está bajo el ratón: ("light", i) o None. La
        distancia va en píxeles de PANTALLA (12), así se acierta igual con
        cualquier zoom (antes eran 10 px del mundo: 5 en pantalla a zoom 0,5)."""
        tol = max(10, 12 / self.zoom)
        for i, l in enumerate((self.level.get("lighting") or {}).get("lights", [])):
            if abs(wx - l["x"]) <= tol and abs(wy - l["y"]) <= tol:
                return ("light", i)
        return None

    def select_mech(self, what):
        self.selected = what
        self.mech_panel.show(*what) if what else self.mech_panel.show(None, None)
        self.request_render()

    def selected_item(self, sel=None):
        sel = sel or self.selected
        if not sel:
            return None
        if sel[0] == "mech":
            return self.level["mechanisms"][sel[1]]
        if sel[0] == "trigger":
            return self.level["triggers"][sel[1]]
        if sel[0] in ("entry", "exit"):
            return self.level[sel[0] + "s"][sel[1]]
        if sel[0] == "light":
            return self.level["lighting"]["lights"][sel[1]]
        if sel[0] == "wave":
            return self.level["waves"][sel[1]]
        if sel[0] == "object":
            return self.level["objects"][sel[1]]
        if sel[0] == "decor":
            return self.level["decor"][sel[1]]
        return self.level["parallax"][sel[1]]["items"][sel[2]]

    # --- Ratón --------------------------------------------------------------------

    def tile_at(self, wx, wy):
        ts = self.ts()
        return int(math.floor(wx / ts)), int(math.floor(wy / ts))

    def in_bounds(self, tx, ty):
        return 0 <= tx < self.level["width"] and 0 <= ty < self.level["height"]

    def snap(self, v, step, event):
        if event is not None and event.state & 0x0001:  # Mayús: sin rejilla
            return round(v)
        return round(v / step) * step

    def on_motion(self, event):
        if not self.level:
            return
        self.hover = self.to_world(event.x, event.y)
        wx, wy = self.hover
        tx, ty = self.tile_at(wx, wy)
        what = self.hit(wx, wy)
        extra = ""
        if what:
            item = self.selected_item(what)
            extra = f" · encima: {item.get('type') or item.get('id')}"
        elif (tx, ty) in self.tiles:
            t = self.tiles[(tx, ty)]
            extra = f" · baldosa: {t['t']}{' ' + t['s'] if 's' in t else ''}"
        self.set_status(f"x {wx:.0f}, y {wy:.0f} px · baldosa {tx}, {ty}{extra}")
        self.request_render()

    def on_pan_start(self, event):
        self.pan_from = (event.x, event.y, self.view_x, self.view_y)

    def on_pan_drag(self, event):
        x0, y0, vx, vy = self.pan_from
        self.view_x = vx - (event.x - x0) / self.zoom
        self.view_y = vy - (event.y - y0) / self.zoom
        self.clamp_view()
        self.request_render()

    def on_wheel(self, event, d):
        if event.state & 0x0004:  # Ctrl: zoom
            zooms = ZOOMS
            i = min(range(len(zooms)), key=lambda k: abs(zooms[k] - self.zoom))
            i = max(0, min(len(zooms) - 1, i - d))
            self.set_zoom(zooms[i], (event.x, event.y))
        elif event.state & 0x0001:  # Mayús: horizontal
            self.scroll_by(d * 96, 0)
        else:
            self.scroll_by(0, d * 64)

    def on_left_down(self, event):
        if not self.level:
            return
        if self.space_down:
            self.on_pan_start(event)
            self.drag = ("pan",)
            return
        wx, wy = self.to_world(event.x, event.y)
        if self.brush and self.brush.kind in ("mech", "zone") and self.mode.get() == "front":
            self.mech_down(wx, wy, shift=bool(event.state & 0x0001))
            return
        # Una luz se selecciona (y se arrastra) con un clic en su sol, con
        # cualquier pincel: las luces están en el aire y no tapan nada que pintar.
        light = self.hit_light(wx, wy) if self.mode.get() == "front" else None
        if light:
            self.push_undo()
            self.select_mech(light)
            self.drag = ("move_mech", light[0], light[1], self.tile_at(wx, wy))
            return
        # Ctrl + clic con un centinela elegido: un punto más de su ruta.
        sel = self.selected_item() if self.selected and self.selected[0] == "object" else None
        if event.state & 0x0004 and sel and self.is_sentinel(sel):
            self.push_undo()
            sel.setdefault("route", []).append(list(self.tile_at(wx, wy)))
            self.mark_dirty()
            self.mech_panel.show("object", self.selected[1])
            self.request_render()
            return
        what = self.hit(wx, wy)
        if what and (self.brush is None or self.brush.kind in ("object", "decor") or self.mode.get() == "back"):
            # Mover lo que hay debajo.
            self.push_undo()
            self.selected = what
            item = self.selected_item()
            if what[0] == "object" and (self.is_sentinel(item) or self.is_shop(item)):
                self.mech_panel.show("object", what[1])
            else:
                self.mech_panel.show(None, None)
            self.drag = ("move", wx, wy, item["x"], item["y"])
            self.request_render()
            return
        self.push_undo()
        self.selected = None
        self.mech_panel.show(None, None)
        self.drag = ("paint",)
        self.apply_brush(wx, wy, event)

    def on_left_drag(self, event):
        if not self.drag:
            return
        if self.drag[0] == "pan":
            self.on_pan_drag(event)
            return
        wx, wy = self.to_world(event.x, event.y)
        self.hover = (wx, wy)
        if self.drag[0] == "move":
            _, sx, sy, ix, iy = self.drag
            item = self.selected_item()
            nx, ny = ix + (wx - sx), iy + (wy - sy)
            if self.selected[0] == "object":
                ts = self.ts()
                item["x"] = self.snap(nx - ts / 2, ts / 2, event) + ts / 2 if not event.state & 1 else round(nx)
                item["y"] = self.snap(ny, ts, event)
            else:
                item["x"], item["y"] = self.snap(nx, 8, event), self.snap(ny, 8, event)
            self.mark_dirty()
            self.request_render()
        elif self.drag[0] == "paint" and self.brush and self.brush.kind in ("terrain", "tile", "slope"):
            self.apply_brush(wx, wy, event)
        elif self.drag[0] == "rect":
            self.drag = ("rect", self.drag[1], self.tile_at(wx, wy))
            self.request_render()
        elif self.drag[0] == "move_mech" and self.drag[1] == "wave":
            w = self.level["waves"][self.drag[2]]
            at = lm.at_from_point(self.level, wx, wy, *self.screen_size())
            if at != w.get("at"):
                w["at"] = at
                self.mark_dirty()
                self.mech_panel.show("wave", self.drag[2])
                self.request_render()
        elif self.drag[0] == "move_mech":
            _, kind, i, last = self.drag
            tx, ty = self.tile_at(wx, wy)
            dx, dy = tx - last[0], ty - last[1]
            if dx or dy:
                if kind == "mech":
                    lm.move_mechanism(self.level["mechanisms"][i], dx, dy)
                elif kind == "entry":
                    en = self.level["entries"][i]
                    en["x"] += dx * self.ts()
                    en["y"] += dy * self.ts()
                elif kind == "light":
                    li = self.level["lighting"]["lights"][i]
                    li["x"] += dx * self.ts()
                    li["y"] += dy * self.ts()
                elif kind == "exit":
                    z = self.level["exits"][i]["zone"]
                    z[0], z[1] = z[0] + dx, z[1] + dy
                else:
                    z = self.level["triggers"][i]["zone"]
                    z[0], z[1] = z[0] + dx, z[1] + dy
                self.drag = ("move_mech", kind, i, (tx, ty))
                self.mark_dirty()
                self.request_render()

    def on_left_up(self, _event):
        if self.drag and self.drag[0] == "rect":
            self.mech_create(self.drag[1], self.drag[2])
        self.drag = None
        self.end_action()

    # --- Mecanismos y disparadores (tools/levelmech.py) ---------------------------

    def mech_down(self, wx, wy, shift=False):
        """Clic con un pincel de Mecanismos o Disparadores: sobre uno ya puesto,
        lo selecciona (y se puede arrastrar); en vacío, empieza a crear. Con
        Mayús y una plataforma seleccionada, añade un punto a su camino."""
        what = self.hit_mech(wx, wy)
        tile = self.tile_at(wx, wy)
        self.push_undo()
        sel = self.selected_item() if self.selected and self.selected[0] == "mech" else None
        if shift and self.selected and self.selected[0] == "wave":
            w = self.level["waves"][self.selected[1]]
            if isinstance(w.get("path"), list):
                cx, cy = lm.wave_camera(self.level, w.get("at", 0), *self.screen_size())
                w["path"].append([round(wx - cx), round(wy - cy)])
            else:
                self.set_status("Para dibujarla a mano, elige la trayectoria \"a mano (puntos)\".", error=True)
            self.mark_dirty()
            self.mech_panel.show(*self.selected)
            self.request_render()
            return
        if shift and sel and sel["type"] == "platform":
            sel.setdefault("path", []).append([tile[0], tile[1]])
            self.mark_dirty()
            self.mech_panel.show(*self.selected)
            self.request_render()
            return
        if what:
            self.select_mech(what)
            self.drag = ("move_mech", what[0], what[1], tile)
            return
        if not self.in_bounds(*tile):
            return
        if self.brush.key == "wave":
            enemy = next((cid for cid, c in self.characters.items()
                          if c.get("type") == "enemy" and "autoscroll" in c.get("views", [])), None)
            i = lm.make_wave(self.level, lm.at_from_point(self.level, wx, wy, *self.screen_size()), enemy)
            self.select_mech(("wave", i))
            self.drag = ("move_mech", "wave", i, tile)
            self.mark_dirty()
            self.request_render()
            return
        if self.brush.key in ("light_point", "light_spot"):
            ts = self.ts()
            lm.make_light(self.level, tile[0] * ts + ts // 2, tile[1] * ts + ts // 2,
                          "spot" if self.brush.key == "light_spot" else "point")
            self.select_mech(("light", len(self.level["lighting"]["lights"]) - 1))
            self.mark_dirty()
            self.request_render()
            return
        if self.brush.key in ("button", "spawner", "entry"):
            self.mech_create(tile, tile)
        else:
            self.drag = ("rect", tile, tile)
        self.request_render()

    def mech_create(self, a, b):
        key = self.brush.key
        if key == "entry":
            self.level["entries"].append(lm.make_entry(self.level, a, self.ts()))
            self.select_mech(("entry", len(self.level["entries"]) - 1))
        elif key == "exit":
            self.level["exits"].append(lm.make_exit(a, b))
            self.select_mech(("exit", len(self.level["exits"]) - 1))
        elif key == "zone":
            self.level["triggers"].append(lm.make_trigger(self.level, a, b))
            self.select_mech(("trigger", len(self.level["triggers"]) - 1))
        elif key == "group":
            cells = set(lm.rect_tiles(a, b))
            tiles = [t for k, t in self.tiles.items() if k in cells]
            if not tiles:
                self.set_status("Arrastra sobre baldosas ya pintadas para convertirlas en un grupo.", error=True)
                return
            for t in tiles:
                del self.tiles[(t["x"], t["y"])]
            self.level["mechanisms"].append(lm.make_group(self.level, tiles))
            self.select_mech(("mech", len(self.level["mechanisms"]) - 1))
        else:
            enemy = next((cid for cid, c in self.characters.items()
                          if c.get("type") == "enemy" and self.view() in c.get("views", ["side"])), None)
            self.level["mechanisms"].append(lm.make_mechanism(self.level, key, a, b, character=enemy))
            self.select_mech(("mech", len(self.level["mechanisms"]) - 1))
        self.mark_dirty()

    def delete_mech(self, what):
        """Borra un mecanismo o disparador y las acciones que lo usaban. Un
        grupo devuelve sus baldosas al nivel."""
        kind, i = what
        if kind in ("entry", "exit"):
            self.level[kind + "s"].pop(i)
            self.select_mech(None)
            return
        if kind == "light":
            self.level["lighting"]["lights"].pop(i)
            self.select_mech(None)
            return
        if kind == "wave":
            self.level["waves"].pop(i)
            self.select_mech(None)
            return
        if kind == "mech":
            m = self.level["mechanisms"].pop(i)
            if m["type"] == "group":
                for t in m.get("tiles", []):
                    self.tiles[(t["x"], t["y"])] = dict(t)
            gone = m["id"]
        else:
            gone = self.level["triggers"].pop(i)["id"]
        for t in self.level["triggers"]:
            t["do"] = [a for a in t.get("do", []) if a.get("target") != gone]
            if t.get("button") == gone:
                t.pop("button")
        if self.preview == gone:
            self.preview = None
        self.select_mech(None)

    def end_action(self):
        self.request_render()

    def apply_brush(self, wx, wy, event):
        br = self.brush
        if not br:
            return
        ts = self.ts()
        if self.mode.get() == "back":
            layer = self.current_layer()
            if not layer:
                messagebox.showinfo("Sin capas", "Añade primero una capa de fondo con '+'.")
                self.drag = None
                return
            img = self.decor_imgs[br.key]
            ox, oy = self.layer_offset(layer)
            sx, sy = wx - self.view_x, wy - self.view_y
            x = self.snap(sx - ox - img.width / 2, 8, event)
            y = self.snap(sy - oy - img.height / 2, 8, event)
            layer.setdefault("items", []).append({"id": br.key, "x": x, "y": y})
            self.selected = ("layer", self.layer_index, len(layer["items"]) - 1)
            self.drag = None
        elif br.kind in ("terrain", "tile"):
            tx, ty = self.tile_at(wx, wy)
            if self.in_bounds(tx, ty):
                self.tiles[(tx, ty)] = {"x": tx, "y": ty, "t": br.key}
        elif br.kind == "slope":
            tx, ty = self.tile_at(wx, wy)
            for dx, shape in br.extra["parts"]:
                if self.in_bounds(tx + dx, ty):
                    self.tiles[(tx + dx, ty)] = {"x": tx + dx, "y": ty, "t": br.key, "s": shape}
        elif br.kind == "object":
            info = br.extra["info"]
            x = math.floor(wx / ts) * ts + ts / 2 if not event.state & 1 else round(wx)
            y = round(math.floor(wy / ts) * ts + ts) if not event.state & 1 else round(wy)
            if br.key.startswith("player:"):
                # Un inicio por jugador: sustituye al que hubiera de ese mismo
                # jugador (slot), sea del personaje que sea. El 1 no lleva "slot".
                try:
                    slot = max(1, int(self.slot_var.get()))
                except (tk.TclError, ValueError):
                    slot = 1
                self.level["objects"] = [o for o in self.level["objects"]
                                         if not (o["type"] == "player" and o.get("slot", 1) == slot)]
                start = {"type": "player", "character": info["character"], "x": x, "y": y}
                if slot > 1:
                    start["slot"] = slot
                self.level["objects"].append(start)
            else:
                if info.get("unique"):
                    self.level["objects"] = [o for o in self.level["objects"] if o["type"] != br.key]
                self.level["objects"].append({"type": br.key, "x": x, "y": y})
            self.selected = ("object", len(self.level["objects"]) - 1)
            self.drag = None
        elif br.kind == "decor":
            img = self.decor_imgs[br.key]
            x = self.snap(wx - img.width / 2, 8, event)
            y = self.snap(wy - img.height / 2, 8, event)
            self.level["decor"].append({"id": br.key, "x": x, "y": y, "front": bool(self.decor_front_var.get())})
            self.selected = ("decor", len(self.level["decor"]) - 1)
            self.drag = None
        self.mark_dirty()
        self.request_render()

    def on_right_down(self, event):
        if not self.level:
            return
        self.push_undo()
        self.erase_at(*self.to_world(event.x, event.y))

    def on_right_drag(self, event):
        wx, wy = self.to_world(event.x, event.y)
        self.hover = (wx, wy)
        self.erase_at(wx, wy, items=False)

    def erase_at(self, wx, wy, items=True):
        mech = self.hit_mech(wx, wy) if items and self.brush and self.brush.kind in ("mech", "zone") else None
        mech = mech or (self.hit_light(wx, wy) if items and self.mode.get() == "front" else None)
        if mech:
            self.delete_mech(mech)
            self.mark_dirty()
            self.request_render()
            return
        what = self.hit(wx, wy) if items else None
        if what:
            self.delete_item(what)
        elif self.mode.get() == "front":
            tile = self.tile_at(wx, wy)
            if tile in self.tiles:
                del self.tiles[tile]
        self.mark_dirty()
        self.request_render()

    def delete_item(self, what):
        if what[0] in ("mech", "trigger", "entry", "exit", "light", "wave"):
            self.delete_mech(what)
            return
        if what[0] == "object":
            del self.level["objects"][what[1]]
        elif what[0] == "decor":
            del self.level["decor"][what[1]]
        else:
            del self.level["parallax"][what[1]]["items"][what[2]]
        self.selected = None

    def delete_selected(self):
        if self.selected and not isinstance(self.focus_get(), (tk.Entry, ttk.Entry, ttk.Spinbox)):
            self.push_undo()
            self.delete_item(self.selected)
            self.mark_dirty()
            self.request_render()

    # --- Dibujo -------------------------------------------------------------------

    def request_render(self):
        if self._render_job is None:
            self._render_job = self.after(15, self.render)

    def fade(self, key, img, alpha):
        k = (key, alpha)
        if k not in self.fade_cache:
            self.fade_cache[k] = faded(img, alpha)
        return self.fade_cache[k]

    def tile_key(self, t):
        """Qué dibujo lleva una baldosa (con el mismo autotiling que el juego)."""
        if "s" in t:
            return f"{t['t']}:{t['s']}"
        if t["t"] in self.elements.get("terrains", {}):
            above = self.tiles.get((t["x"], t["y"] - 1))
            covered = above and (("s" in above) or above["t"] in self.elements["terrains"])
            return f"{t['t']}:{'fill' if covered else 'top'}"
        return t["t"]

    def render(self):
        self._render_job = None
        if not self.level:
            return
        cw, ch = self.canvas.winfo_width(), self.canvas.winfo_height()
        if cw < 10 or ch < 10:
            return
        if getattr(self, "_view_pending", False):
            # Al abrir un nivel: el mayor zoom con el que cabe en altura y la
            # vista abajo a la izquierda, donde suele empezar.
            self._view_pending = False
            fits = [zz for zz in ZOOMS if self.world_h() * zz <= ch - 16]
            self.zoom = fits[-1] if fits else ZOOMS[0]
            self.zoom_box.set(f"{self.zoom:g}")
            self.view_x = -16
            self.view_y = self.world_h() - self.view_h_world() + 16
            self.clamp_view()
        z = self.zoom
        vw, vh = int(math.ceil(cw / z)), int(math.ceil(ch / z))
        vx, vy = self.view_x, self.view_y
        back = self.mode.get() == "back"
        ts = self.ts()

        img = Image.new("RGBA", (vw, vh), (16, 16, 20, 255))
        bg = PALETTE.get(self.level.get("background", "BLUE"), (41, 173, 255)) + (255,)
        # Fondo del nivel solo dentro del mundo.
        wx0, wy0 = int(-vx), int(-vy)
        ImageDraw.Draw(img).rectangle([wx0, wy0, wx0 + self.world_w() - 1, wy0 + self.world_h() - 1], fill=bg)

        def paste(im, x, y):
            x, y = int(round(x)), int(round(y))
            if x >= vw or y >= vh or x + im.width <= 0 or y + im.height <= 0:
                return
            img.alpha_composite(im, (max(x, 0), max(y, 0)),
                                (max(-x, 0), max(-y, 0), im.width, im.height))

        # Capas de parallax.
        for li, layer in enumerate(self.level.get("parallax", [])):
            alpha = 1.0 if not back or li == self.layer_index else 0.35
            for it in layer.get("items", []):
                src = self.decor_imgs.get(it["id"])
                if src is None:
                    continue
                im = src if alpha == 1.0 else self.fade(("d", it["id"]), src, alpha)
                for x, y in self.item_screen_positions(layer, it):
                    paste(im, x, y)

        fg_alpha = 0.3 if back else 1.0

        def put(key, im, x, y):
            paste(im if fg_alpha == 1.0 else self.fade(key, im, fg_alpha), x - vx, y - vy)

        for d in self.level["decor"]:
            if not d.get("front") and d["id"] in self.decor_imgs:
                put(("d", d["id"]), self.decor_imgs[d["id"]], d["x"], d["y"])
        x0, x1 = max(0, int(vx // ts)), min(self.level["width"] - 1, int((vx + vw) // ts))
        y0, y1 = max(0, int(vy // ts)), min(self.level["height"] - 1, int((vy + vh) // ts))
        for ty in range(y0, y1 + 1):
            for tx in range(x0, x1 + 1):
                t = self.tiles.get((tx, ty))
                if t:
                    key = self.tile_key(t)
                    im = self.tile_imgs.get(key)
                    if im is None:
                        im = Image.new("RGBA", (ts, ts), (255, 0, 255, 255))
                    put(("t", key), im, tx * ts, ty * ts)
        for o in self.level["objects"]:
            im = self.object_image(object_key(o))
            put(("o", object_key(o)), im, o["x"] - im.width / 2, o["y"] - im.height)
        for d in self.level["decor"]:
            if d.get("front") and d["id"] in self.decor_imgs:
                put(("d", d["id"]), self.decor_imgs[d["id"]], d["x"], d["y"])

        # Vista previa de la iluminación (la misma fórmula que el shader del juego).
        if not back and self.light_var.get():
            img = lm.apply_lighting(img, self.level, vx, vy)
        if not back:
            preview = lm.preview_states(self.level, self.preview) if self.preview else None
            lm.draw_overlay(img, paste, self.level, ts, vx, vy, self.tile_imgs, self.tile_key,
                            selected=self.selected, preview=preview, screen=self.screen_size())
        # Rejilla, textos y marcos: en una capa transparente que se compone al
        # final (ImageDraw no mezcla sobre RGBA: sustituiría los píxeles).
        over = Image.new("RGBA", img.size, (0, 0, 0, 0))
        draw = ImageDraw.Draw(over)
        if self.drag and self.drag[0] == "rect":
            (ax, ay), (bx, by) = self.drag[1], self.drag[2]
            draw.rectangle([min(ax, bx) * ts - vx, min(ay, by) * ts - vy,
                            (max(ax, bx) + 1) * ts - vx - 1, (max(ay, by) + 1) * ts - vy - 1],
                           outline=(255, 204, 51, 255), width=2)
        # Rejilla, bordes del mundo y tamaño de una pantalla del juego.
        if self.grid_var.get() and not back and z >= 0.75:
            for gx in range(x0, x1 + 2):
                X = gx * ts - vx
                draw.line([X, max(wy0, 0), X, min(wy0 + self.world_h(), vh)], fill=(255, 255, 255, 28))
            for gy in range(y0, y1 + 2):
                Y = gy * ts - vy
                draw.line([max(wx0, 0), Y, min(wx0 + self.world_w(), vw), Y], fill=(255, 255, 255, 28))
        draw.rectangle([wx0, wy0, wx0 + self.world_w(), wy0 + self.world_h()], outline=(255, 204, 51, 255))
        # Número de jugador encima de cada inicio ("J1", "J2"...).
        if not back:
            for o in self.level["objects"]:
                if o["type"] == "player":
                    im = self.object_image(object_key(o))
                    draw.text((o["x"] - vx - 8, o["y"] - im.height - vy - 14), f"J{o.get('slot', 1)}",
                              fill=(255, 255, 255, 255))
        # Cámara por pantallas: la rejilla de pantallas (640x360).
        if (self.level.get("camera") or {}).get("mode") == "screens" and not back:
            for gx in range(0, self.world_w() + 1, 640):
                draw.line([gx - vx, wy0, gx - vx, wy0 + self.world_h()], fill=(255, 119, 168, 200), width=2)
            for gy in range(0, self.world_h() + 1, 360):
                draw.line([wx0, gy - vy, wx0 + self.world_w(), gy - vy], fill=(255, 119, 168, 200), width=2)
        start = next((o for o in self.level["objects"] if o["type"] == "player" and o.get("slot", 1) == 1), None)
        if start and not back and (self.level.get("camera") or {}).get("mode") != "screens":
            sw, sh = self.screen_size()
            if self.view() == "autoscroll":
                sx, sy = lm.wave_camera(self.level, 0, sw, sh)
            else:
                sx = max(0, start["x"] - sw / 2)
                sy = max(0, min(self.world_h() - sh, start["y"] - 56 - sh / 2))
            sx, sy = sx - vx, sy - vy
            draw.rectangle([sx, sy, sx + sw, sy + sh], outline=(255, 255, 255, 90))
            draw.text((sx + 4, sy + 4), f"pantalla inicial ({sw}x{sh})", fill=(255, 255, 255, 140))

        # Selección y vista previa del pincel.
        if self.selected and self.selected[0] not in ("mech", "trigger", "entry", "exit", "light", "wave"):
            if self.selected[0] == "object":
                x, y, w, h = self.object_box(self.selected_item())
            elif self.selected[0] == "decor":
                x, y, w, h = self.decor_box(self.selected_item())
            else:
                layer = self.current_layer()
                it = self.selected_item()
                src = self.decor_imgs.get(it["id"])
                (px, py) = self.item_screen_positions(layer, it)[0] if layer else (0, 0)
                x, y, w, h = px + vx, py + vy, *(src.size if src else (32, 32))
            draw.rectangle([x - vx - 2, y - vy - 2, x - vx + w + 1, y - vy + h + 1], outline=(255, 204, 51, 255), width=2)
        if self.hover and self.brush and not self.drag:
            wx, wy = self.hover
            br = self.brush
            if br.kind in ("terrain", "tile", "slope") and not back:
                tx, ty = self.tile_at(wx, wy)
                w = ts * (len(br.extra.get("parts", [])) or 1)
                paste(self.fade(("b", br.key, br.label), br.image, 0.6), tx * ts - vx, ty * ts - vy)
                draw.rectangle([tx * ts - vx, ty * ts - vy, tx * ts - vx + w - 1, ty * ts - vy + ts - 1],
                               outline=(255, 255, 255, 200))
            elif br.kind == "object" and not back and not self.hit(wx, wy):
                x = math.floor(wx / ts) * ts + ts / 2
                y = math.floor(wy / ts) * ts + ts
                paste(self.fade(("b", br.key), br.image, 0.5), x - br.image.width / 2 - vx, y - br.image.height - vy)
            elif br.kind == "decor" and not self.hit(wx, wy):
                paste(self.fade(("b", br.key), br.image, 0.5), wx - br.image.width / 2 - vx, wy - br.image.height / 2 - vy)

        img.alpha_composite(over)
        if z != 1:
            img = img.resize((int(vw * z), int(vh * z)), Image.NEAREST)
        self._photo = ImageTk.PhotoImage(img)
        self.canvas.delete("all")
        self.canvas.create_image(0, 0, image=self._photo, anchor="nw")
        if back and not self.level.get("parallax"):
            self.canvas.create_text(cw / 2, 30, fill="#fff", text="Añade una capa de fondo con '+' (a la izquierda)")
        self.update_scrollbars()

    # --- Guardar, propiedades, probar --------------------------------------------

    def level_json(self):
        data = copy.deepcopy(self.level)
        data["tiles"] = sorted((dict(t) for t in self.tiles.values()), key=lambda t: (t["y"], t["x"]))
        for key in ("mechanisms", "triggers", "entries", "exits", "waves"):
            if not data.get(key):
                data.pop(key, None)
        return data

    def save(self):
        if not self.level:
            return False
        if not self.level_name:
            name = self.ask_name("Guardar nivel", "nivel1")
            if not name:
                return False
            self.level_name = name
        d = self.levels_dir()
        d.mkdir(parents=True, exist_ok=True)
        (d / f"{self.level_name}.json").write_text(json.dumps(self.level_json(), indent=1, ensure_ascii=False) + "\n")
        self.write_index(d)
        self.level_box["values"] = self.list_levels()
        self.level_box.set(self.level_name)
        self.dirty = False
        self.update_title()
        self.set_status(f"Guardado data/levels/{self.level_name}.json")
        return True

    def ask_name(self, title, initial=""):
        name = simpledialog.askstring(title, "Nombre del archivo (a-z, 0-9 y _):", initialvalue=initial, parent=self)
        if not name:
            return None
        name = name.strip()
        if not NAME_RE.match(name):
            messagebox.showerror("Nombre no válido", "Usa solo minúsculas, números y _.")
            return None
        return name

    def first_player(self, view="side"):
        return next((cid for cid, c in self.characters.items()
                     if c.get("type") == "player" and view in c.get("views", ["side"])), None)

    def ask_view(self):
        """Diálogo: ¿cómo se ve el nivel? Devuelve "side", "top" o None."""
        win = tk.Toplevel(self)
        win.title("Vista del nivel")
        win.transient(self)
        frm = ttk.Frame(win, padding=12)
        frm.pack()
        ttk.Label(frm, text="¿Cómo se ve el nivel?").pack(anchor="w", pady=(0, 6))
        var = tk.StringVar(value="side")
        for view, label in VIEW_LABELS.items():
            ttk.Radiobutton(frm, text=label, value=view, variable=var).pack(anchor="w")
        result = {}
        ttk.Button(frm, text="Crear", command=lambda: (result.update(view=var.get()), win.destroy())).pack(
            anchor="e", pady=(10, 0))
        win.grab_set()
        self.wait_window(win)
        return result.get("view")

    def new_level(self, name=None, view=None):
        """Nuevo nivel. Sin argumentos, pregunta el nombre y la vista."""
        if not self.game or not self.confirm_discard():
            return
        name = name or self.ask_name("Nuevo nivel", f"nivel{len(self.list_levels()) + 1}")
        if not name:
            return
        if name in self.list_levels():
            messagebox.showerror("Ya existe", f"Ya hay un nivel '{name}'.")
            return
        view = view or self.ask_view()
        if not view:
            return
        floors = list(self.elements.get("floors", {}))
        terrains = list(self.elements.get("terrains", {}))
        wall = ("stone" if "stone" in terrains else terrains[0]) if view != "side" else (
            "grass" if "grass" in terrains else terrains[0])
        data = new_level(name, ts=self.elements.get("tile_size", 32), player=self.first_player(view),
                         view=view, floor=floors[0] if floors else None, wall=wall, screen=self.screen_size())
        self.load_level_data(data, name)
        self.save()

    def set_lighting(self, enabled, preset, strength=None, color=None):
        """Iluminación del nivel (el diálogo la usa; las pruebas, también)."""
        cfg = lm.lighting_of(self.level)
        cfg["enabled"] = bool(enabled)
        amb = {"preset": preset}
        if preset == "custom":
            amb["color"] = list(color or (128, 128, 160))
            amb["strength"] = strength if strength is not None else 0.5
        cfg["ambient"] = amb
        self.mark_dirty()
        self.request_render()

    def edit_lighting(self):
        if not self.level:
            return
        cfg = self.level.get("lighting") or {"enabled": False, "ambient": {"preset": "night"}}
        win = tk.Toplevel(self)
        win.title("Iluminación del nivel")
        win.transient(self)
        frm = ttk.Frame(win, padding=10)
        frm.pack()
        on = tk.BooleanVar(value=cfg.get("enabled", True) is not False and "lighting" in self.level)
        ttk.Checkbutton(frm, text="Iluminación activada", variable=on).grid(row=0, column=0, columnspan=2, sticky="w")
        names = lm.PRESET_NAMES
        preset = tk.StringVar(value=names.get(cfg.get("ambient", {}).get("preset", "night")))
        ttk.Label(frm, text="Ambiente").grid(row=1, column=0, sticky="w", pady=4)
        ttk.Combobox(frm, state="readonly", values=list(names.values()), textvariable=preset, width=16).grid(
            row=1, column=1, sticky="w")
        strength = tk.DoubleVar(value=cfg.get("ambient", {}).get("strength", 0.5))
        ttk.Label(frm, text="Fuerza (a medida)").grid(row=2, column=0, sticky="w")
        NumberSlider(frm, strength, 0, 1, 0.05, length=160).grid(row=2, column=1, sticky="w")
        color = tk.StringVar(value=" ".join(str(c) for c in cfg.get("ambient", {}).get("color", [128, 128, 160])))
        ttk.Label(frm, text="Color (a medida: R G B)").grid(row=3, column=0, sticky="w")
        ttk.Entry(frm, textvariable=color, width=14).grid(row=3, column=1, sticky="w")
        ttk.Label(frm, text="día · atardecer · noche · oscuridad, o a medida. Las luces se ponen con el pincel Luces.",
                  foreground="#666", wraplength=320).grid(row=4, column=0, columnspan=2, sticky="w", pady=6)

        def apply():
            self.push_undo()
            key = next(k for k, v in names.items() if v == preset.get())
            try:
                rgb = [max(0, min(255, int(v))) for v in color.get().split()][:3]
            except ValueError:
                rgb = None
            self.set_lighting(on.get(), key, strength.get(), rgb if rgb and len(rgb) == 3 else None)
            win.destroy()
        ttk.Button(frm, text="Aplicar", command=apply).grid(row=5, column=1, sticky="e")

    def edit_properties(self):
        if not self.level:
            return
        win = tk.Toplevel(self)
        win.title("Propiedades del nivel")
        win.transient(self)
        frm = ttk.Frame(win, padding=10)
        frm.pack()
        name_var = tk.StringVar(value=spritelib.tr(self.level.get("name")) or "")
        w_var = tk.IntVar(value=self.level["width"])
        h_var = tk.IntVar(value=self.level["height"])
        bg_var = tk.StringVar(value=self.level.get("background", "BLUE"))
        view_var = tk.StringVar(value=VIEW_LABELS[self.view()])
        sdir, sspeed = lm.scroll_of(self.level)
        dir_var = tk.StringVar(value=lm.SCROLL_DIRS[sdir])
        speed_var = tk.IntVar(value=sspeed)
        none_cut = "(ninguna)"
        cuts = [none_cut] + lm.list_cutscenes(self.levels_dir().parent)
        start_var = tk.StringVar(value=self.level.get("on_start") or none_cut)
        finish_var = tk.StringVar(value=self.level.get("on_finish") or none_cut)
        lmap = self.level.get("map") or {}
        map_key = "off" if lmap.get("enabled") is False else lmap.get("mode", "")
        map_var = tk.StringVar(value=MAP_MODES.get(map_key, MAP_MODES[""]))
        rest_var = tk.BooleanVar(value=lmap.get("update") == "rest")
        cam_var = tk.StringVar(value=CAMERA_LABELS[(self.level.get("camera") or {}).get("mode", "follow")])
        music_names = {"": "(sigue la que suena)", "none": "(silencio)"}
        music_values = list(music_names) + spritelib.list_music()
        music_var = tk.StringVar(value=music_names.get(self.level.get("music", ""), self.level.get("music", "")))
        inv_names = {None: "(lo que diga el juego)", True: "sí", False: "no"}
        inv_var = tk.StringVar(value=inv_names[self.level.get("inventory")])
        none_next = "(ninguno: pantalla de resultado)"
        next_var = tk.StringVar(value=self.level.get("next") or none_next)
        others = [n for n in self.list_levels() if n != self.level_name]
        # También un mundo de salas: "world:<mundo>" (se ve como "mundo: <mundo>").
        wdir = spritelib.GAME_DIR / "src/data/worlds"
        worlds = sorted(f.stem for f in wdir.glob("*.json") if f.stem != "index") if wdir.is_dir() else []
        others += [f"mundo: {w}" for w in worlds]
        # Y los créditos del final: "scene:credits" (core/kit/scenes/credits.lua).
        others.append(CREDITS_NEXT)
        current_next = self.level.get("next") or ""
        if current_next.startswith("world:"):
            next_var.set("mundo: " + current_next[len("world:"):])
        elif current_next == "scene:credits":
            next_var.set(CREDITS_NEXT)
        show_title_var = tk.BooleanVar(value=bool(self.level.get("show_title")))
        rows = (("Título", ttk.Entry(frm, textvariable=name_var, width=24)),
                ("", ttk.Checkbutton(frm, text="Mostrar el título al empezar el nivel", variable=show_title_var)),
                ("Vista", ttk.Combobox(frm, state="readonly", values=list(VIEW_LABELS.values()),
                                       textvariable=view_var, width=34)),
                ("Autoscroll: avanza", ttk.Combobox(frm, state="readonly", values=list(lm.SCROLL_DIRS.values()),
                                                    textvariable=dir_var, width=34)),
                ("Autoscroll: px/s", ttk.Spinbox(frm, from_=0, to=600, increment=5, textvariable=speed_var, width=8)),
                ("Música", ttk.Combobox(frm, state="readonly", textvariable=music_var, width=34,
                                        values=[music_names.get(v, v) for v in music_values])),
                ("Inventario (equipar)", ttk.Combobox(frm, state="readonly", values=list(inv_names.values()),
                                                      textvariable=inv_var, width=34)),
                ("Siguiente nivel", ttk.Combobox(frm, state="readonly", values=[none_next] + others,
                                                 textvariable=next_var, width=34)),
                ("Cámara", ttk.Combobox(frm, state="readonly", values=list(CAMERA_LABELS.values()),
                                        textvariable=cam_var, width=34)),
                ("Mapa", ttk.Combobox(frm, state="readonly", values=list(MAP_MODES.values()),
                                      textvariable=map_var, width=34)),
                ("Cinemática al empezar", ttk.Combobox(frm, state="readonly", values=cuts, textvariable=start_var,
                                                       width=34)),
                ("Cinemática al terminar", ttk.Combobox(frm, state="readonly", values=cuts,
                                                        textvariable=finish_var, width=34)),
                ("", ttk.Checkbutton(frm, text="Lo visto se apunta al descansar en un banco",
                                     variable=rest_var)),
                ("Ancho (baldosas)", ttk.Spinbox(frm, from_=20, to=2000, textvariable=w_var, width=8)),
                ("Alto (baldosas)", ttk.Spinbox(frm, from_=12, to=500, textvariable=h_var, width=8)),
                ("Color de fondo", ttk.Combobox(frm, state="readonly", values=list(PALETTE), textvariable=bg_var)))
        for i, (label, widget) in enumerate(rows):
            ttk.Label(frm, text=label).grid(row=i, column=0, sticky="w", pady=3)
            widget.grid(row=i, column=1, sticky="w", pady=3)
        sw, sh = self.screen_size()
        ttk.Label(frm, text=f"Baldosas de {self.ts()} px. Una pantalla son "
                            f"{sw / self.ts():g}×{sh / self.ts():g} baldosas.",
                  foreground="#666").grid(row=len(rows), column=0, columnspan=2, sticky="w")

        def apply():
            try:
                w, h = int(w_var.get()), int(h_var.get())
            except (tk.TclError, ValueError):
                return
            self.push_undo()
            self.level.update({"name": spritelib.set_tr(self.level.get("name"), name_var.get()), "width": w, "height": h, "background": bg_var.get()})
            if show_title_var.get():
                self.level["show_title"] = True
            else:
                self.level.pop("show_title", None)
            view = next(v for v, label in VIEW_LABELS.items() if label == view_var.get())
            old_view = self.view()
            if view == "autoscroll":
                direction = next(k for k, label in lm.SCROLL_DIRS.items() if label == dir_var.get())
                try:
                    speed = max(0, int(speed_var.get()))
                except (tk.TclError, ValueError):
                    speed = 40
                self.level["view"] = {"mode": view, "direction": direction, "speed": speed}
            else:
                self.level["view"] = {"mode": view}
            if view != old_view:
                self.build_brushes()   # otra vista: otra paleta y otros personajes
                self.draw_palette()
            for key, var in (("on_start", start_var), ("on_finish", finish_var)):
                if var.get() == none_cut:
                    self.level.pop(key, None)
                else:
                    self.level[key] = var.get()
            mkey = next(k for k, label in MAP_MODES.items() if label == map_var.get())
            new_map = {}
            if mkey == "off":
                new_map["enabled"] = False
            elif mkey:
                new_map["mode"] = mkey
            if rest_var.get() and mkey != "off":
                new_map["update"] = "rest"
            if new_map:
                self.level["map"] = new_map
            else:
                self.level.pop("map", None)
            cam = next(k for k, label in CAMERA_LABELS.items() if label == cam_var.get())
            if cam == "screens":
                self.level["camera"] = {"mode": "screens", "slide": (self.level.get("camera") or {}).get("slide", 0.5)}
            else:
                self.level.pop("camera", None)
            track = next((v for v in music_values if music_names.get(v, v) == music_var.get()), "")
            if track:
                self.level["music"] = track
            else:
                self.level.pop("music", None)
            inv = next(k for k, v in inv_names.items() if v == inv_var.get())
            if inv is None:
                self.level.pop("inventory", None)
            else:
                self.level["inventory"] = inv
            if next_var.get() == none_next:
                self.level.pop("next", None)
            elif next_var.get().startswith("mundo: "):
                self.level["next"] = "world:" + next_var.get()[len("mundo: "):]
            elif next_var.get() == CREDITS_NEXT:
                self.level["next"] = "scene:credits"
            else:
                self.level["next"] = next_var.get()
            self.tiles = {k: t for k, t in self.tiles.items() if t["x"] < w and t["y"] < h}
            self.mark_dirty()
            self.clamp_view()
            self.request_render()
            win.destroy()

        ttk.Button(frm, text="Aplicar", command=apply).grid(row=len(rows) + 1, column=1, sticky="e", pady=8)

    def elements_outdated(self):
        out = spritelib.ELEMENTS_OUT
        src = spritelib.elements_path()
        if not out.is_file():
            return True
        newest = max([src.stat().st_mtime] + [p.stat().st_mtime for p in (spritelib.GAME_DIR / "assets/tiles").glob("*.png")])
        return newest > out.stat().st_mtime

    def play(self):
        if not self.save():
            return
        if self.elements_outdated():
            self.set_status("Empaquetando sprites (los elementos han cambiado)…")
            self.update_idletasks()
            try:
                spritelib.pack_all(log=lambda *_: None)
            except Exception as e:
                messagebox.showerror("Error al empaquetar", str(e))
                return
        cmd = [str(spritelib.ROOT / "tools/dev.sh"), self.game, "--level", self.level_name]
        if self.debug_var.get():
            cmd.append("--debug")
        subprocess.Popen(cmd)
        self.set_status("Juego abierto en este nivel. Al guardar (Ctrl+S) se recarga en vivo.")

    def confirm_discard(self):
        if not self.dirty:
            return True
        answer = messagebox.askyesnocancel("Cambios sin guardar", "¿Guardar el nivel antes de seguir?")
        if answer is None:
            return False
        return self.save() if answer else True

    def on_close(self):
        if self.confirm_discard():
            self.destroy()


def main():
    parser = argparse.ArgumentParser(description="Editor de niveles al estilo Mario Maker.")
    parser.add_argument("--game", help="carpeta dentro de games/")
    parser.add_argument("--level", help="nivel a abrir (nombre del archivo, sin .json)")
    args = parser.parse_args()
    if not spritelib.list_games():
        sys.exit("No hay juegos en games/.")
    app = LevelEditor(args.game, args.level)
    app.mainloop()


if __name__ == "__main__":
    main()
