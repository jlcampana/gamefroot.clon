#!/usr/bin/env python3
"""Editor de personajes: jugadores y enemigos sin programar.

Un personaje junta un sprite (tools/anim-editor.py) con un comportamiento
(el jugador o una IA) y sus números. Pestañas:

  General         nombre, comportamiento, vistas en las que puede salir,
                  sprite (o caja de color), caja de colisión
  Animaciones     qué animación del sprite va con cada pose del
                  comportamiento ("alerta -> windup"), con vista previa
  Controles       (jugador) qué puede hacer, vidas por dificultad, disparo...
  Comportamiento  (enemigo) vida, puntos, daño, visión, tiempos...
  Física          sliders por vista con su simulación (tools/physicsui.py)

Guarda:
  games/<juego>/src/data/characters/<id>.json  (y el índice index.json)
  games/<juego>/src/data/physics/<id>.json
Con el juego abierto en modo desarrollo (botón "Abrir el juego" o
tools/dev.sh), los cambios se ven al guardar.

Los comportamientos que se pueden elegir, con sus poses y los rangos de cada
número, están en games/<juego>/assets/behaviors.json.

Uso:
  tools/character-editor.py [--game game_poc] [--character esqueleto]

Dependencias: scripts/install-deps.sh character-editor
Documentación: docs/tecnica/herramientas.md
"""

import argparse
import copy
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import tkinter as tk
    from tkinter import messagebox, simpledialog, ttk
    from PIL import Image, ImageDraw, ImageTk
    import spritelib
    from physicsui import PhysicsPanel
    from tkwidgets import LangPicker, NumberSlider, ScrollFrame
except ImportError as e:  # pragma: no cover - mensaje para el usuario
    sys.exit(f"Falta una dependencia ({e}). Ejecuta: scripts/install-deps.sh character-editor")

DIFFICULTIES = [("easy", "Fácil"), ("normal", "Normal"), ("hard", "Difícil")]
VIEW_NAMES = {"side": "lateral (side)", "top": "desde arriba (top)", "autoscroll": "matamarcianos (autoscroll)"}
NO_SPRITE = "(sin sprite: caja de color)"
SHADOW_STYLE_NAMES = {"none": "Sin sombra", "alpha": "Transparente", "pattern": "Trama de puntos (8/16 bits)"}
# Controles de la sombra a mano: clave del JSON, texto, mínimo, máximo, paso.
SHADOW_FIELDS = (
    ("width", "Ancho (× la caja)", 0.1, 3.0, 0.05),
    ("height", "Alto (px)", 2, 48, 1),
    ("offset_x", "Desplazamiento X", -64, 64, 1),
    ("offset_y", "Desplazamiento Y", -32, 32, 1),
)
SAME_NAME = "(la de su mismo nombre)"


