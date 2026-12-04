#!/usr/bin/env python3
"""Editor de animaciones: los dibujos animados ("sprites") que usan los
personajes. Qué hace cada personaje (vidas, IA, física...) se edita en
tools/character-editor.py.

  - lista de animaciones del sprite (añadir, renombrar, duplicar, borrar),
    con sus fps y si hacen bucle
  - vista previa animada con fondo de cuadros, línea de suelo, punto de
    anclaje, caja de colisión de referencia, papel cebolla y volteo
  - línea de tiempo con los fotogramas: seleccionar, mover, alargar (hold),
    duplicar y borrar
  - explorador de imágenes de la carpeta del sprite: PNG sueltos, GIF,
    APNG y WebP animados; también importar archivos de cualquier sitio

Guarda en games/<juego>/assets/anims/<sprite>.json y empaqueta con
el botón "Empaquetar" (lo mismo que tools/pack-sprites.py).

Uso:
  tools/anim-editor.py [--game game_poc] [--sprite shaia]

Dependencias: scripts/install-deps.sh anim-editor
Documentación: docs/tecnica/sprites-y-animacion.md y docs/tecnica/herramientas.md
"""

import argparse
import copy
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import tkinter as tk
    from tkinter import filedialog, messagebox, simpledialog, ttk
    from PIL import Image, ImageDraw, ImageTk
    import spritelib
    from tkwidgets import NumberSlider
except ImportError as e:  # pragma: no cover - mensaje para el usuario
    sys.exit(f"Falta una dependencia ({e}). Ejecuta: scripts/install-deps.sh anim-editor")


# --- Utilidades de imagen ------------------------------------------------------

