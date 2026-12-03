#!/usr/bin/env python3
"""Editor de cinemáticas (core/cutscene.lua). Ver docs/tecnica/cinematicas.md.

  tools/cutscene-editor.py [--game game_poc] [--cutscene rey_saluda]

  - a la izquierda, la lista de PASOS (añadir, quitar, subir, bajar);
  - en el centro, el formulario del paso elegido;
  - a la derecha, la VISTA PREVIA a tamaño real (640x360): cómo queda la
    pantalla al llegar a ese paso; "Reproducir" la pone en marcha desde el
    principio (texto letra a letra, fundidos, títulos; los textos pasan solos
    al rato, como si se pulsara un botón).

Guarda src/data/cutscenes/<id>.json y cutscenes/index.json. Las imágenes
(retratos e ilustraciones) son las de assets/images.json.

La vista previa es un SIMULADOR en Python de core/cutscene.lua
(CutsceneSim): si cambias cómo funciona un paso en Lua, cámbialo aquí.
"""

import argparse
import json
import re
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import tkinter as tk
    from tkinter import messagebox, simpledialog, ttk
    from PIL import Image, ImageDraw, ImageTk
    import spritelib
    from tkwidgets import LangPicker
except ImportError as e:  # pragma: no cover
    sys.exit(f"Falta una dependencia ({e}). Ejecuta: scripts/install-deps.sh cutscene-editor")

NAME_RE = re.compile(r"^[a-z0-9_]+$")
CHARS_PER_SECOND = 40      # = Cutscene.CHARS_PER_SECOND
PREVIEW_W, PREVIEW_H = 640, 400   # lienzo de la vista previa (la pantalla del juego se ajusta a él)

# Campos de cada paso: (clave, texto, tipo, valores/por defecto).
STEPS = {
    "say": ("Decir", [("side", "Lado", "side", "left"), ("text", "Texto", "text", ""),
                      ("auto", "Pasa solo tras (s, vacío = esperar botón)", "float?", None)]),
    "portrait": ("Retrato", [("side", "Lado", "side", "left"), ("image", "Imagen (vacío = quitar)", "image", ""),
                             ("name", "Nombre", "str", "")]),
    "illustration": ("Ilustración", [("image", "Imagen (vacío = quitar)", "image", ""),
                                     ("time", "Dura (s, vacío = se queda)", "float?", None)]),
    "title": ("Título", [("text", "Texto", "str", ""), ("time", "Dura (s)", "float", 2)]),
    "fade_out": ("Fundido a negro", [("time", "Dura (s)", "float", 0.5)]),
    "fade_in": ("Fundido desde negro", [("time", "Dura (s)", "float", 0.5)]),
    "letterbox": ("Bandas de cine", [("on", "Puestas", "bool", True)]),
    "shake": ("Temblor", [("time", "Dura (s)", "float", 0.3), ("intensity", "Fuerza (px)", "float", 4)]),
    "flash": ("Destello", [("time", "Dura (s)", "float", 0.1)]),
    "music": ("Música", [("track", "Pista (vacío = parar)", "music", ""), ("loop", "En bucle", "bool", True)]),
    "sfx": ("Sonido", [("name", "Sonido", "str", "")]),
    "camera": ("Cámara", [("target", "A quién (player o un personaje; vacío = a x, y)", "str", "player"),
                          ("x", "x (px)", "float?", None), ("y", "y (px)", "float?", None),
                          ("time", "Dura (s)", "float", 1)]),
    "move": ("Mover personaje", [("who", "Quién (player o un personaje)", "str", "player"),
                                 ("x", "Hasta x (px)", "float", 0), ("time", "Dura (s)", "float", 1)]),
    "face": ("Girar personaje", [("who", "Quién", "str", "player"), ("dir", "Hacia (-1 izq., 1 der.)", "float", 1)]),
    "wait": ("Esperar", [("time", "Segundos", "float", 1)]),
    "end": ("Fin", []),
}


# Los campos que se traducen (un texto por idioma: spritelib.tr / set_tr).
TRANSLATED = {("say", "text"), ("portrait", "name"), ("title", "text")}