def checkerboard(w, h, square=16):
    img = Image.new("RGBA", (w, h), (70, 70, 80, 255))
    d = ImageDraw.Draw(img)
    for y in range(0, h, square):
        for x in range(0, w, square):
            if (x // square + y // square) % 2:
                d.rectangle([x, y, x + square - 1, y + square - 1], fill=(85, 85, 96, 255))
    return img


def new_character(cid, behavior_id, behavior):
    """Personaje nuevo con los valores por defecto del comportamiento."""
    c = {
        "name": cid.replace("_", " ").capitalize(),
        "type": behavior.get("type", "enemy"),
        "behavior": behavior_id,
        "views": list(behavior.get("views", ["side"])),
        "color": "pink" if behavior.get("type") == "player" else "orange",
        "size": {"w": 40, "h": 100},
        "anims": {},
        "stats": {k: f["default"] for k, f in behavior.get("stats", {}).items()},
        "shadow": spritelib.default_shadow(),
    }
    if c["type"] == "player":
        c["size"]["crouch_h"] = 60
        c["controls"] = {k: True for k in behavior.get("controls", {})}
        default = behavior.get("lives", {}).get("default", 3)
        c["lives"] = {"easy": default + 2, "normal": default, "hard": max(1, default - 1)}
    return c


def fit_to_behavior(c, behavior_id, behavior):
    """Adapta un personaje a otro comportamiento sin perder lo que encaje."""
    c["behavior"] = behavior_id
    c["type"] = behavior.get("type", "enemy")
    views = behavior.get("views", ["side"])
    c["views"] = [v for v in c.get("views", []) if v in views] or list(views)
    c["anims"] = {k: v for k, v in c.get("anims", {}).items() if k in behavior.get("poses", {})}
    old = c.get("stats", {})
    c["stats"] = {k: old.get(k, f["default"]) for k, f in behavior.get("stats", {}).items()}
    if c["type"] == "player":
        c["size"].setdefault("crouch_h", c["size"].get("h", 100))
        ctl = c.get("controls", {})
        c["controls"] = {k: ctl.get(k, True) for k in behavior.get("controls", {})}
        default = behavior.get("lives", {}).get("default", 3)
        c.setdefault("lives", {"easy": default + 2, "normal": default, "hard": max(1, default - 1)})
    else:
        c["size"].pop("crouch_h", None)
        c.pop("controls", None)
        c.pop("lives", None)
    # Fases (jefes): solo los cambios de stats que tiene el comportamiento nuevo.
    if c.get("phases"):
        keep = behavior.get("stats", {})
        for ph in c["phases"]:
            ph["stats"] = {k: v for k, v in ph.get("stats", {}).items() if k in keep}
    return c


class CharacterEditor(tk.Tk):
    def __init__(self, game=None, character=None):
        super().__init__()
        self.title("Editor de personajes")
        self.geometry("1500x900")
        self.minsize(1100, 700)

        self.game = None
        self.cid = None
        self.char = None
        self.behaviors = {}
        self.dirty = False
        self.loading = False
        self.defs = {}          # sprite -> definición (assets/anims/<sprite>.json)
        self.cells = {}         # (sprite, file, frame) -> celda RGBA
        self.anchors = {}       # sprite -> (x, y)
        self.footprints = {}    # sprite -> {"side": px, "top": px} (sombra automática)
        self.canvas_imgs = {}   # lienzo -> imágenes de Tk (para que no se liberen)
        self.preview_pose = None
        self.play_t = 0.0
        self.last_tick = time.perf_counter()

        self._build_ui()
        self.bind("<Control-s>", lambda e: self.save())

        games = spritelib.list_games()
        self.game_box["values"] = games
        if games:
            self.select_game(game if game in games else games[0], character)
        self.after(16, self.tick)
        self.protocol("WM_DELETE_WINDOW", self.on_close)

    # --- Interfaz -----------------------------------------------------------

    def _build_ui(self):
        style = ttk.Style(self)
        if "clam" in style.theme_names():
            style.theme_use("clam")

        bar = ttk.Frame(self, padding=4)
        bar.pack(fill="x")
        ttk.Label(bar, text="Juego:").pack(side="left")
        self.game_box = ttk.Combobox(bar, state="readonly", width=14)
        self.game_box.pack(side="left", padx=(2, 10))
        self.game_box.bind("<<ComboboxSelected>>", lambda e: self.select_game(self.game_box.get()))
        ttk.Label(bar, text="Personaje:").pack(side="left")
        self.char_box = ttk.Combobox(bar, state="readonly", width=28)
        self.char_box.pack(side="left", padx=(2, 4))
        self.char_box.bind("<<ComboboxSelected>>", lambda e: self.select_character(self.ids[self.char_box.current()]))
        ttk.Button(bar, text="Nuevo…", command=self.new_character).pack(side="left", padx=2)
        ttk.Button(bar, text="Duplicar…", command=self.duplicate_character).pack(side="left", padx=2)
        ttk.Button(bar, text="Borrar", command=self.delete_character).pack(side="left", padx=2)
        ttk.Button(bar, text="Guardar (Ctrl+S)", command=self.save).pack(side="left", padx=(10, 2))
        ttk.Button(bar, text="Abrir el juego", command=self.launch_game).pack(side="left", padx=2)
        # El idioma del nombre del personaje (con varios idiomas en el juego).
        self.lang_picker = LangPicker(bar, self.on_lang)
        self.status = ttk.Label(bar, text="", foreground="#555")
        self.status.pack(side="left", padx=12)
        self.ids = []

        self.tabs = ttk.Notebook(self)
        self.tabs.pack(fill="both", expand=True)
        self.general_tab = ttk.Frame(self.tabs, padding=8)
        self.anims_tab = ttk.Frame(self.tabs, padding=8)
        self.rules_tab = ttk.Frame(self.tabs, padding=8)
        self.phys_tab = ttk.Frame(self.tabs, padding=4)
        self.tabs.add(self.general_tab, text="  General  ")
        self.tabs.add(self.anims_tab, text="  Animaciones  ")
        self.tabs.add(self.rules_tab, text="  Comportamiento  ")
        self.tabs.add(self.phys_tab, text="  Física  ")
        self.tabs.enable_traversal()
        # Que ninguna caja numérica se quede con el foco al cambiar de pestaña.
        self.tabs.bind("<<NotebookTabChanged>>", lambda e: self.tabs.focus_set())
        self._build_general()
        self._build_anims()
        self.rules_scroll = ScrollFrame(self.rules_tab, width=760)
        self.rules_scroll.pack(side="left", fill="y")
        self.physics = PhysicsPanel(self.phys_tab, on_change=self.mark_dirty)
        self.physics.pack(fill="both", expand=True)

    def _build_general(self):
        left = ttk.Frame(self.general_tab)
        left.pack(side="left", fill="y")
        g = ttk.Frame(left)
        g.pack(anchor="w")
        row = 0

        def label(text):
            nonlocal row
            w = ttk.Label(g, text=text, width=22)
            w.grid(row=row, column=0, sticky="w", pady=3)
            return w

        label("Id (nombre del archivo)")
        self.id_label = ttk.Label(g, text="", font=("TkFixedFont", 10))
        self.id_label.grid(row=row, column=1, sticky="w")
        row += 1
        label("Nombre")
        self.name_var = tk.StringVar()
        self.name_var.trace_add("write", lambda *a: self.on_general())
        self.name_entry = ttk.Entry(g, textvariable=self.name_var, width=30)
        self.name_entry.grid(row=row, column=1, sticky="w")
        row += 1
        label("Comportamiento")
        self.behavior_box = ttk.Combobox(g, state="readonly", width=56)
        self.behavior_box.grid(row=row, column=1, sticky="w")
        self.behavior_box.bind("<<ComboboxSelected>>", lambda e: self.on_behavior())
        row += 1
        label("Puede salir en")
        self.views_frame = ttk.Frame(g)
        self.views_frame.grid(row=row, column=1, sticky="w")
        self.view_vars = {}
        row += 1
        label("Sprite")
        self.sprite_box = ttk.Combobox(g, state="readonly", width=30)
        self.sprite_box.grid(row=row, column=1, sticky="w")
        self.sprite_box.bind("<<ComboboxSelected>>", lambda e: self.on_general())
        row += 1
        label("Color de la caja")
        self.color_box = ttk.Combobox(g, state="readonly", width=16, values=list(spritelib.PALETTE))
        self.color_box.grid(row=row, column=1, sticky="w")
        self.color_box.bind("<<ComboboxSelected>>", lambda e: self.on_general())
        row += 1
        ttk.Label(g, text="Caja de colisión: lo que choca con paredes, balas y enemigos (en azul).",
                  foreground="#777").grid(row=row, column=0, columnspan=2, sticky="w", pady=(12, 2))
        row += 1
        self.size_vars = {}
        self.size_sliders = {}
        self.size_labels = {}
        for key, text in (("w", "Ancho"), ("h", "Alto"), ("crouch_h", "Alto agachado")):
            self.size_labels[key] = label(text)
            var = tk.DoubleVar(value=32)
            s = NumberSlider(g, var, 4, 256, 1, length=220, command=lambda: self.on_general())
            s.grid(row=row, column=1, sticky="w")
            self.size_vars[key] = var
            self.size_sliders[key] = s
            row += 1
        ttk.Button(g, text="Ajustar la caja al dibujo", command=self.fit_box).grid(
            row=row, column=1, sticky="w", pady=6)
        row += 1
        # Enemigos en un mundo de salas: ¿vuelve a aparecer al volver a la sala?
        self.respawn_var = tk.BooleanVar(value=True)
        self.respawn_check = ttk.Checkbutton(g, text="Reaparece al volver a la sala (si no: un jefe, que no vuelve)",
                                             variable=self.respawn_var, command=self.on_general)
        self.respawn_check.grid(row=row, column=1, sticky="w")
        row += 1
        # Una luz que lleva encima (core/lighting.lua; se nota en los niveles con iluminación).
        self.light_on = tk.BooleanVar(value=False)
        ttk.Checkbutton(g, text="Lleva una luz (antorcha, ojos que brillan...)", variable=self.light_on,
                        command=self.on_light).grid(row=row, column=1, sticky="w", pady=(8, 0))
        row += 1
        self.light_vars = {}
        for key, text, lo, hi, step in (("radius", "Radio de la luz", 16, 600, 8),
                                        ("intensity", "Intensidad", 0.1, 3, 0.1),
                                        ("flicker", "Parpadeo", 0, 1, 0.05)):
            label(text)
            var = tk.DoubleVar(value=0)
            NumberSlider(g, var, lo, hi, step, length=220, command=self.on_light).grid(row=row, column=1, sticky="w")
            self.light_vars[key] = var
            row += 1
        # Jefes: cinemáticas al aparecer en pantalla y al morir (core/cutscene.lua).
        self.cut_boxes = {}
        for key, text in (("intro", "Cinemática al aparecer"), ("defeat", "Cinemática al morir")):
            lbl = label(text)
            box = ttk.Combobox(g, state="readonly", width=30)
            box.grid(row=row, column=1, sticky="w")
            box.bind("<<ComboboxSelected>>", lambda e: self.on_general())
            self.cut_boxes[key] = (lbl, box)
            row += 1

        # Sombra automática (core/shadow.lua).
        ttk.Label(g, text="Sombra: una elipse en el suelo, bajo los pies (se dibuja sola en el juego).",
                  foreground="#777").grid(row=row, column=0, columnspan=2, sticky="w", pady=(12, 2))
        row += 1
        label("Sombra")
        self.shadow_style_box = ttk.Combobox(g, state="readonly", width=30,
                                             values=list(SHADOW_STYLE_NAMES.values()))
        self.shadow_style_box.grid(row=row, column=1, sticky="w")
        self.shadow_style_box.bind("<<ComboboxSelected>>", lambda e: self.on_shadow())
        row += 1
        label("Tamaño")
        sf = ttk.Frame(g)
        sf.grid(row=row, column=1, sticky="w")
        self.shadow_size_label = ttk.Label(sf, text="", width=30)
        self.shadow_size_label.pack(side="left")
        ttk.Button(sf, text="Calcular automáticamente", command=self.shadow_auto).pack(side="left")
        row += 1
        self.shadow_vars = {}
        self.shadow_sliders = {}
        for key, text, lo, hi, step in SHADOW_FIELDS:
            label(text)
            var = tk.DoubleVar(value=0)
            sl = NumberSlider(g, var, lo, hi, step, length=220, command=lambda: self.on_shadow(manual=True))
            sl.grid(row=row, column=1, sticky="w")
            self.shadow_vars[key] = var
            self.shadow_sliders[key] = sl
            row += 1
        label("Opacidad (transparente)")
        self.shadow_opacity = tk.DoubleVar(value=0.4)
        self.shadow_opacity_slider = NumberSlider(g, self.shadow_opacity, 0.05, 1, 0.05, length=220,
                                                  command=lambda: self.on_shadow())
        self.shadow_opacity_slider.grid(row=row, column=1, sticky="w")
        row += 1
        self.shadow_shrink = tk.BooleanVar(value=True)
        ttk.Checkbutton(g, text="Al saltar se queda en el suelo y se hace más pequeña",
                        variable=self.shadow_shrink, command=self.on_shadow).grid(
            row=row, column=1, sticky="w")

        self.general_preview = tk.Canvas(self.general_tab, background="#20242c", highlightthickness=0)
        self.general_preview.pack(side="left", fill="both", expand=True, padx=(12, 0))

    def _build_anims(self):
        left = ttk.Frame(self.anims_tab)
        left.pack(side="left", fill="y")
        ttk.Label(left, text="Qué animación del sprite se ve en cada pose",
                  font=("TkDefaultFont", 10, "bold")).pack(anchor="w")
        ttk.Label(left, text="Haz clic en una fila para verla a la derecha.", foreground="#777").pack(anchor="w")
        self.anim_rows = ttk.Frame(left)
        self.anim_rows.pack(anchor="w", pady=6)
        self.anim_boxes = {}
        self.anim_preview = tk.Canvas(self.anims_tab, background="#20242c", highlightthickness=0)
        self.anim_preview.pack(side="left", fill="both", expand=True, padx=(12, 0))

    # --- Juego y personaje --------------------------------------------------

    def set_status(self, text, error=False):
        self.status.configure(text=text, foreground="#b00" if error else "#555")

    def update_title(self):
        mark = "*" if self.dirty else ""
        self.title(f"{mark}Editor de personajes — {self.game or ''} / {self.cid or ''}")

    def mark_dirty(self):
        if self.loading:
            return
        self.dirty = True
        self.update_title()

    def confirm_discard(self):
        if not self.dirty:
            return True
        answer = messagebox.askyesnocancel("Cambios sin guardar", "¿Guardar los cambios antes de seguir?")
        if answer is None:
            return False
        if answer:
            self.save()
        return True

    def select_game(self, game, character=None):
        if not self.confirm_discard():
            self.game_box.set(self.game or "")
            return
        spritelib.use_game(game)
        self.game = game
        self.game_box.set(game)
        self.lang_picker.refresh()
        if self.lang_picker.visible:
            self.lang_picker.pack(side="left", padx=(10, 2), before=self.status)
        else:
            self.lang_picker.pack_forget()
        self.behaviors = spritelib.load_behaviors()
        if not self.behaviors:
            messagebox.showerror("Sin comportamientos", f"Falta games/{game}/assets/behaviors.json")
        self.behavior_ids = list(self.behaviors)
        self.behavior_box["values"] = [f"{b.get('label', k)}  [{k}]" for k, b in self.behaviors.items()]
        sprites = spritelib.list_sprites() if spritelib.ANIM_DEFS_DIR.is_dir() else []
        self.sprite_box["values"] = [NO_SPRITE] + sprites
        self.defs, self.cells, self.anchors, self.footprints = {}, {}, {}, {}
        self.dirty = False
        self.refresh_ids()
        if self.ids:
            self.select_character(character if character in self.ids else self.ids[0], force=True)
        self.set_status(f"Juego {game}: {len(self.ids)} personajes")

    def refresh_ids(self):
        self.ids = spritelib.list_characters()
        names = []
        for cid in self.ids:
            c = spritelib.load_character(cid) if cid != self.cid or not self.char else self.char
            kind = "jugador" if c.get("type") == "player" else "enemigo"
            names.append(f"{c.get('name', cid)}  ({kind}: {cid})")
        self.char_box["values"] = names
        if self.cid in self.ids:
            self.char_box.current(self.ids.index(self.cid))

    def on_lang(self):
        """Otro idioma: el nombre en ese idioma."""
        if getattr(self, "char", None):
            self.name_var.set(spritelib.tr(self.char.get("name")) or self.cid)

    def select_character(self, cid, force=False):
        if not force and not self.confirm_discard():
            if self.cid in self.ids:
                self.char_box.current(self.ids.index(self.cid))
            return
        self.cid = cid
        self.char = spritelib.load_character(cid)
        self.char.setdefault("anims", {})
        self.char.setdefault("stats", {})
        self.char.setdefault("size", {"w": 32, "h": 32})
        self.dirty = False
        self.refresh_ids()
        self.load_into_ui()

    def behavior(self):
        return self.behaviors.get(self.char.get("behavior"), {})

    def load_into_ui(self):
        """Vuelca self.char en todos los controles."""
        self.loading = True
        try:
            c, b = self.char, self.behavior()
            self.id_label.configure(text=self.cid)
            self.name_var.set(spritelib.tr(c.get("name")) or self.cid)
            if c.get("behavior") in self.behavior_ids:
                self.behavior_box.current(self.behavior_ids.index(c["behavior"]))
            self.sprite_box.set(c.get("sprite") or NO_SPRITE)
            self.color_box.set(c.get("color", "red"))
            for key, var in self.size_vars.items():
                var.set(c["size"].get(key, c["size"].get("h", 32)))
            self.respawn_var.set(c.get("respawn", True))
            light = c.get("light") or {}
            self.light_on.set(bool(c.get("light")))
            for key, default in (("radius", 150), ("intensity", 0.8), ("flicker", 0)):
                self.light_vars[key].set(light.get(key, default))
            cuts = ["(ninguna)"] + sorted(p.stem for p in (spritelib.GAME_DIR / "src/data/cutscenes").glob("*.json")
                                          if p.name != "index.json")
            for key, (lbl, box) in self.cut_boxes.items():
                box["values"] = cuts
                box.set(c.get(key) or "(ninguna)")
                for w in (lbl, box):
                    w.grid() if c.get("type") == "enemy" else w.grid_remove()
            if c.get("type") == "enemy":
                self.respawn_check.grid()
            else:
                self.respawn_check.grid_remove()
            for w in (self.size_sliders["crouch_h"], self.size_labels["crouch_h"]):
                if c.get("type") == "player":
                    w.grid()
                else:
                    w.grid_remove()
            self.build_views()
            self.load_shadow()
            self.build_anim_rows()
            self.build_rules()
            size = (c["size"].get("w", 32), c["size"].get("h", 32))
            self.physics.load(b, spritelib.load_physics(self.cid), size, c.get("stats"), self.sprite_frame)
            self.tabs.tab(self.rules_tab, text="  Controles  " if c.get("type") == "player" else "  Comportamiento  ")
        finally:
            self.loading = False
        self.update_title()

    def build_views(self):
        for w in self.views_frame.winfo_children():
            w.destroy()
        self.view_vars = {}
        for v in self.behavior().get("views", ["side"]):
            var = tk.BooleanVar(value=v in self.char.get("views", []))
            self.view_vars[v] = var
            ttk.Checkbutton(self.views_frame, text=VIEW_NAMES.get(v, v), variable=var,
                            command=self.on_general).pack(side="left", padx=(0, 10))

    def on_general(self):
        if self.loading or not self.char:
            return
        c = self.char
        c["name"] = spritelib.set_tr(c.get("name"), self.name_var.get().strip() or self.cid)
        sprite = self.sprite_box.get()
        if sprite == NO_SPRITE:
            c.pop("sprite", None)
        else:
            c["sprite"] = sprite
        c["color"] = self.color_box.get()
        for key, (_, box) in self.cut_boxes.items():
            v = box.get()
            if c.get("type") == "enemy" and v and v != "(ninguna)":
                c[key] = v
            else:
                c.pop(key, None)
        if c.get("type") == "enemy" and not self.respawn_var.get():
            c["respawn"] = False
        else:
            c.pop("respawn", None)
        c["views"] = [v for v, var in self.view_vars.items() if var.get()] or list(self.view_vars)[:1]
        for key, var in self.size_vars.items():
            if key == "crouch_h" and c.get("type") != "player":
                continue
            c["size"][key] = int(round(var.get()))
        self.physics.set_size((c["size"]["w"], c["size"]["h"]), c.get("stats"))
        self.load_shadow()  # la sombra automática depende del sprite y de la caja
        self.build_anim_rows()
        self.mark_dirty()

    def on_light(self):
        if self.loading or not self.char:
            return
        if self.light_on.get():
            old = self.char.get("light") or {"color": [255, 220, 170], "offset_x": 0, "offset_y": -20}
            old.update({k: round(v.get(), 2) for k, v in self.light_vars.items()})
            self.char["light"] = old
        else:
            self.char.pop("light", None)
        self.mark_dirty()

    def on_behavior(self):
        if self.loading or not self.char:
            return
        bid = self.behavior_ids[self.behavior_box.current()]
        if bid == self.char.get("behavior"):
            return
        fit_to_behavior(self.char, bid, self.behaviors[bid])
        phys = self.physics.get_data()
        self.load_into_ui()
        # Lo que encaje de la física anterior se conserva.
        keep = {v: phys.get(v, {}) for v in self.behaviors[bid].get("physics", {})}
        self.physics.load(self.behaviors[bid], keep, (self.char["size"]["w"], self.char["size"]["h"]),
                          self.char.get("stats"), self.sprite_frame)
        self.mark_dirty()
        self.set_status(f"Comportamiento: {self.behaviors[bid].get('label', bid)}")

    # --- Sprites ------------------------------------------------------------

    def definition(self, sprite):
        if sprite not in self.defs:
            try:
                self.defs[sprite] = spritelib.load_definition(sprite)
            except Exception:
                self.defs[sprite] = None
        return self.defs[sprite]

    def cell(self, sprite, ref):
        key = (sprite, ref["file"], ref.get("frame", 0))
        if key not in self.cells:
            try:
                self.cells[key] = spritelib.frame_cell(sprite, self.definition(sprite), ref, spritelib.sprite_size())
            except Exception:
                self.cells[key] = None
        return self.cells[key]

    def anchor(self, sprite):
        if sprite not in self.anchors:
            try:
                x, y, _ = spritelib.anchor_for(sprite, self.definition(sprite), spritelib.sprite_size())
            except Exception:
                x, y = spritelib.sprite_size() // 2, spritelib.sprite_size()
            self.anchors[sprite] = (x, y)
        return self.anchors[sprite]

    def sprite_anims(self):
        d = self.definition(self.char.get("sprite")) if self.char and self.char.get("sprite") else None
        return d.get("animations", {}) if d else {}

    def anim_name(self, pose):
        # Como el juego (Anim.resolve): si el dibujo no la tiene, una parecida.
        return spritelib.resolve_anim(self.sprite_anims(), self.char.get("anims", {}), pose) or pose

    def frame_at(self, pose, t):
        """(celda, anchor_x, foot_y) de la pose en el instante t, o None."""
        sprite = self.char.get("sprite") if self.char else None
        a = self.sprite_anims().get(self.anim_name(pose))
        if not sprite or not a or not a.get("frames"):
            return None
        seq = []
        for f in a["frames"]:
            seq += [f] * max(1, int(f.get("hold", 1)))
        i = int(t * a.get("fps", 8))
        i = i % len(seq) if a.get("loop", True) else min(i, len(seq) - 1)
        img = self.cell(sprite, seq[i])
        if img is None:
            return None
        ax, ay = self.anchor(sprite)
        return img, ax, ay

    def sprite_frame(self, pose):
        """Para la simulación de física: la pose animada en este momento."""
        return self.frame_at(pose, self.play_t)

    def fit_box(self):
        """Caja al tamaño de los píxeles opacos del dibujo de reposo."""
        poses = list(self.behavior().get("poses", {}))
        frame = self.frame_at(poses[0] if poses else "idle", 0)
        if not frame:
            self.set_status("Este personaje no tiene sprite (o faltan sus imágenes)", error=True)
            return
        box = frame[0].getchannel("A").getbbox()
        if not box:
            return
        self.size_vars["w"].set(box[2] - box[0])
        self.size_vars["h"].set(frame[2] - box[1])
        self.on_general()

    # --- Sombra -------------------------------------------------------------

    def preview_view(self):
        views = self.char.get("views") or ["side"]
        return views[0]

    def sprite_footprint(self, view):
        sprite = self.char.get("sprite")
        if not sprite:
            return None
        if sprite not in self.footprints:
            self.footprints[sprite] = spritelib.sprite_footprints(sprite)
        f = self.footprints[sprite]
        return f.get(view) if f else None

    def shadow_cfg(self):
        """Sombra en px en la vista de la vista previa (como en el juego)."""
        view = self.preview_view()
        return spritelib.shadow_config(self.char, view, self.sprite_footprint(view))

    def load_shadow(self):
        """Vuelca la sombra del personaje en los controles. En automático, los
        controles enseñan los números calculados."""
        sh = self.char.get("shadow") or {"style": "none"}
        self.shadow_style_box.set(SHADOW_STYLE_NAMES.get(sh.get("style", "none"), SHADOW_STYLE_NAMES["none"]))
        self.shadow_opacity.set(sh.get("opacity", 0.4))
        self.shadow_shrink.set(sh.get("shrink_in_air", True))
        auto = sh.get("size", "auto") == "auto"
        cfg = spritelib.shadow_config({**self.char, "shadow": {**sh, "style": "alpha"}},
                                      self.preview_view(), self.sprite_footprint(self.preview_view()))
        box_w = max(1, self.char["size"].get("w", 32))
        values = {"width": cfg["w"] / box_w, "height": cfg["h"], "offset_x": cfg["ox"], "offset_y": cfg["oy"]}
        self.shadow_loading = True
        try:
            for key, var in self.shadow_vars.items():
                var.set(round(values[key], 2))
        finally:
            self.shadow_loading = False
        self.shadow_size_label.configure(
            text=(f"automático: {round(cfg['w'])}×{cfg['h']} px" if auto else "a mano (los números de abajo)"))

    def on_shadow(self, manual=False):
        if self.loading or getattr(self, "shadow_loading", False) or not self.char:
            return
        names = {v: k for k, v in SHADOW_STYLE_NAMES.items()}
        old = self.char.get("shadow") or spritelib.default_shadow()
        sh = {"style": names.get(self.shadow_style_box.get(), "none"),
              "size": "manual" if manual else old.get("size", "auto"),
              "opacity": round(self.shadow_opacity.get(), 2),
              "shrink_in_air": bool(self.shadow_shrink.get())}
        if sh["size"] == "manual":
            for key, var in self.shadow_vars.items():
                sh[key] = round(var.get(), 2)
        self.char["shadow"] = sh
        if manual and old.get("size", "auto") == "auto":
            self.set_status("Sombra a mano. «Calcular automáticamente» vuelve al tamaño automático.")
        self.load_shadow()
        self.mark_dirty()

    def shadow_auto(self):
        if not self.char:
            return
        sh = dict(self.char.get("shadow") or spritelib.default_shadow())
        if sh.get("style", "none") == "none":
            sh["style"] = "alpha"
        for key, *_ in SHADOW_FIELDS:
            sh.pop(key, None)
        sh["size"] = "auto"
        self.char["shadow"] = sh
        self.load_shadow()
        self.mark_dirty()

    def draw_shadow(self, canvas, cx, floor, zoom):
        cfg = self.shadow_cfg()
        if not cfg:
            return
        img = spritelib.shadow_image(cfg)
        big = img.resize((max(1, int(img.width * zoom)), max(1, int(img.height * zoom))), Image.NEAREST)
        photo = ImageTk.PhotoImage(big)
        self.canvas_imgs[canvas].append(photo)
        canvas.create_image(cx + cfg["ox"] * zoom - big.width / 2, floor + cfg["oy"] * zoom - big.height / 2,
                            image=photo, anchor="nw")

    # --- Animaciones --------------------------------------------------------

    def build_anim_rows(self):
        for w in self.anim_rows.winfo_children():
            w.destroy()
        self.anim_boxes = {}
        poses = self.behavior().get("poses", {})
        names = list(self.sprite_anims())
        for row, (pose, text) in enumerate(poses.items()):
            lbl = ttk.Label(self.anim_rows, text=f"{text}  [{pose}]", width=28)
            lbl.grid(row=row, column=0, sticky="w", pady=2)
            box = ttk.Combobox(self.anim_rows, state="readonly", width=22, values=[SAME_NAME] + names)
            box.grid(row=row, column=1, sticky="w")
            box.set(self.char.get("anims", {}).get(pose, SAME_NAME))
            box.bind("<<ComboboxSelected>>", lambda e, p=pose: self.on_anim(p))
            missing = names and self.anim_name(pose) not in names
            ttk.Label(self.anim_rows, text="⚠ el sprite no la tiene" if missing else "",
                      foreground="#b00").grid(row=row, column=2, sticky="w", padx=6)
            for w in (lbl, box):
                w.bind("<Button-1>", lambda e, p=pose: self.show_pose(p), add="+")
            self.anim_boxes[pose] = box
        if not self.char.get("sprite"):
            ttk.Label(self.anim_rows, text="Sin sprite: el juego dibuja una caja de color.",
                      foreground="#777").grid(row=len(poses), column=0, columnspan=3, sticky="w", pady=8)
        if self.preview_pose not in poses:
            self.preview_pose = next(iter(poses), None)

    def on_anim(self, pose):
        value = self.anim_boxes[pose].get()
        if value == SAME_NAME:
            self.char["anims"].pop(pose, None)
        else:
            self.char["anims"][pose] = value
        self.show_pose(pose)
        self.build_anim_rows()
        self.mark_dirty()

    def show_pose(self, pose):
        self.preview_pose = pose
        self.play_t = 0.0

    # --- Controles / comportamiento ----------------------------------------

    def build_rules(self):
        root = self.rules_scroll.inner
        for w in root.winfo_children():
            w.destroy()
        c, b = self.char, self.behavior()
        self.stat_vars = {}
        g = ttk.Frame(root)
        g.pack(anchor="w", fill="x")
        row = 0
        if c.get("type") == "player":
            ttk.Label(g, text="Qué puede hacer", font=("TkDefaultFont", 10, "bold")).grid(
                row=row, column=0, sticky="w")
            row += 1
            cf = ttk.Frame(g)
            cf.grid(row=row, column=0, columnspan=3, sticky="w", pady=(2, 10))
            self.control_vars = {}
            for key, text in b.get("controls", {}).items():
                var = tk.BooleanVar(value=c.get("controls", {}).get(key, True))
                self.control_vars[key] = var
                ttk.Checkbutton(cf, text=text, variable=var, command=self.on_rules).pack(side="left", padx=(0, 12))
            row += 1
            ttk.Label(g, text="Vidas al empezar, según la dificultad", font=("TkDefaultFont", 10, "bold")).grid(
                row=row, column=0, columnspan=3, sticky="w")
            row += 1
            lf = b.get("lives", {"min": 1, "max": 99, "step": 1})
            self.lives_vars = {}
            for key, text in DIFFICULTIES:
                ttk.Label(g, text=text, width=24).grid(row=row, column=0, sticky="w")
                var = tk.DoubleVar(value=c.get("lives", {}).get(key, lf.get("default", 3)))
                self.lives_vars[key] = var
                NumberSlider(g, var, lf["min"], lf["max"], lf["step"], length=220,
                             command=self.on_rules).grid(row=row, column=1, sticky="w")
                row += 1
            ttk.Label(g, text="Otros números", font=("TkDefaultFont", 10, "bold")).grid(
                row=row, column=0, sticky="w", pady=(10, 0))
            row += 1
        else:
            ttk.Label(g, text=b.get("label", c.get("behavior", "")), font=("TkDefaultFont", 10, "bold")).grid(
                row=row, column=0, columnspan=3, sticky="w", pady=(0, 6))
            row += 1
        for key, f in b.get("stats", {}).items():
            ttk.Label(g, text=f.get("label", key), width=24).grid(row=row * 2, column=0, sticky="w")
            if "choices" in f:
                # Elegir de una lista ("choices": {valor: texto}): se guarda el valor.
                labels = f["choices"]
                current = c.get("stats", {}).get(key, f["default"])
                var = tk.StringVar(value=labels.get(current, current))
                self.stat_vars[key] = (var, f)
                cb = ttk.Combobox(g, textvariable=var, values=list(labels.values()), state="readonly", width=26)
                cb.bind("<<ComboboxSelected>>", lambda _e: self.on_rules())
                cb.grid(row=row * 2, column=1, sticky="w")
            else:
                var = tk.DoubleVar(value=c.get("stats", {}).get(key, f["default"]))
                self.stat_vars[key] = (var, f)
                NumberSlider(g, var, f["min"], f["max"], f["step"], length=220,
                             command=self.on_rules).grid(row=row * 2, column=1, sticky="w")
            ttk.Label(g, text=f.get("unit", ""), width=7).grid(row=row * 2, column=2, sticky="w")
            ttk.Label(g, text=f.get("help", ""), foreground="#777", wraplength=420).grid(
                row=row * 2 + 1, column=0, columnspan=3, sticky="w", pady=(0, 4))
            row += 1
        ttk.Label(root, text="La dificultad multiplica algunos de estos números (core/kit/game/difficulty.lua).",
                  foreground="#777").pack(anchor="w", pady=8)
        if c.get("type") == "enemy":
            self.build_phases(root, b)

    # --- Fases (jefes): cambios de stats al bajar la vida (Enemy.check_phases) ---

    def build_phases(self, root, b):
        c = self.char
        stats = b.get("stats", {})
        box = ttk.Frame(root)
        box.pack(anchor="w", fill="x", pady=(6, 0))
        ttk.Label(box, text="Fases (jefes)", font=("TkDefaultFont", 10, "bold")).pack(anchor="w")
        ttk.Label(box, text="Cuando le quede poca vida, cambia algunos de los números de arriba: otro patrón de "
                            "disparo, más rápido... Cada fase se aplica una vez, de más vida a menos.",
                  foreground="#777", wraplength=520).pack(anchor="w", pady=(0, 4))
        for i, ph in enumerate(c.get("phases", [])):
            f = ttk.LabelFrame(box, text=f"Fase {i + 1}", padding=6)
            f.pack(anchor="w", fill="x", pady=3)
            top = ttk.Frame(f)
            top.pack(anchor="w", fill="x")
            ttk.Label(top, text="Cuando le quede (% de vida)", width=26).pack(side="left")
            at = tk.DoubleVar(value=round(ph.get("at", 0.5) * 100))
            NumberSlider(top, at, 1, 99, 1, length=160,
                         command=lambda i=i, v=at: self.set_phase_at(i, v.get() / 100)).pack(side="left")
            ttk.Button(top, text="Quitar fase", command=lambda i=i: self.remove_phase(i)).pack(side="left", padx=8)
            for key, value in list(ph.get("stats", {}).items()):
                r = ttk.Frame(f)
                r.pack(anchor="w", fill="x", pady=1)
                names = {k: fs.get("label", k) for k, fs in stats.items()}
                kv = tk.StringVar(value=names.get(key, key))
                kb = ttk.Combobox(r, state="readonly", textvariable=kv, values=list(names.values()), width=26)
                kb.pack(side="left")
                kb.bind("<<ComboboxSelected>>", lambda _e, i=i, old=key, v=kv, n=names: self.set_phase_key(
                    i, old, next(k for k, t in n.items() if t == v.get())))
                fs = stats.get(key, {})
                if "choices" in fs:
                    vv = tk.StringVar(value=fs["choices"].get(value, value))
                    vb = ttk.Combobox(r, state="readonly", textvariable=vv, values=list(fs["choices"].values()), width=20)
                    vb.pack(side="left", padx=4)
                    vb.bind("<<ComboboxSelected>>", lambda _e, i=i, k=key, v=vv, ch=fs["choices"]: self.set_phase_value(
                        i, k, next(c2 for c2, t in ch.items() if t == v.get())))
                elif fs:
                    nv = tk.DoubleVar(value=value)
                    NumberSlider(r, nv, fs["min"], fs["max"], fs["step"], length=160,
                                 command=lambda i=i, k=key, v=nv, s=fs: self.set_phase_value(
                                     i, k, int(round(v.get())) if s["step"] >= 1 else round(v.get(), 3))).pack(
                        side="left", padx=4)
                ttk.Button(r, text="−", width=3, command=lambda i=i, k=key: self.remove_phase_change(i, k)).pack(
                    side="left")
            ttk.Button(f, text="Añadir un cambio", command=lambda i=i: self.add_phase_change(i)).pack(anchor="w", pady=2)
        ttk.Button(box, text="Añadir fase", command=self.add_phase).pack(anchor="w", pady=4)

    def _phases_changed(self, rebuild=True):
        """Ordena las fases de más vida a menos (el orden en que las aplica el juego) y redibuja."""
        ph = self.char.get("phases", [])
        before = [id(p) for p in ph]
        ph.sort(key=lambda p: -p.get("at", 0))
        if not ph:
            self.char.pop("phases", None)
        self.mark_dirty()
        # Si el orden ha cambiado, los controles de cada "Fase n" ya no son los
        # suyos: hay que redibujar aunque solo se haya movido un deslizador.
        if rebuild or [id(p) for p in ph] != before:
            self.build_rules()

    def add_phase(self):
        ph = self.char.setdefault("phases", [])
        last = min((p.get("at", 1) for p in ph), default=1)
        ph.append({"at": round(max(0.05, last - 0.33), 2), "stats": {}})
        self._phases_changed()

    def remove_phase(self, i):
        del self.char["phases"][i]
        self._phases_changed()

    def set_phase_at(self, i, at):
        if self.loading:
            return
        self.char["phases"][i]["at"] = round(at, 2)
        self._phases_changed(rebuild=False)

    def add_phase_change(self, i):
        stats = self.behavior().get("stats", {})
        ph = self.char["phases"][i].setdefault("stats", {})
        key = next((k for k in stats if k not in ph), None)
        if key is None:
            return
        ph[key] = self.char.get("stats", {}).get(key, stats[key]["default"])
        self._phases_changed()

    def set_phase_key(self, i, old, new):
        ph = self.char["phases"][i]["stats"]
        if new == old or new in ph:
            self.build_rules()
            return
        del ph[old]
        stats = self.behavior().get("stats", {})
        ph[new] = self.char.get("stats", {}).get(new, stats.get(new, {}).get("default"))
        self._phases_changed()

    def set_phase_value(self, i, key, value):
        if self.loading:
            return
        self.char["phases"][i]["stats"][key] = value
        self._phases_changed(rebuild=False)

    def remove_phase_change(self, i, key):
        self.char["phases"][i]["stats"].pop(key, None)
        self._phases_changed()

    def on_rules(self):
        if self.loading or not self.char:
            return
        c = self.char
        for key, (var, f) in self.stat_vars.items():
            v = var.get()
            if "choices" in f:
                by_label = {text: value for value, text in f["choices"].items()}
                c["stats"][key] = by_label.get(v, v)
            else:
                c["stats"][key] = int(round(v)) if f["step"] >= 1 else round(v, 3)
        if c.get("type") == "player":
            c["controls"] = {k: bool(v.get()) for k, v in self.control_vars.items()}
            c["lives"] = {k: int(round(v.get())) for k, v in self.lives_vars.items()}
        self.physics.set_size((c["size"]["w"], c["size"]["h"]), c.get("stats"))
        self.mark_dirty()

    # --- Vista previa -------------------------------------------------------

    def draw_character(self, canvas, pose, label):
        canvas.delete("all")
        imgs = self.canvas_imgs[canvas] = []
        cw, ch = canvas.winfo_width(), canvas.winfo_height()
        if cw < 50 or not self.char:
            return
        w, h = self.char["size"].get("w", 32), self.char["size"].get("h", 32)
        cell = spritelib.sprite_size()
        frame = self.frame_at(pose, self.play_t) if pose else None
        span = max(cell if frame else max(w, h) * 1.6, 1)
        zoom = max(0.25, min((cw - 40) / span, (ch - 80) / span, 4))
        floor = ch - 50
        cx = cw / 2
        bg = checkerboard(cw, ch)
        photo_bg = ImageTk.PhotoImage(bg)
        imgs.append(photo_bg)
        canvas.create_image(0, 0, image=photo_bg, anchor="nw")
        canvas.create_line(0, floor, cw, floor, fill="#9a7b4f", width=2)
        self.draw_shadow(canvas, cx, floor, zoom)
        if frame:
            img, ax, ay = frame
            big = img.resize((max(1, int(img.width * zoom)), max(1, int(img.height * zoom))), Image.NEAREST)
            photo = ImageTk.PhotoImage(big)
            imgs.append(photo)
            canvas.create_image(cx - ax * zoom, floor - ay * zoom, image=photo, anchor="nw")
        else:
            rgb = spritelib.character_color(self.char)
            canvas.create_rectangle(cx - w * zoom / 2, floor - h * zoom, cx + w * zoom / 2, floor,
                                    fill="#%02x%02x%02x" % rgb, outline="")
        canvas.create_rectangle(cx - w * zoom / 2, floor - h * zoom, cx + w * zoom / 2, floor,
                                outline="#50dcff", width=2)
        if self.char.get("type") == "player" and "crouch_h" in self.char["size"]:
            hc = self.char["size"]["crouch_h"]
            canvas.create_line(cx - w * zoom / 2, floor - hc * zoom, cx + w * zoom / 2, floor - hc * zoom,
                               fill="#50dcff", dash=(4, 3))
        canvas.create_text(12, 12, anchor="nw", fill="#fff", font=("TkDefaultFont", 11, "bold"), text=label)
        canvas.create_text(12, ch - 22, anchor="nw", fill="#ccc",
                           text=f"caja {w}×{h} px" + ("" if frame else " · sin sprite: caja de color"))

    def tick(self):
        now = time.perf_counter()
        dt = min(now - self.last_tick, 0.1)
        self.last_tick = now
        self.play_t += dt
        try:
            tab = self.tabs.index("current")
            if self.char:
                if tab == 0:
                    poses = list(self.behavior().get("poses", {}))
                    first = poses[0] if poses else None
                    self.draw_character(self.general_preview, first, spritelib.tr(self.char.get("name")) or "")
                elif tab == 1 and self.preview_pose:
                    text = self.behavior().get("poses", {}).get(self.preview_pose, self.preview_pose)
                    self.draw_character(self.anim_preview, self.preview_pose,
                                        f"{text}  →  {self.anim_name(self.preview_pose)}")
                elif tab == 3:
                    self.physics.tick(dt)
        except tk.TclError:
            pass
        self.after(33, self.tick)

    # --- Guardar, crear, borrar --------------------------------------------

    def save(self):
        if not self.char:
            return False
        try:
            spritelib.save_character(self.cid, self.char)
            spritelib.save_physics(self.cid, self.physics.get_data())
        except Exception as e:
            messagebox.showerror("No se pudo guardar", str(e))
            return False
        self.dirty = False
        self.update_title()
        self.refresh_ids()
        self.set_status(f"Guardado data/characters/{self.cid}.json y data/physics/{self.cid}.json")
        return True

    def ask_id(self, title, initial=""):
        cid = simpledialog.askstring(title, "Id del personaje (a-z, 0-9 y _):", initialvalue=initial, parent=self)
        if not cid:
            return None
        cid = cid.strip()
        if not spritelib.NAME_RE.match(cid):
            messagebox.showerror("Id no válido", "Usa solo minúsculas, números y _.")
            return None
        if cid in spritelib.list_characters():
            messagebox.showerror("Ya existe", f"Ya hay un personaje '{cid}'.")
            return None
        return cid

    def create(self, cid, behavior_id, base=None, physics=None):
        """Crea (y guarda) un personaje nuevo, vacío o copia de `base`."""
        if base is not None:
            c = copy.deepcopy(base)
        else:
            c = new_character(cid, behavior_id, self.behaviors[behavior_id])
        spritelib.save_character(cid, c)
        b = self.behaviors[c["behavior"]]
        phys = physics if physics is not None else {
            v: {k: f["default"] for k, f in fs.items()} for v, fs in b.get("physics", {}).items()}
        spritelib.save_physics(cid, phys)
        self.cid = cid
        self.refresh_ids()
        self.select_character(cid, force=True)

    def new_character(self):
        if not self.game or not self.confirm_discard():
            return
        cid = self.ask_id("Nuevo personaje")
        if not cid:
            return
        win = tk.Toplevel(self)
        win.title("¿Qué es?")
        win.transient(self)
        ttk.Label(win, text="Elige su comportamiento:", padding=8).pack(anchor="w")
        choice = tk.StringVar(value=self.behavior_ids[0] if self.behavior_ids else "")
        for bid, b in self.behaviors.items():
            ttk.Radiobutton(win, text=b.get("label", bid), value=bid, variable=choice).pack(anchor="w", padx=12)

        def ok():
            win.destroy()
            self.create(cid, choice.get())
            self.set_status(f"Creado {cid}: elige su sprite y ajusta sus números")

        ttk.Button(win, text="Crear", command=ok).pack(pady=8)
        win.grab_set()

    def duplicate_character(self):
        if not self.char or not self.confirm_discard():
            return
        cid = self.ask_id("Duplicar personaje", f"{self.cid}_2")
        if not cid:
            return
        base = copy.deepcopy(self.char)
        base["name"] = f"{base.get('name', self.cid)} (copia)"
        self.create(cid, base["behavior"], base=base, physics=self.physics.get_data())
        self.set_status(f"Creado {cid} a partir de {base['name']}")

    def delete_character(self):
        if not self.char:
            return
        if not messagebox.askyesno("Borrar personaje",
                                   f"¿Borrar '{self.char.get('name', self.cid)}' ({self.cid})?\n"
                                   "Los niveles que lo usen dejarán de mostrarlo."):
            return
        spritelib.delete_character(self.cid)
        self.dirty = False
        self.cid, self.char = None, None
        self.refresh_ids()
        if self.ids:
            self.select_character(self.ids[0], force=True)

    def launch_game(self):
        if self.dirty and messagebox.askyesno("Cambios sin guardar", "¿Guardar antes de abrir el juego?"):
            self.save()
        subprocess.Popen([str(spritelib.ROOT / "tools/dev.sh"), self.game])
        self.set_status("Juego abierto: los cambios se ven al guardar")

    def on_close(self):
        if self.confirm_discard():
            self.destroy()


def main():
    parser = argparse.ArgumentParser(description="Editor de personajes (jugadores y enemigos).")
    parser.add_argument("--game", help="carpeta dentro de games/")
    parser.add_argument("--character", help="personaje a abrir (su id)")
    args = parser.parse_args()
    if not spritelib.list_games():
        sys.exit("No hay juegos en games/.")
    app = CharacterEditor(args.game, args.character)
    app.mainloop()


if __name__ == "__main__":
    main()