def checkerboard(size, square=16):
    img = Image.new("RGBA", (size, size), (70, 70, 80, 255))
    d = ImageDraw.Draw(img)
    for y in range(0, size, square):
        for x in range(0, size, square):
            if (x // square + y // square) % 2:
                d.rectangle([x, y, x + square - 1, y + square - 1], fill=(85, 85, 98, 255))
    return img


def fit_thumbnail(img, size):
    """Recorta al contenido visible y lo encaja en un cuadrado de `size`."""
    box = img.getchannel("A").getbbox()
    if box:
        img = img.crop(box)
    scale = min(size / max(img.width, 1), size / max(img.height, 1), 4)
    w, h = max(1, int(img.width * scale)), max(1, int(img.height * scale))
    img = img.resize((w, h), Image.NEAREST)
    out = checkerboard(size, 8)
    out.alpha_composite(img, ((size - w) // 2, (size - h) // 2))
    return out


def error_tile(size, text="?"):
    img = Image.new("RGBA", (size, size), (120, 30, 30, 255))
    d = ImageDraw.Draw(img)
    d.line([0, 0, size, size], fill=(255, 120, 120, 255), width=3)
    d.line([0, size, size, 0], fill=(255, 120, 120, 255), width=3)
    d.text((4, 4), text, fill=(255, 255, 255, 255))
    return img


def natural_key(s):
    return [int(p) if p.isdigit() else p.lower() for p in re.split(r"(\d+)", s)]


# --- Aplicación ----------------------------------------------------------------

class AnimEditor(tk.Tk):
    def __init__(self, game=None, sprite=None):
        super().__init__()
        self.title("Editor de animaciones")
        self.geometry("1500x900")
        self.minsize(1100, 700)

        self.game = None
        self.char = None
        self.defn = None
        self.cell = 256
        self.dirty = False

        self.cells = {}        # (file, frame) -> imagen de celda (RGBA)
        self.thumbs = {}       # (file, frame, size) -> imagen pequeña
        self.tk_images = []    # referencias para que Tk no las libere

        self.anim_name = None
        self.sel_frame = 0
        self.playing = True
        self.play_t = 0.0
        self.last_tick = time.perf_counter()

        self._build_ui()
        self._bind_keys()

        games = spritelib.list_games()
        self.game_box["values"] = games
        if games:
            self.select_game(game if game in games else games[0], sprite)
        self.after(16, self.tick)
        self.protocol("WM_DELETE_WINDOW", self.on_close)

    # --- Construcción de la interfaz ----------------------------------------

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
        ttk.Label(bar, text="Sprite:").pack(side="left")
        self.char_box = ttk.Combobox(bar, state="readonly", width=16)
        self.char_box.pack(side="left", padx=(2, 4))
        self.char_box.bind("<<ComboboxSelected>>", lambda e: self.select_sprite(self.char_box.get()))
        ttk.Button(bar, text="Nuevo sprite…", command=self.new_sprite).pack(side="left", padx=4)
        ttk.Button(bar, text="Guardar (Ctrl+S)", command=self.save).pack(side="left", padx=4)
        ttk.Button(bar, text="Empaquetar sprites", command=self.pack).pack(side="left", padx=4)
        ttk.Button(bar, text="Abrir el juego", command=self.launch_game).pack(side="left", padx=4)
        self.status = ttk.Label(bar, text="", foreground="#555")
        self.status.pack(side="left", padx=12)

        self.anim_tab = ttk.Frame(self)
        self.anim_tab.pack(fill="both", expand=True)
        self._build_anim_tab()

    def _build_anim_tab(self):
        root = self.anim_tab
        root.columnconfigure(1, weight=1)
        root.rowconfigure(0, weight=1)

        # Izquierda: animaciones y sus propiedades.
        left = ttk.Frame(root, padding=6)
        left.grid(row=0, column=0, sticky="ns")
        ttk.Label(left, text="Animaciones", font=("TkDefaultFont", 10, "bold")).pack(anchor="w")
        self.anim_list = tk.Listbox(left, height=9, exportselection=False, width=24)
        self.anim_list.pack(fill="y", expand=False)
        self.anim_list.bind("<<ListboxSelect>>", self.on_anim_select)
        row = ttk.Frame(left)
        row.pack(fill="x", pady=4)
        for text, cmd in (("+", self.add_anim), ("Renombrar", self.rename_anim),
                          ("Duplicar", self.duplicate_anim), ("Borrar", self.delete_anim)):
            ttk.Button(row, text=text, command=cmd, width=10 if text != "+" else 3).pack(side="left", padx=1)

        props = ttk.LabelFrame(left, text="Propiedades", padding=4)
        props.pack(fill="x", pady=4)
        ttk.Label(props, text="Fotogramas por segundo (fps)").pack(anchor="w")
        self.fps_var = tk.DoubleVar(value=10)
        self.fps_scale = NumberSlider(props, self.fps_var, 1, 60, 1, length=130, command=self.on_fps)
        self.fps_scale.pack(fill="x")
        self.loop_var = tk.BooleanVar(value=True)
        ttk.Checkbutton(props, text="En bucle", variable=self.loop_var, command=self.on_loop).pack(anchor="w")
        self.anim_info = ttk.Label(props, text="", justify="left", wraplength=190)
        self.anim_info.pack(anchor="w", pady=(6, 0))

        anchor = ttk.LabelFrame(left, text="Anclaje (centro del cuerpo y pies)", padding=4)
        anchor.pack(fill="x", pady=4)
        self.anchor_label = ttk.Label(anchor, text="", justify="left")
        self.anchor_label.pack(anchor="w")
        self.anchor_edit = tk.BooleanVar(value=False)
        ttk.Checkbutton(anchor, text="Fijar con un clic en la vista previa",
                        variable=self.anchor_edit).pack(anchor="w")
        ttk.Button(anchor, text="Volver al automático", command=self.auto_anchor).pack(anchor="w", pady=2)

        box = ttk.LabelFrame(left, text="Caja de colisión", padding=4)
        box.pack(fill="x", pady=4)
        self.box_w = tk.IntVar(value=40)
        self.box_h = tk.IntVar(value=112)
        for label, var in (("Ancho", self.box_w), ("Alto", self.box_h)):
            r = ttk.Frame(box)
            r.pack(fill="x")
            ttk.Label(r, text=label, width=7).pack(side="left")
            ttk.Spinbox(r, from_=1, to=512, textvariable=var, width=6,
                        command=self.on_box_change).pack(side="left")
        # Con la casilla, es la caja del DIBUJO en el juego ("box"), la use el
        # personaje que la use; sin ella, solo una referencia y vale la del personaje.
        self.box_game = tk.BooleanVar(value=False)
        ttk.Checkbutton(box, text="Usarla en el juego", variable=self.box_game,
                        command=self.on_box_change).pack(anchor="w")
        ttk.Label(box, text="(si no, la del personaje)", foreground="#777").pack(anchor="w")

        # Centro: vista previa y línea de tiempo.
        center = ttk.Frame(root, padding=6)
        center.grid(row=0, column=1, sticky="nsew")
        controls = ttk.Frame(center)
        controls.pack(fill="x")
        self.play_btn = ttk.Button(controls, text="Pausa", width=10, command=self.toggle_play)
        self.play_btn.pack(side="left")
        ttk.Button(controls, text="◀", width=3, command=lambda: self.step(-1)).pack(side="left", padx=2)
        ttk.Button(controls, text="▶", width=3, command=lambda: self.step(1)).pack(side="left", padx=2)
        ttk.Label(controls, text="  Zoom").pack(side="left")
        self.zoom_var = tk.DoubleVar(value=2)
        NumberSlider(controls, self.zoom_var, 0.5, 4, 0.5, length=100).pack(side="left")
        self.flip_var = tk.BooleanVar(value=False)
        self.onion_var = tk.BooleanVar(value=False)
        self.box_var = tk.BooleanVar(value=True)
        self.guides_var = tk.BooleanVar(value=True)
        for text, var in (("Voltear", self.flip_var), ("Papel cebolla", self.onion_var),
                          ("Caja", self.box_var), ("Guías", self.guides_var)):
            ttk.Checkbutton(controls, text=text, variable=var).pack(side="left", padx=4)

        self.preview = tk.Canvas(center, background="#2b2b33", highlightthickness=0)
        self.preview.pack(fill="both", expand=True, pady=6)
        self.preview.bind("<Button-1>", self.on_preview_click)

        tl_bar = ttk.Frame(center)
        tl_bar.pack(fill="x")
        ttk.Label(tl_bar, text="Fotogramas:").pack(side="left")
        for text, cmd in (("◀ Mover", lambda: self.move_frame(-1)), ("Mover ▶", lambda: self.move_frame(1)),
                          ("Hold −", lambda: self.change_hold(-1)), ("Hold +", lambda: self.change_hold(1)),
                          ("Duplicar", self.duplicate_frame), ("Borrar", self.delete_frame)):
            ttk.Button(tl_bar, text=text, command=cmd).pack(side="left", padx=2)
        self.frame_label = ttk.Label(tl_bar, text="")
        self.frame_label.pack(side="left", padx=10)

        tl_frame = ttk.Frame(center)
        tl_frame.pack(fill="x")
        self.timeline = tk.Canvas(tl_frame, height=104, background="#1e1e24", highlightthickness=0)
        self.timeline.pack(fill="x", expand=True)
        tl_scroll = ttk.Scrollbar(tl_frame, orient="horizontal", command=self.timeline.xview)
        tl_scroll.pack(fill="x")
        self.timeline.configure(xscrollcommand=tl_scroll.set)
        self.timeline.bind("<Button-1>", self.on_timeline_click)

        # Derecha: explorador de imágenes.
        right = ttk.Frame(root, padding=6, width=340)
        right.grid(row=0, column=2, sticky="ns")
        ttk.Label(right, text="Imágenes del personaje", font=("TkDefaultFont", 10, "bold")).pack(anchor="w")
        self.source_label = ttk.Label(right, text="", wraplength=320, foreground="#555")
        self.source_label.pack(anchor="w")
        srow = ttk.Frame(right)
        srow.pack(fill="x", pady=2)
        ttk.Button(srow, text="Cambiar carpeta…", command=self.change_source).pack(side="left")
        ttk.Button(srow, text="Importar archivos…", command=self.import_files).pack(side="left", padx=4)
        frow = ttk.Frame(right)
        frow.pack(fill="x", pady=2)
        ttk.Label(frow, text="Filtro:").pack(side="left")
        self.filter_var = tk.StringVar()
        self.filter_var.trace_add("write", lambda *a: self.refresh_files())
        ttk.Entry(frow, textvariable=self.filter_var).pack(side="left", fill="x", expand=True)
        lf = ttk.Frame(right)
        lf.pack(fill="both", expand=True)
        self.file_list = tk.Listbox(lf, selectmode="extended", exportselection=False, width=38, height=14)
        self.file_list.pack(side="left", fill="both", expand=True)
        fs = ttk.Scrollbar(lf, command=self.file_list.yview)
        fs.pack(side="left", fill="y")
        self.file_list.configure(yscrollcommand=fs.set)
        self.file_list.bind("<<ListboxSelect>>", self.on_file_select)
        self.file_list.bind("<Double-Button-1>", lambda e: self.add_selected_files())
        self.file_thumb = tk.Label(right, background="#2b2b33", width=20, height=8)
        self.file_thumb.pack(pady=4)
        self.file_info = ttk.Label(right, text="", justify="left")
        self.file_info.pack(anchor="w")
        rrow = ttk.Frame(right)
        rrow.pack(fill="x", pady=2)
        ttk.Label(rrow, text="Fotogramas del archivo: de").pack(side="left")
        self.range_from = tk.IntVar(value=0)
        self.range_to = tk.IntVar(value=0)
        ttk.Spinbox(rrow, from_=0, to=9999, textvariable=self.range_from, width=5).pack(side="left")
        ttk.Label(rrow, text="a").pack(side="left")
        ttk.Spinbox(rrow, from_=0, to=9999, textvariable=self.range_to, width=5).pack(side="left")
        ttk.Button(right, text="Añadir a la animación  (doble clic)",
                   command=self.add_selected_files).pack(fill="x", pady=4)
        ttk.Label(right, text="Los GIF/APNG respetan sus tiempos: un fotograma\n"
                              "largo se convierte en 'hold' según los fps.",
                  foreground="#777").pack(anchor="w")

    def _bind_keys(self):
        self.bind("<Control-s>", lambda e: self.save())
        self.bind("<space>", lambda e: self._key(self.toggle_play))
        self.bind("<Left>", lambda e: self._key(lambda: self.step(-1)))
        self.bind("<Right>", lambda e: self._key(lambda: self.step(1)))
        self.bind("<Delete>", lambda e: self._key(self.delete_frame))

    def _key(self, fn):
        # No robar las teclas cuando se escribe en un campo de texto.
        if isinstance(self.focus_get(), (tk.Entry, ttk.Entry, ttk.Spinbox, ttk.Combobox)):
            return
        fn()

    # --- Carga de juego y personaje ------------------------------------------

    def set_status(self, text, error=False):
        self.status.configure(text=text, foreground="#b00" if error else "#555")

    def update_title(self):
        mark = "*" if self.dirty else ""
        self.title(f"{mark}Editor de animaciones — {self.game or ''} / {self.char or ''}")

    def confirm_discard(self):
        if not self.dirty:
            return True
        answer = messagebox.askyesnocancel("Cambios sin guardar", "¿Guardar los cambios antes de seguir?")
        if answer is None:
            return False
        if answer:
            self.save()
        return True

    def select_game(self, game, sprite=None):
        if not self.confirm_discard():
            self.game_box.set(self.game or "")
            return
        spritelib.use_game(game)
        self.game = game
        self.game_box.set(game)
        self.cell = spritelib.sprite_size()
        # Zoom de partida: que la celda entera quepa en la vista previa (unos
        # 560 px): 2 con celdas de 256, 4 con 128, 1.5 con las de 384 (1080p).
        self.zoom_var.set(max(0.5, min(4, round(560 / self.cell * 2) / 2)))
        chars = spritelib.list_sprites() if spritelib.ANIM_DEFS_DIR.is_dir() else []
        self.char_box["values"] = chars
        self.char = None
        self.dirty = False
        if chars:
            self.select_sprite(sprite if sprite in chars else chars[0], force=True)
        else:
            self.defn = None
            self.refresh_all()
        self.set_status(f"Juego {game}: celdas de {self.cell} px")

    def select_sprite(self, name, force=False):
        if not force and not self.confirm_discard():
            self.char_box.set(self.char or "")
            return
        self.char = name
        self.char_box.set(name)
        self.defn = spritelib.load_definition(name)
        self.defn.setdefault("animations", {})
        self.dirty = False
        self.cells.clear()
        self.thumbs.clear()
        pb = self.defn.get("box") or self.defn.get("preview_box", {})
        self.box_w.set(pb.get("w", 40))
        self.box_h.set(pb.get("h", 112))
        self.box_game.set("box" in self.defn)
        anims = list(self.defn["animations"])
        self.anim_name = anims[0] if anims else None
        self.sel_frame = 0
        self.play_t = 0
        self.refresh_all()

    def refresh_all(self):
        self.refresh_anim_list()
        self.refresh_anim_props()
        self.refresh_files()
        self.refresh_timeline()
        self.refresh_anchor()
        self.update_title()

    # --- Datos ---------------------------------------------------------------

    def anim(self):
        if not self.defn or not self.anim_name:
            return None
        return self.defn["animations"].get(self.anim_name)

    def expanded(self):
        """Lista de índices de fotograma (de la animación) con los hold aplicados."""
        a = self.anim()
        if not a:
            return []
        out = []
        for i, ref in enumerate(a["frames"]):
            out.extend([i] * max(1, int(ref.get("hold", 1))))
        return out

    def cell_image(self, ref):
        key = (ref["file"], ref.get("frame", 0))
        if key not in self.cells:
            try:
                self.cells[key] = spritelib.frame_cell(self.char, self.defn, ref, self.cell)
            except Exception as e:  # archivo que falta, demasiado grande...
                self.cells[key] = error_tile(self.cell, "!")
                self.set_status(f"{ref['file']}: {e}", error=True)
        return self.cells[key]

    def thumb(self, ref, size):
        key = (ref["file"], ref.get("frame", 0), size)
        if key not in self.thumbs:
            self.thumbs[key] = fit_thumbnail(self.cell_image(ref), size)
        return self.thumbs[key]

    def mark_dirty(self):
        self.dirty = True
        self.update_title()

    def current_anchor(self):
        try:
            return spritelib.anchor_for(self.char, self.defn, self.cell, self.cells)
        except Exception:
            return self.cell // 2, self.cell, True

    # --- Lista de animaciones -------------------------------------------------

    def refresh_anim_list(self):
        self.anim_list.delete(0, "end")
        if not self.defn:
            return
        for name, a in self.defn["animations"].items():
            self.anim_list.insert("end", f"{name}  ({len(a['frames'])})")
        names = list(self.defn["animations"])
        if self.anim_name in names:
            i = names.index(self.anim_name)
            self.anim_list.selection_set(i)
            self.anim_list.see(i)

    def on_anim_select(self, _event=None):
        sel = self.anim_list.curselection()
        if not sel or not self.defn:
            return
        self.anim_name = list(self.defn["animations"])[sel[0]]
        self.sel_frame = 0
        self.play_t = 0
        self.refresh_anim_props()
        self.refresh_timeline()

    def refresh_anim_props(self):
        a = self.anim()
        if not a:
            self.anim_info.configure(text="Sin animación seleccionada.")
            return
        self.fps_var.set(a.get("fps", 10))
        self.loop_var.set(bool(a.get("loop", True)))
        ticks = len(self.expanded())
        seconds = ticks / max(a.get("fps", 10), 1)
        self.anim_info.configure(
            text=f"{len(a['frames'])} fotogramas, {ticks} tics\nduración: {seconds:.2f} s"
                 + (" (se repite)" if a.get("loop", True) else " (se queda en el último)"))

    def on_fps(self, _value=None):
        a = self.anim()
        fps = max(1, int(round(self.fps_var.get())))
        if a and a.get("fps") != fps:
            a["fps"] = fps
            self.mark_dirty()
            self.refresh_anim_props()

    def on_loop(self):
        a = self.anim()
        if a:
            a["loop"] = bool(self.loop_var.get())
            self.mark_dirty()
            self.refresh_anim_props()

    def ask_anim_name(self, title, initial=""):
        name = simpledialog.askstring(title, "Nombre (a-z, 0-9 y _):", initialvalue=initial, parent=self)
        if name is None:
            return None
        name = name.strip()
        if not spritelib.NAME_RE.match(name):
            messagebox.showerror("Nombre no válido", "Usa solo minúsculas, números y _.")
            return None
        if name in self.defn["animations"] and name != initial:
            messagebox.showerror("Ya existe", f"Ya hay una animación '{name}'.")
            return None
        return name

    def add_anim(self):
        if not self.defn:
            return
        name = self.ask_anim_name("Nueva animación")
        if not name:
            return
        self.defn["animations"][name] = {"fps": 10, "loop": True, "frames": []}
        self.anim_name = name
        self.mark_dirty()
        self.refresh_all()

    def rename_anim(self):
        if not self.anim():
            return
        name = self.ask_anim_name("Renombrar animación", self.anim_name)
        if not name or name == self.anim_name:
            return
        # Conserva el orden de las animaciones.
        self.defn["animations"] = {(name if k == self.anim_name else k): v
                                   for k, v in self.defn["animations"].items()}
        anchor = self.defn.get("anchor", {})
        if anchor.get("anim") == self.anim_name:
            anchor["anim"] = name
        self.anim_name = name
        self.mark_dirty()
        self.refresh_all()

    def duplicate_anim(self):
        if not self.anim():
            return
        name = self.ask_anim_name("Duplicar animación", self.anim_name + "_2")
        if not name:
            return
        self.defn["animations"][name] = copy.deepcopy(self.anim())
        self.anim_name = name
        self.mark_dirty()
        self.refresh_all()

    def delete_anim(self):
        if not self.anim():
            return
        if not messagebox.askyesno("Borrar", f"¿Borrar la animación '{self.anim_name}'?"):
            return
        del self.defn["animations"][self.anim_name]
        names = list(self.defn["animations"])
        self.anim_name = names[0] if names else None
        self.sel_frame = 0
        self.mark_dirty()
        self.refresh_all()

    # --- Línea de tiempo -------------------------------------------------------

    TL_SIZE = 72

    def refresh_timeline(self):
        c = self.timeline
        c.delete("all")
        self.tl_images = []
        a = self.anim()
        if not a:
            return
        if a["frames"]:
            self.sel_frame = max(0, min(self.sel_frame, len(a["frames"]) - 1))
        x = 6
        for i, ref in enumerate(a["frames"]):
            hold = max(1, int(ref.get("hold", 1)))
            w = self.TL_SIZE * hold + 4 * (hold - 1)
            img = ImageTk.PhotoImage(self.thumb(ref, self.TL_SIZE).resize((self.TL_SIZE, self.TL_SIZE)))
            self.tl_images.append(img)
            sel = i == self.sel_frame
            c.create_rectangle(x - 3, 6, x + w + 2, 9 + self.TL_SIZE + 16,
                               outline="#ffcc33" if sel else "#444", width=3 if sel else 1, tags=f"f{i}")
            c.create_image(x, 9, image=img, anchor="nw", tags=f"f{i}")
            if hold > 1:
                c.create_rectangle(x + self.TL_SIZE + 2, 9, x + w, 9 + self.TL_SIZE,
                                   fill="#3a3a48", outline="", tags=f"f{i}")
                c.create_text(x + self.TL_SIZE + (w - self.TL_SIZE) / 2, 9 + self.TL_SIZE / 2,
                              text=f"×{hold}", fill="#ddd", tags=f"f{i}")
            label = Path(ref["file"]).stem[-14:]
            if "frame" in ref:
                label += f" #{ref['frame']}"
            c.create_text(x, 9 + self.TL_SIZE + 3, text=label, anchor="nw", fill="#aaa",
                          font=("TkDefaultFont", 7), tags=f"f{i}")
            x += w + 10
        c.create_rectangle(x, 6, x, 6, outline="", tags="playhead_end")
        c.configure(scrollregion=(0, 0, x + 6, 110))
        self.tl_positions = []
        xx = 6
        for ref in a["frames"]:
            hold = max(1, int(ref.get("hold", 1)))
            w = self.TL_SIZE * hold + 4 * (hold - 1)
            self.tl_positions.append((xx, xx + w))
            xx += w + 10
        self.refresh_frame_label()

    def refresh_frame_label(self):
        a = self.anim()
        if not a or not a["frames"]:
            self.frame_label.configure(text="(añade imágenes desde la derecha)")
            return
        ref = a["frames"][self.sel_frame]
        self.frame_label.configure(
            text=f"Fotograma {self.sel_frame + 1}/{len(a['frames'])}: {ref['file']}"
                 + (f" #{ref['frame']}" if "frame" in ref else "")
                 + f"  hold {ref.get('hold', 1)}")

    def on_timeline_click(self, event):
        x = self.timeline.canvasx(event.x)
        for i, (x0, x1) in enumerate(getattr(self, "tl_positions", [])):
            if x0 - 4 <= x <= x1 + 4:
                self.sel_frame = i
                self.set_playing(False)
                self.play_t = self.time_of_frame(i)
                self.refresh_timeline()
                return

    def time_of_frame(self, i):
        a = self.anim()
        exp = self.expanded()
        if not a or i not in exp:
            return 0
        return exp.index(i) / max(a.get("fps", 10), 1) + 1e-4

    def move_frame(self, d):
        a = self.anim()
        if not a or not a["frames"]:
            return
        i, j = self.sel_frame, self.sel_frame + d
        if 0 <= j < len(a["frames"]):
            a["frames"][i], a["frames"][j] = a["frames"][j], a["frames"][i]
            self.sel_frame = j
            self.mark_dirty()
            self.refresh_timeline()
            self.refresh_anim_props()

    def change_hold(self, d):
        a = self.anim()
        if not a or not a["frames"]:
            return
        ref = a["frames"][self.sel_frame]
        hold = max(1, int(ref.get("hold", 1)) + d)
        if hold == 1:
            ref.pop("hold", None)
        else:
            ref["hold"] = hold
        self.mark_dirty()
        self.refresh_timeline()
        self.refresh_anim_props()

    def duplicate_frame(self):
        a = self.anim()
        if not a or not a["frames"]:
            return
        a["frames"].insert(self.sel_frame + 1, copy.deepcopy(a["frames"][self.sel_frame]))
        self.sel_frame += 1
        self.mark_dirty()
        self.refresh_all()

    def delete_frame(self):
        a = self.anim()
        if not a or not a["frames"]:
            return
        del a["frames"][self.sel_frame]
        self.sel_frame = max(0, self.sel_frame - 1)
        self.mark_dirty()
        self.refresh_all()

    # --- Reproducción y vista previa -----------------------------------------

    def set_playing(self, playing):
        self.playing = playing
        self.play_btn.configure(text="Pausa" if playing else "Reproducir")

    def toggle_play(self):
        self.set_playing(not self.playing)

    def step(self, d):
        a = self.anim()
        if not a or not a["frames"]:
            return
        self.set_playing(False)
        self.sel_frame = (self.sel_frame + d) % len(a["frames"])
        self.play_t = self.time_of_frame(self.sel_frame)
        self.refresh_timeline()

    def current_frame_index(self):
        a = self.anim()
        exp = self.expanded()
        if not exp:
            return None
        if not self.playing:
            return self.sel_frame
        i = int(self.play_t * max(a.get("fps", 10), 1))
        if a.get("loop", True):
            i %= len(exp)
        else:
            # Sin bucle: se queda en el último y vuelve a empezar tras una pausa.
            if i >= len(exp) + max(a.get("fps", 10), 1) // 2:
                self.play_t = 0
                i = 0
            i = min(i, len(exp) - 1)
        return exp[i]

    def tick(self):
        now = time.perf_counter()
        dt = min(now - self.last_tick, 0.1)
        self.last_tick = now
        if self.playing:
            self.play_t += dt
        try:
            self.draw_preview()
        except tk.TclError:
            pass
        self.after(16, self.tick)

    def draw_preview(self):
        c = self.preview
        c.delete("all")
        cw, ch = c.winfo_width(), c.winfo_height()
        a = self.anim()
        idx = self.current_frame_index()
        if not a or idx is None:
            c.create_text(cw / 2, ch / 2, fill="#aaa", font=("TkDefaultFont", 12),
                          text="Elige o crea una animación y añade imágenes\n"
                               "desde la lista de la derecha (doble clic).")
            return
        if self.playing and idx != getattr(self, "_last_idx", None):
            self.sel_frame = idx
            self._highlight_timeline(idx)
        self._last_idx = idx

        cell = self.cell
        flip = self.flip_var.get()
        img = checkerboard(cell)
        if self.onion_var.get() and len(a["frames"]) > 1:
            prev = self.cell_image(a["frames"][(idx - 1) % len(a["frames"])])
            if flip:
                prev = prev.transpose(Image.FLIP_LEFT_RIGHT)
            ghost = prev.copy()
            ghost.putalpha(ghost.getchannel("A").point(lambda v: v * 35 // 100))
            img.alpha_composite(ghost)
        frame = self.cell_image(a["frames"][idx])
        if flip:
            frame = frame.transpose(Image.FLIP_LEFT_RIGHT)
        img.alpha_composite(frame)

        zoom = max(0.25, min(float(self.zoom_var.get()), 8))
        size = int(cell * zoom)
        big = img.resize((size, size), Image.NEAREST)
        d = ImageDraw.Draw(big)
        ax, ay, auto = self.current_anchor()
        if flip:
            ax = cell - ax
        zx, zy = ax * zoom, ay * zoom
        if self.guides_var.get():
            d.line([0, zy, size, zy], fill=(255, 80, 80, 255), width=1)          # suelo
            d.line([zx, 0, zx, size], fill=(255, 80, 80, 110), width=1)          # centro
            d.ellipse([zx - 4, zy - 4, zx + 4, zy + 4], outline=(255, 220, 60, 255), width=2)
        if self.box_var.get():
            bw, bh = self.box_w.get() * zoom, self.box_h.get() * zoom
            d.rectangle([zx - bw / 2, zy - bh, zx + bw / 2, zy], outline=(80, 220, 255, 255), width=2)
        d.rectangle([0, 0, size - 1, size - 1], outline=(110, 110, 130, 255))

        photo = ImageTk.PhotoImage(big)
        self._preview_photo = photo
        ox, oy = max((cw - size) // 2, 0), max((ch - size) // 2, 0)
        self._preview_origin = (ox, oy, zoom, flip)
        c.create_image(ox, oy, image=photo, anchor="nw")
        ref = a["frames"][idx]
        c.create_text(8, 8, anchor="nw", fill="#ccc",
                      text=f"{self.anim_name}  ·  fotograma {idx + 1}/{len(a['frames'])}  ·  {ref['file']}"
                           + (f" #{ref['frame']}" if "frame" in ref else ""))
        c.create_text(8, ch - 8, anchor="sw", fill="#888",
                      text="Rojo: suelo y centro del cuerpo · Amarillo: anclaje · Azul: caja de colisión")

    def _highlight_timeline(self, idx):
        # Redibujar toda la línea de tiempo en cada fotograma es caro: solo el borde.
        for i in range(len(getattr(self, "tl_positions", []))):
            for item in self.timeline.find_withtag(f"f{i}"):
                if self.timeline.type(item) == "rectangle" and self.timeline.itemcget(item, "fill") == "":
                    self.timeline.itemconfigure(item, outline="#ffcc33" if i == idx else "#444",
                                                width=3 if i == idx else 1)
                    break
        self.refresh_frame_label()

    def on_preview_click(self, event):
        if not self.anchor_edit.get() or not hasattr(self, "_preview_origin") or not self.defn:
            return
        ox, oy, zoom, flip = self._preview_origin
        x = round((event.x - ox) / zoom)
        y = round((event.y - oy) / zoom)
        if not (0 <= x <= self.cell and 0 <= y <= self.cell):
            return
        if flip:
            x = self.cell - x
        self.defn["anchor"] = {"x": x, "y": y}
        self.mark_dirty()
        self.refresh_anchor()

    def auto_anchor(self):
        if not self.defn:
            return
        first = next(iter(self.defn["animations"]), None)
        anim = "idle" if "idle" in self.defn["animations"] else first
        self.defn["anchor"] = {"anim": anim, "frame": 0} if anim else {}
        self.mark_dirty()
        self.refresh_anchor()

    def refresh_anchor(self):
        if not self.defn:
            self.anchor_label.configure(text="")
            return
        ax, ay, auto = self.current_anchor()
        how = "automático" if auto else "manual"
        if auto:
            ref = self.defn.get("anchor", {})
            how += f" (de '{ref.get('anim', '?')}' #{ref.get('frame', 0)})"
        self.anchor_label.configure(text=f"x = {ax}, y = {ay}\n{how}")

    def on_box_change(self):
        if not self.defn:
            return
        size = {"w": int(self.box_w.get()), "h": int(self.box_h.get())}
        self.defn["preview_box"] = size
        if self.box_game.get():
            self.defn["box"] = {**self.defn.get("box", {}), **size}
        else:
            self.defn.pop("box", None)
        self.mark_dirty()

    # --- Explorador de archivos ------------------------------------------------

    def source_root(self):
        return spritelib.source_dir(self.char, self.defn) if self.defn else None

    def refresh_files(self):
        self.file_list.delete(0, "end")
        self.file_refs = []
        if not self.defn:
            self.source_label.configure(text="")
            return
        root = self.source_root()
        self.source_label.configure(text=f"Carpeta: {root}")
        flt = self.filter_var.get().lower()
        refs = []
        if root and root.is_dir():
            for p in root.rglob("*"):
                if p.suffix.lower() in spritelib.IMAGE_EXTS and p.is_file():
                    refs.append(str(p.relative_to(root)))
        imports = spritelib.IMPORTS_DIR / self.char
        if imports.is_dir():
            for p in imports.rglob("*"):
                if p.suffix.lower() in spritelib.IMAGE_EXTS and p.is_file():
                    refs.append("import:" + str(p.relative_to(imports)))
        refs.sort(key=natural_key)
        used = {ref["file"] for a in self.defn["animations"].values() for ref in a["frames"]}
        for r in refs:
            if flt and flt not in r.lower():
                continue
            self.file_refs.append(r)
            self.file_list.insert("end", ("● " if r in used else "   ") + r)
        if not refs:
            self.file_list.insert("end", "   (no hay imágenes: cambia la carpeta o importa archivos)")

    def on_file_select(self, _event=None):
        sel = self.file_list.curselection()
        if not sel or not self.file_refs or sel[0] >= len(self.file_refs):
            return
        ref = self.file_refs[sel[0]]
        try:
            path = spritelib.resolve_file(self.char, self.defn, ref)
            info = spritelib.file_info(path)
            img = spritelib.load_frame(path, 0)
        except Exception as e:
            self.file_info.configure(text=f"No se puede leer: {e}")
            return
        photo = ImageTk.PhotoImage(fit_thumbnail(img, 160))
        self._file_photo = photo
        self.file_thumb.configure(image=photo, width=160, height=160)
        n = info["frames"]
        text = f"{info['width']}×{info['height']} px, {n} fotograma{'s' if n != 1 else ''}"
        if n > 1:
            durs = [d for d in info["durations"] if d]
            if durs:
                text += f"\nduración media {sum(durs) / len(durs):.0f} ms (≈{1000 / (sum(durs) / len(durs)):.1f} fps)"
        fits = "" if max(info["width"], info["height"]) * self.defn.get("scale", 1) <= self.cell else \
            f"\n⚠ no cabe en una celda de {self.cell} px: baja la escala"
        self.file_info.configure(text=text + fits)
        self.range_from.set(0)
        self.range_to.set(n - 1)

    def add_selected_files(self):
        a = self.anim()
        if not a:
            messagebox.showinfo("Sin animación", "Crea o elige primero una animación.")
            return
        sel = self.file_list.curselection()
        if not sel or not self.file_refs:
            return
        fps = max(a.get("fps", 10), 1)
        added = 0
        insert_at = self.sel_frame + 1 if a["frames"] else 0
        for i in sel:
            if i >= len(self.file_refs):
                continue
            ref = self.file_refs[i]
            try:
                info = spritelib.file_info(spritelib.resolve_file(self.char, self.defn, ref))
            except Exception as e:
                self.set_status(f"{ref}: {e}", error=True)
                continue
            n = info["frames"]
            if n == 1:
                new = [{"file": ref}]
            else:
                lo = max(0, min(int(self.range_from.get()), n - 1)) if len(sel) == 1 else 0
                hi = max(lo, min(int(self.range_to.get()), n - 1)) if len(sel) == 1 else n - 1
                new = []
                for f in range(lo, hi + 1):
                    item = {"file": ref, "frame": f}
                    dur = info["durations"][f] if f < len(info["durations"]) else 0
                    hold = max(1, round(dur / 1000 * fps)) if dur else 1
                    if hold > 1:
                        item["hold"] = hold
                    new.append(item)
            a["frames"][insert_at:insert_at] = new
            insert_at += len(new)
            added += len(new)
        if added:
            self.sel_frame = insert_at - 1
            self.mark_dirty()
            self.refresh_all()
            self.set_status(f"Añadidos {added} fotogramas a '{self.anim_name}'")

    def change_source(self):
        if not self.defn:
            return
        d = filedialog.askdirectory(title="Carpeta de imágenes del personaje",
                                    initialdir=str(self.source_root() or Path.home()))
        if not d:
            return
        home = str(Path.home())
        self.defn["source"] = "~" + d[len(home):] if d.startswith(home) else d
        self.mark_dirty()
        self.refresh_files()

    def import_files(self):
        if not self.defn:
            return
        files = filedialog.askopenfilenames(
            title="Importar imágenes (PNG, GIF, APNG, WebP)",
            filetypes=[("Imágenes", "*.png *.gif *.webp *.apng"), ("Todos", "*")])
        if not files:
            return
        dest = spritelib.IMPORTS_DIR / self.char
        dest.mkdir(parents=True, exist_ok=True)
        for f in files:
            shutil.copy2(f, dest / Path(f).name)
        self.refresh_files()
        self.set_status(f"Importados {len(files)} archivos en {dest.relative_to(spritelib.ROOT)}")

    # --- Guardar, empaquetar, lanzar --------------------------------------------

    def save(self):
        """Guarda la definición del sprite."""
        if not self.defn:
            return
        try:
            spritelib.save_definition(self.char, self.defn)
        except Exception as e:
            messagebox.showerror("No se pudo guardar", str(e))
            return
        self.dirty = False
        self.update_title()
        self.set_status(f"Guardado assets/anims/{self.char}.json")

    def pack(self):
        if self.dirty:
            self.save()
        lines = []
        self.configure(cursor="watch")
        self.update_idletasks()
        try:
            spritelib.pack_all(log=lines.append)
            ok = True
        except Exception as e:
            lines.append(f"Error: {e}")
            ok = False
        finally:
            self.configure(cursor="")
        win = tk.Toplevel(self)
        win.title("Empaquetado" + (" correcto" if ok else " con errores"))
        txt = tk.Text(win, width=100, height=min(20, len(lines) + 2))
        txt.insert("1.0", "\n".join(lines))
        txt.configure(state="disabled")
        txt.pack(fill="both", expand=True)
        ttk.Button(win, text="Cerrar", command=win.destroy).pack(pady=4)
        self.set_status("Sprites empaquetados" if ok else "Error al empaquetar", error=not ok)

    def launch_game(self):
        if self.dirty:
            if messagebox.askyesno("Cambios sin guardar", "¿Guardar y empaquetar antes de abrir el juego?"):
                self.pack()
        subprocess.Popen([str(spritelib.ROOT / "tools/dev.sh"), self.game])
        self.set_status("Juego abierto: al empaquetar, los sprites nuevos se ven al momento")

    def new_sprite(self):
        if not self.game or not self.confirm_discard():
            return
        name = simpledialog.askstring("Nuevo sprite", "Nombre (a-z, 0-9 y _):", parent=self)
        if not name:
            return
        name = name.strip()
        if not spritelib.NAME_RE.match(name):
            messagebox.showerror("Nombre no válido", "Usa solo minúsculas, números y _.")
            return
        if name in spritelib.list_sprites():
            messagebox.showerror("Ya existe", f"Ya hay un sprite '{name}'.")
            return
        d = filedialog.askdirectory(title=f"Carpeta con las imágenes de {name}")
        home = str(Path.home())
        source = ("~" + d[len(home):] if d and d.startswith(home) else d) or str(spritelib.IMPORTS_DIR / name)
        defn = {"source": source, "scale": 1, "anchor": {"anim": "idle", "frame": 0},
                "preview_box": {"w": 40, "h": 112},
                "animations": {"idle": {"fps": 8, "loop": True, "frames": []}}}
        spritelib.save_definition(name, defn)
        self.char_box["values"] = spritelib.list_sprites()
        self.select_sprite(name, force=True)
        self.set_status(f"Creado {name}: añade imágenes a 'idle' y crea más animaciones")

    def on_close(self):
        if self.confirm_discard():
            self.destroy()


def main():
    parser = argparse.ArgumentParser(description="Editor de animaciones (sprites).")
    parser.add_argument("--game", help="carpeta dentro de games/")
    parser.add_argument("--sprite", help="sprite a abrir")
    args = parser.parse_args()
    if not spritelib.list_games():
        sys.exit("No hay juegos en games/.")
    app = AnimEditor(args.game, args.sprite)
    app.mainloop()


if __name__ == "__main__":
    main()