def step_label(s):
    kind = s.get("do", "?")
    text = STEPS.get(kind, (kind,))[0]
    if kind == "say":
        text += f" ({'izq.' if s.get('side', 'left') == 'left' else 'der.'}): {(spritelib.tr(s.get('text')) or '')[:30]}"
    elif kind in ("portrait", "illustration"):
        text += f": {s.get('image') or '(quitar)'}"
    elif kind == "title":
        text += f": {spritelib.tr(s.get('text')) or ''}"
    elif s.get("time") is not None:
        text += f" {s['time']:g} s"
    return text


def new_step(kind):
    s = {"do": kind}
    for key, _, _, default in STEPS[kind][1]:
        if default not in (None, ""):
            s[key] = default
    return s


def length(text):
    return len(text or "")


class CutsceneSim:
    """La misma lógica que core/cutscene.lua (Cutscene.update), para la
    vista previa. Los pasos que tocan el mundo (cámara, mover, sonido...)
    solo cuentan su tiempo."""

    def __init__(self, steps):
        self.steps = steps
        self.step, self.t, self.shown = 0, 0.0, 0.0
        self.portraits, self.speaker, self.text = {}, None, None
        self.letterbox, self.fade, self.illustration, self.title = False, 0.0, None, None
        self.done = False

    def _next(self):
        self.step += 1
        self.t = 0.0
        self.shown = 0.0

    def update(self, dt, advance=False):
        for _ in range(64):
            if self.done or self.step >= len(self.steps):
                self.done = True
                return False
            s = self.steps[self.step]
            kind = s.get("do")
            if kind == "say":
                self.speaker, self.text = s.get("side", "left"), spritelib.tr(s.get("text")) or ""
                n = length(self.text)
                self.shown = min(n, self.shown + CHARS_PER_SECOND * dt)
                self.t += dt
                complete = self.shown >= n
                if advance and not complete:
                    self.shown = n
                    return True
                auto = s.get("auto")
                if not ((complete and advance) or (auto is not None and self.t >= auto + n / CHARS_PER_SECOND)):
                    return True
                self.text = None
                self._next()
                advance = False
            elif kind == "portrait":
                side = s.get("side", "left")
                if s.get("image"):
                    self.portraits[side] = {"image": s["image"], "name": spritelib.tr(s.get("name")) or ""}
                else:
                    self.portraits.pop(side, None)
                self._next()
            elif kind == "illustration":
                self.illustration = s.get("image") or None
                if s.get("time") is not None:
                    self.t += dt
                    if self.t < s["time"]:
                        return True
                    self.illustration = None
                self._next()
            elif kind == "title":
                self.title = spritelib.tr(s.get("text"))
                self.t += dt
                if self.t < s.get("time", 2):
                    return True
                self.title = None
                self._next()
            elif kind in ("fade_out", "fade_in"):
                tm = s.get("time", 0.5)
                a, b = (0, 1) if kind == "fade_out" else (1, 0)
                self.t += dt
                self.fade = a + (b - a) * min(1, self.t / tm)
                if self.t < tm:
                    return True
                self.fade = b
                self._next()
            elif kind == "letterbox":
                self.letterbox = s.get("on", True) is not False
                self._next()
            elif kind in ("camera", "move", "wait"):
                self.t += dt
                if self.t < s.get("time", 1):
                    return True
                self._next()
            elif kind == "end":
                self.done = True
                return False
            else:
                self._next()
        return True

    def run_to(self, index):
        """Estado al EMPEZAR el paso `index` (los anteriores, terminados)."""
        guard = 0
        while self.step < index and not self.done and guard < 100000:
            self.update(1 / 30, advance=True)
            guard += 1
        return self


def picture(images, name):
    """Una imagen en el idioma que se edita: "<nombre>.<idioma>" si existe (= Cutscene.image)."""
    return images.get(f"{name}.{spritelib.edit_lang()}") or images.get(name)


def visible_text(sim):
    return None if sim.text is None else sim.text[:int(sim.shown)]


def radio_layout(W, H, lh, k=1):
    """= Cutscene.radio_layout (core/cutscene.lua). k = la escala del juego (Config.px(1))."""
    bh = lh * 3 + 14 * k
    by = H - bh - 16 * k
    gap = 120 * k
    size = min(192 * k, (W - gap - 32 * k) // 2, by - lh - 40 * k)
    left = (W - (2 * size + gap)) // 2
    return {"size": size, "y": 20 * k, "left_x": left, "right_x": left + size + gap, "gap": gap,
            "box": (16 * k, by, W - 32 * k, bh)}


def layout(W, H, lh, k=1):
    """= Cutscene.layout (core/cutscene.lua): el estilo normal."""
    band = 36 * k
    bh = lh * 3 + 14 * k
    by = H - band - bh - 4 * k
    size = 192 * k
    return {"band": band, "size": size, "portrait_y": by - 4 * k - size,
            "left_x": 16 * k, "right_x": W - 16 * k - size, "box": (16 * k, by, W - 32 * k, bh)}


def draw_box_text(img, sim, bx, by, bw, lh, main, sc, k, name_bg):
    """El nombre de quien habla y el texto del cuadro (= draw_text_box de core/cutscene.lua)."""
    d = ImageDraw.Draw(img)
    who = (sim.portraits.get(sim.speaker) or {}).get("name")
    if who:
        ww = main.measure(who, sc)[0]
        nx = bx + 8 * k if sim.speaker != "right" else bx + bw - ww - 12 * k
        d.rectangle([nx - 4 * k, by - lh - 4 * k, nx + ww + 4 * k, by], fill=name_bg)
        main.draw(img, who, nx, by - lh - 2 * k, (255, 236, 39), sc)
    # Como el juego: las líneas se parten con el texto entero y se enseña lo escrito.
    shown = int(sim.shown)
    for i, line in enumerate(spritelib.wrap_px(sim.text, bw - 16 * k, lambda t: main.measure(t, sc)[0])):
        if shown <= 0:
            break
        main.draw(img, line[:shown], bx + 8 * k, by + 7 * k + i * lh, (255, 241, 232), sc)
        shown -= len(line) + 1


def render_radio(sim, images, data, W, H, main, sc):
    """Estilo radio (= draw_radio de core/cutscene.lua)."""
    lh = main.line_height * sc
    k = spritelib.pixel_scale()
    L = radio_layout(W, H, lh, k)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    d = ImageDraw.Draw(img)
    green, dark_green = (0, 228, 54), (0, 135, 81)
    for side in ("left", "right"):
        x = L["left_x"] if side == "left" else L["right_x"]
        size, y = L["size"], L["y"]
        p = sim.portraits.get(side)
        if p:
            pic = picture(images, p["image"])
            if pic is not None:
                img.alpha_composite(pic.resize((size, size), Image.NEAREST), (x, y))
            else:
                d.rectangle([x, y, x + size - 1, y + size - 1], fill=(95, 87, 79, 255))
            if sim.text is not None and sim.speaker != side:
                img.alpha_composite(Image.new("RGBA", (size, size), (0, 0, 0, 140)), (x, y))
        else:
            d.rectangle([x, y, x + size - 1, y + size - 1], fill=dark_green[:3] + (90,))
        d = ImageDraw.Draw(img)
        d.rectangle([x - 2 * k, y - 2 * k, x + size + 2 * k - 1, y + size + 2 * k - 1], outline=green, width=k)
    big = spritelib.text_scale("big", spritelib.game_fonts()["scale"])
    freq = (data or {}).get("frequency", "140.85")
    fw, fh = main.measure(freq, big)
    mid = L["left_x"] + L["size"] + L["gap"] // 2
    main.draw(img, freq, mid - fw / 2, L["y"] + L["size"] / 2 - fh / 2, green, big)
    bx, by, bw, bh = L["box"]
    d = ImageDraw.Draw(img)
    if sim.text is not None:
        d.rectangle([bx, by, bx + bw, by + bh], fill=(0, 0, 0, 255), outline=green)
        draw_box_text(img, sim, bx, by, bw, lh, main, sc, k, dark_green)
    lines = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lines)
    for y in range(0, H, 3):
        ld.line([0, y, W, y], fill=(0, 0, 0, 64))
    img.alpha_composite(lines)
    return img


def render(sim, images, data=None):
    """La pantalla del juego (como Cutscene.draw, en core/cutscene.lua), sobre
    un fondo de nivel de mentira. data = la cinemática (su "style"). El texto, con las fuentes del juego
    (spritelib.game_fonts: font.png o la de Usagi, y la de los títulos) y el
    mismo cálculo de tamaños, líneas y posiciones que core/text.lua."""
    W, H = spritelib.screen_size()
    fonts = spritelib.game_fonts()
    main, title_font = fonts["main"], fonts["title"]
    sc = spritelib.text_scale("normal", fonts["scale"])
    tsc = spritelib.title_scale(fonts["scale"], main, title_font)
    if (data or {}).get("style") == "radio":
        img = render_radio(sim, images, data, W, H, main, sc)
        if sim.title:
            tw, th = title_font.measure(sim.title, tsc)
            title_font.draw(img, sim.title, (W - tw) / 2, (H - th) / 2, (255, 236, 39), tsc)
        if sim.fade > 0:
            img.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(255 * sim.fade))))
        return img
    img = Image.new("RGBA", (W, H), (41, 173, 255, 255))
    d = ImageDraw.Draw(img)
    d.rectangle([0, H - 60, W, H], fill=(171, 82, 54, 255))
    d.rectangle([0, H - 60, W, H - 54], fill=(0, 228, 54, 255))
    if sim.illustration:
        pic = picture(images, sim.illustration)
        if pic is not None:
            img.alpha_composite(pic.resize((W, H), Image.NEAREST), (0, 0))   # a toda la pantalla, como el juego
        else:
            d.rectangle([0, 0, W, H], fill=(95, 87, 79, 255))
            d.text((8, 8), f"(falta {sim.illustration})", fill="white")
    over = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    o = ImageDraw.Draw(over)
    if sim.letterbox:
        band = 36 * spritelib.pixel_scale()
        o.rectangle([0, 0, W, band - 1], fill=(0, 0, 0, 255))
        o.rectangle([0, H - band, W, H], fill=(0, 0, 0, 255))
    img.alpha_composite(over)
    lh = main.line_height * sc
    k = spritelib.pixel_scale()
    L = layout(W, H, lh, k)
    bx, by, bw, bh = L["box"]
    size = L["size"]
    for side, p in sim.portraits.items():
        x, y = (L["left_x"] if side == "left" else L["right_x"]), L["portrait_y"]
        pic = picture(images, p["image"])
        if pic is not None:
            img.alpha_composite(pic.resize((size, size), Image.NEAREST), (x, y))
        else:
            d.rectangle([x, y, x + size - 1, y + size - 1], fill=(95, 87, 79, 255))
            d.text((x + 4, y + 4), p["image"], fill="white")
        if sim.text is not None and sim.speaker != side:
            shade = Image.new("RGBA", (size, size), (0, 0, 0, 140))
            img.alpha_composite(shade, (x, y))
    d = ImageDraw.Draw(img)
    if sim.text is not None:
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rectangle([bx, by, bx + bw, by + bh], fill=(29, 43, 83, 235),
                                        outline=(255, 241, 232, 255))
        img.alpha_composite(layer)
        draw_box_text(img, sim, bx, by, bw, lh, main, sc, k, (29, 43, 83, 255))
    if sim.title:
        tw, th = title_font.measure(sim.title, tsc)
        title_font.draw(img, sim.title, (W - tw) / 2, (H - th) / 2, (255, 236, 39), tsc)
    if sim.fade > 0:
        img.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(255 * sim.fade))))
    return img


class CutsceneEditor(tk.Tk):
    def __init__(self, game=None, cutscene=None):
        super().__init__()
        self.title("Editor de cinemáticas")
        self.geometry("1500x820")
        self.data, self.cid, self.index = None, None, None
        self.dirty = False
        self.images = {}
        self.playing = None
        self._photo = None
        self._build_ui()
        self.bind("<Control-s>", lambda e: self.save())
        games = spritelib.list_games()
        self.game_box["values"] = games
        if games:
            self.select_game(game if game in games else games[0], cutscene)
        self.protocol("WM_DELETE_WINDOW", self.on_close)

    def cut_dir(self):
        return spritelib.GAME_DIR / "src/data/cutscenes"

    def list_cutscenes(self):
        return sorted(p.stem for p in self.cut_dir().glob("*.json") if p.name != "index.json")

    def _build_ui(self):
        bar = ttk.Frame(self, padding=4)
        bar.pack(fill="x")
        ttk.Label(bar, text="Juego:").pack(side="left")
        self.game_box = ttk.Combobox(bar, state="readonly", width=12)
        self.game_box.pack(side="left", padx=(2, 10))
        self.game_box.bind("<<ComboboxSelected>>", lambda e: self.select_game(self.game_box.get()))
        ttk.Label(bar, text="Cinemática:").pack(side="left")
        self.cut_box = ttk.Combobox(bar, state="readonly", width=20)
        self.cut_box.pack(side="left", padx=2)
        self.cut_box.bind("<<ComboboxSelected>>", lambda e: self.open(self.cut_box.get()))
        for text, cmd in (("Nueva…", self.new_cutscene), ("Borrar", self.delete_cutscene),
                          ("Guardar (Ctrl+S)", self.save), ("Reproducir", self.play)):
            ttk.Button(bar, text=text, command=cmd).pack(side="left", padx=3)
        ttk.Label(bar, text="Nombre:").pack(side="left", padx=(12, 2))
        self.name_var = tk.StringVar()
        e = ttk.Entry(bar, textvariable=self.name_var, width=24)
        e.pack(side="left")
        e.bind("<KeyRelease>", lambda ev: self.on_name())
        # Estilo: normal o radio (como el códec de Metal Gear), con su frecuencia.
        ttk.Label(bar, text="Estilo:").pack(side="left", padx=(12, 2))
        self.style_var = tk.StringVar(value="normal")
        box = ttk.Combobox(bar, state="readonly", values=["normal", "radio"], textvariable=self.style_var, width=8)
        box.pack(side="left")
        box.bind("<<ComboboxSelected>>", lambda ev: self.on_style())
        self.freq_var = tk.StringVar(value="140.85")
        f = ttk.Entry(bar, textvariable=self.freq_var, width=7)
        f.pack(side="left", padx=3)
        f.bind("<KeyRelease>", lambda ev: self.on_style())
        # El idioma de los textos (con varios idiomas en el juego).
        self.lang_picker = LangPicker(bar, self.on_lang)
        self.status = ttk.Label(bar, text="", foreground="#555")
        self.status.pack(side="left", padx=10)

        body = ttk.Frame(self, padding=6)
        body.pack(fill="both", expand=True)
        left = ttk.Frame(body, width=330)
        left.pack(side="left", fill="y")
        left.pack_propagate(False)
        ttk.Label(left, text="Pasos", font=("TkDefaultFont", 10, "bold")).pack(anchor="w")
        self.steps_list = tk.Listbox(left, exportselection=False, height=24)
        self.steps_list.pack(fill="both", expand=True)
        self.steps_list.bind("<<ListboxSelect>>", lambda e: self.on_select())
        row = ttk.Frame(left)
        row.pack(fill="x", pady=4)
        self.add_box = ttk.Combobox(row, state="readonly", width=18, values=[v[0] for v in STEPS.values()])
        self.add_box.set(STEPS["say"][0])
        self.add_box.pack(side="left")
        for text, cmd in (("+", self.add_step), ("−", self.remove_step), ("▲", lambda: self.move_step(-1)),
                          ("▼", lambda: self.move_step(1))):
            ttk.Button(row, text=text, width=3, command=cmd).pack(side="left", padx=1)

        self.form = ttk.LabelFrame(body, text="Paso", padding=8, width=360)
        self.form.pack(side="left", fill="y", padx=8)
        self.form.pack_propagate(False)
        self.preview = tk.Canvas(body, width=PREVIEW_W, height=PREVIEW_H, background="#000", highlightthickness=0)
        self.preview.pack(side="left", anchor="n")

    def set_status(self, text):
        self.status.configure(text=text)

    def mark_dirty(self):
        self.dirty = True
        self.title("Editor de cinemáticas *")

    # --- Abrir y guardar ----------------------------------------------------

    def select_game(self, game, cutscene=None):
        spritelib.use_game(game)
        self.game_box.set(game)
        self.images = spritelib.picture_images(spritelib.load_images_def(), log=lambda *a: None)
        self.lang_picker.refresh()
        if self.lang_picker.visible:
            self.lang_picker.pack(side="left", padx=(12, 2), before=self.status)
        else:
            self.lang_picker.pack_forget()
        cuts = self.list_cutscenes()
        self.cut_box["values"] = cuts
        if cuts:
            self.open(cutscene if cutscene in cuts else cuts[0])

    def open(self, cid):
        self.data = json.loads((self.cut_dir() / f"{cid}.json").read_text())
        self.data.setdefault("steps", [])
        self.cid = cid
        self.cut_box.set(cid)
        self.name_var.set(spritelib.tr(self.data.get("name")) or cid)
        self.load_style()
        self.index = 0 if self.data["steps"] else None
        self.dirty = False
        self.refresh()

    def load_style(self):
        self.style_var.set(self.data.get("style", "normal"))
        self.freq_var.set(self.data.get("frequency", "140.85"))

    def on_style(self):
        if not self.data:
            return
        if self.style_var.get() == "radio":
            self.data["style"] = "radio"
            self.data["frequency"] = self.freq_var.get().strip() or "140.85"
        else:
            self.data.pop("style", None)
            self.data.pop("frequency", None)
        self.mark_dirty()
        self.draw_preview()

    def on_name(self):
        if self.data:
            self.data["name"] = spritelib.set_tr(self.data.get("name"), self.name_var.get())
            self.mark_dirty()

    def on_lang(self):
        """Otro idioma: los textos de ese idioma en el formulario y la vista previa."""
        if self.data:
            self.name_var.set(spritelib.tr(self.data.get("name")) or self.cid)
            self.refresh()

    def save(self):
        if not self.data:
            return False
        d = self.cut_dir()
        d.mkdir(parents=True, exist_ok=True)
        (d / f"{self.cid}.json").write_text(json.dumps(self.data, indent=1, ensure_ascii=False) + "\n")
        (d / "index.json").write_text(json.dumps({"cutscenes": self.list_cutscenes()}, indent=1) + "\n")
        self.cut_box["values"] = self.list_cutscenes()
        self.dirty = False
        self.title("Editor de cinemáticas")
        self.set_status(f"Guardado data/cutscenes/{self.cid}.json")
        return True

    def create(self, cid):
        self.data = {"name": cid.replace("_", " ").capitalize(),
                     "steps": [new_step("letterbox"), new_step("say"), {"do": "letterbox", "on": False},
                               new_step("end")]}
        self.cid = cid
        self.index = 1
        self.save()
        self.cut_box.set(cid)
        self.name_var.set(self.data["name"])
        self.load_style()
        self.refresh()

    def new_cutscene(self):
        cid = simpledialog.askstring("Nueva cinemática", "Nombre del archivo (a-z, 0-9 y _):", parent=self)
        if cid and NAME_RE.match(cid.strip()):
            self.create(cid.strip())

    def delete_cutscene(self):
        if self.cid and messagebox.askyesno("Borrar", f"¿Borrar la cinemática {self.cid}?"):
            (self.cut_dir() / f"{self.cid}.json").unlink(missing_ok=True)
            self.data = None
            self.save_index()
            cuts = self.list_cutscenes()
            self.cut_box["values"] = cuts
            if cuts:
                self.open(cuts[0])

    def save_index(self):
        (self.cut_dir() / "index.json").write_text(json.dumps({"cutscenes": self.list_cutscenes()}, indent=1) + "\n")

    # --- Pasos ----------------------------------------------------------------

    def refresh(self):
        self.steps_list.delete(0, "end")
        for i, s in enumerate(self.data["steps"]):
            self.steps_list.insert("end", f"{i + 1:2}. {step_label(s)}")
        if self.index is not None and self.index < len(self.data["steps"]):
            self.steps_list.selection_set(self.index)
            self.steps_list.see(self.index)
        self.show_form()
        self.draw_preview()

    def on_select(self):
        sel = self.steps_list.curselection()
        self.index = sel[0] if sel else None
        self.show_form()
        self.draw_preview()

    def add_step(self):
        kind = next(k for k, v in STEPS.items() if v[0] == self.add_box.get())
        at = (self.index + 1) if self.index is not None else len(self.data["steps"])
        self.data["steps"].insert(at, new_step(kind))
        self.index = at
        self.mark_dirty()
        self.refresh()

    def remove_step(self):
        if self.index is None:
            return
        del self.data["steps"][self.index]
        self.index = min(self.index, len(self.data["steps"]) - 1) if self.data["steps"] else None
        self.mark_dirty()
        self.refresh()

    def move_step(self, d):
        i = self.index
        steps = self.data["steps"]
        if i is None or not 0 <= i + d < len(steps):
            return
        steps[i], steps[i + d] = steps[i + d], steps[i]
        self.index = i + d
        self.mark_dirty()
        self.refresh()

    def show_form(self):
        for w in self.form.winfo_children():
            w.destroy()
        if self.index is None or not self.data or self.index >= len(self.data["steps"]):
            ttk.Label(self.form, text="Elige un paso.").pack(anchor="w")
            return
        s = self.data["steps"][self.index]
        title, fields = STEPS.get(s.get("do"), (s.get("do"), []))
        self.form.configure(text=f"Paso {self.index + 1}: {title}")
        for key, label, kind, _ in fields:
            ttk.Label(self.form, text=label, wraplength=330).pack(anchor="w", pady=(6, 0))
            if kind == "side":
                var = tk.StringVar(value=s.get(key, "left"))
                box = ttk.Combobox(self.form, state="readonly", values=["left", "right"], textvariable=var, width=10)
                box.pack(anchor="w")
                box.bind("<<ComboboxSelected>>", lambda e, k=key, v=var: self.set_field(k, v.get()))
            elif kind == "image":
                var = tk.StringVar(value=s.get(key, ""))
                box = ttk.Combobox(self.form, state="readonly", values=[""] + sorted(self.images), textvariable=var,
                                   width=26)
                box.pack(anchor="w")
                box.bind("<<ComboboxSelected>>", lambda e, k=key, v=var: self.set_field(k, v.get() or None))
            elif kind == "music":
                # Las pistas de src/music/ (tools/pack-music.py); vacío = parar.
                var = tk.StringVar(value=s.get(key, ""))
                box = ttk.Combobox(self.form, state="readonly", values=[""] + spritelib.list_music(),
                                   textvariable=var, width=26)
                box.pack(anchor="w")
                box.bind("<<ComboboxSelected>>", lambda e, k=key, v=var: self.set_field(k, v.get() or None))
            elif kind == "bool":
                var = tk.BooleanVar(value=bool(s.get(key, True)))
                ttk.Checkbutton(self.form, variable=var,
                                command=lambda k=key, v=var: self.set_field(k, bool(v.get()))).pack(anchor="w")
            elif kind == "text":
                txt = tk.Text(self.form, height=4, width=40, wrap="word")
                txt.insert("1.0", spritelib.tr(s.get(key)) or "")
                txt.pack(anchor="w")
                txt.bind("<KeyRelease>", lambda e, k=key, t=txt: self.set_text(k, t.get("1.0", "end").strip()))
            elif (s.get("do"), key) in TRANSLATED:
                var = tk.StringVar(value=spritelib.tr(s.get(key)) or "")
                ent = ttk.Entry(self.form, textvariable=var, width=28)
                ent.pack(anchor="w")
                ent.bind("<KeyRelease>", lambda e, k=key, v=var: self.set_text(k, v.get()))
            else:
                v = s.get(key)
                var = tk.StringVar(value="" if v is None else f"{v:g}" if isinstance(v, (int, float)) else str(v))
                ent = ttk.Entry(self.form, textvariable=var, width=28)
                ent.pack(anchor="w")
                ent.bind("<KeyRelease>", lambda e, k=key, t=kind, v=var: self.set_typed(k, t, v.get()))

    def set_field(self, key, value):
        s = self.data["steps"][self.index]
        if value in (None, ""):
            s.pop(key, None)
        else:
            s[key] = value
        self.mark_dirty()
        self.steps_list.delete(self.index)
        self.steps_list.insert(self.index, f"{self.index + 1:2}. {step_label(s)}")
        self.steps_list.selection_set(self.index)
        self.draw_preview()

    def set_text(self, key, text):
        """Un texto que se traduce: se guarda en el idioma que se edita."""
        s = self.data["steps"][self.index]
        self.set_field(key, spritelib.set_tr(s.get(key), text))

    def set_typed(self, key, kind, text):
        if kind.startswith("float"):
            text = text.strip().replace(",", ".")
            if not text:
                return self.set_field(key, None)
            try:
                return self.set_field(key, float(text))
            except ValueError:
                return
        self.set_field(key, text)

    # --- Vista previa ----------------------------------------------------------

    def preview_state(self):
        """Estado al llegar al paso elegido, con su texto ya escrito."""
        sim = CutsceneSim(self.data["steps"]).run_to(self.index or 0)
        if sim.step < len(self.data["steps"]) and self.data["steps"][sim.step].get("do") in ("say", "title"):
            sim.update(10)  # el texto entero (y el título) a la vista
        return sim

    def draw_preview(self, sim=None):
        if not self.data:
            return
        sim = sim or self.preview_state()
        img = render(sim, self.images, self.data)
        # Cabe en el lienzo (una pantalla vertical, más pequeña).
        k = min(PREVIEW_W / img.width, PREVIEW_H / img.height, 1)
        if k < 1:
            img = img.resize((int(img.width * k), int(img.height * k)), Image.NEAREST)
        self._photo = ImageTk.PhotoImage(img)
        self.preview.delete("all")
        self.preview.create_image(0, 0, image=self._photo, anchor="nw")

    def play(self):
        if not self.data:
            return
        self.playing = {"sim": CutsceneSim(self.data["steps"]), "t": time.perf_counter(), "wait": 0.0}
        self.after(16, self._tick)

    def _tick(self):
        p = self.playing
        if not p:
            return
        now = time.perf_counter()
        dt, p["t"] = min(0.1, now - p["t"]), now
        sim = p["sim"]
        # Como si se pulsara un botón un segundo después de escribirse cada frase.
        advance = False
        if sim.text is not None and sim.shown >= length(sim.text):
            p["wait"] += dt
            if p["wait"] >= 1.0:
                advance, p["wait"] = True, 0.0
        running = sim.update(dt, advance)
        self.draw_preview(sim)
        if running:
            self.after(16, self._tick)
        else:
            self.playing = None
            self.set_status("Fin de la cinemática")

    def on_close(self):
        if self.dirty and messagebox.askyesno("Cambios sin guardar", "¿Guardar la cinemática antes de salir?"):
            self.save()
        self.destroy()


def main():
    parser = argparse.ArgumentParser(description="Editor de cinemáticas.")
    parser.add_argument("--game", help="carpeta dentro de games/")
    parser.add_argument("--cutscene", help="cinemática a abrir")
    args = parser.parse_args()
    if not spritelib.list_games():
        sys.exit("No hay juegos en games/.")
    CutsceneEditor(args.game, args.cutscene).mainloop()


if __name__ == "__main__":
    main()
