"""Física de los personajes en los editores: sliders por vista y simulación.

La usa tools/character-editor.py (pestaña Física). Los parámetros de cada
comportamiento salen de assets/behaviors.json ("physics": {vista: {clave:
{label, min, max, step, default, unit, help}}}) y se guardan en
src/data/physics/<personaje>.json como {vista: {clave: valor}}.

Las simulaciones deben coincidir con el juego (si cambias uno, cambia el otro):
  - salto: core/platformer.lua (Platformer.move) + core/physics.lua
  - caer y andar: Walker / Guard (entities/enemies/) con Physics.step
  - ondular: Flyer (entities/enemies/flyer.lua)
  - vista desde arriba: velocidad constante en 8 direcciones

Documentación: docs/tecnica/herramientas.md (editor de personajes).
"""

import math
import tkinter as tk
from tkinter import ttk

from PIL import Image, ImageTk

from tkwidgets import NumberSlider, ScrollFrame

DT = 1 / 60
VIEW_LABELS = {"side": "Lateral (side)", "top": "Desde arriba (top)", "autoscroll": "Autoscroll"}


def approach(current, target, max_delta):
    if current < target:
        return min(current + max_delta, target)
    return max(current - max_delta, target)


def simulate_jump(t, hold_time, air_jump=False, dt=DT):
    """Corre hacia la derecha hasta ir a velocidad máxima y salta (como
    Platformer.move). hold_time: segundos con el botón pulsado (math.inf =
    salto completo, 0 = toque). air_jump: en lo más alto, salta otra vez si
    t["air_jumps"] > 0 (doble salto). Devuelve los puntos (x, y_pies) desde el
    salto hasta el aterrizaje (y negativa = arriba) y las medidas."""
    b = {"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "on_ground": True, "coyote": 0.0, "buffer": 0.0, "air": 0}

    def step(jump, held):
        target = t["run_speed"]
        accel = t["air_accel"] if not b["on_ground"] else t["ground_accel"]
        b["vx"] = approach(b["vx"], target, accel * dt)
        if b["on_ground"]:
            b["coyote"] = t["coyote_time"]
            b["air"] = int(t.get("air_jumps", 0))
        else:
            b["coyote"] = max(b["coyote"] - dt, 0)
        b["buffer"] = t["jump_buffer"] if jump else max(b["buffer"] - dt, 0)
        if b["buffer"] > 0 and (b["on_ground"] or b["coyote"] > 0):
            b["vy"] = -t["jump_speed"]
            b["on_ground"] = False
            b["coyote"] = 0
            b["buffer"] = 0
        elif jump and b["air"] > 0:
            b["vy"] = -t["jump_speed"]
            b["air"] -= 1
            b["buffer"] = 0
        if not held and b["vy"] < -t["jump_cut"]:
            b["vy"] = -t["jump_cut"]
        b["vy"] = min(b["vy"] + t["gravity"] * dt, t["max_fall"])
        b["x"] += b["vx"] * dt
        prev = b["y"]
        b["y"] += b["vy"] * dt
        b["on_ground"] = False
        if b["vy"] >= 0 and prev <= 0 <= b["y"]:
            b["y"] = 0.0
            b["vy"] = 0.0
            b["on_ground"] = True
            return True
        return False

    # Carrerilla (no se dibuja): hasta velocidad máxima o 3 s.
    for _ in range(180):
        step(False, False)
        if b["vx"] >= t["run_speed"] - 0.01:
            break
    x0 = b["x"]
    points = [(0.0, 0.0)]
    elapsed = 0.0
    step(True, True)
    points.append((b["x"] - x0, b["y"]))
    used_air = False
    for _ in range(60 * 10):
        elapsed += dt
        again = air_jump and not used_air and b["vy"] >= 0 and t.get("air_jumps", 0) > 0
        used_air = used_air or again
        landed = step(again, elapsed < hold_time or again)
        points.append((b["x"] - x0, b["y"]))
        if landed:
            break
    return {
        "points": points,
        "height": -min(y for _, y in points),
        "airtime": (len(points) - 1) * dt,
        "distance": points[-1][0],
    }


def simulate_fall_walk(t, drop=96, duration=2.5, dt=DT):
    """Enemigo que anda (Walker, Guard): cae desde `drop` px con la gravedad
    del personaje y anda a su velocidad. Puntos (x, y_pies) y medidas."""
    x, y, vy = 0.0, -float(drop), 0.0
    points = [(x, y)]
    land_t = None
    for i in range(int(duration / dt)):
        vy = min(vy + t.get("gravity", 1200) * dt, t.get("max_fall", 600))
        x += t.get("speed", 0) * dt
        y += vy * dt
        if y >= 0:
            y, vy = 0.0, 0.0
            if land_t is None:
                land_t = (i + 1) * dt
        points.append((x, y))
    return {"points": points, "fall_time": land_t or duration}


def simulate_wave(t, duration=4.0, dt=DT):
    """Volador (Flyer): avanza a su velocidad y ondula en vertical."""
    pts = []
    for i in range(int(duration / dt) + 1):
        tt = i * dt
        pts.append((t.get("speed", 0) * tt, -t.get("amplitude", 0) * math.sin(tt * t.get("wave_speed", 0)) - 60))
    return {"points": pts}


class PhysicsPanel(ttk.Frame):
    """Sliders de física por vista (una subpestaña cada una) con su
    simulación. on_change() se llama al mover cualquier slider."""

    def __init__(self, parent, on_change=None):
        super().__init__(parent)
        self.on_change = on_change
        self.behavior = {}
        self.data = {}
        self.size = (40, 100)
        self.stats = {}
        self.sprite_cb = None
        self.vars, self.sliders, self.canvases, self.texts = {}, {}, {}, {}
        self.views = []
        self.sim_t = 0.0
        self._photos = {}
        self.notebook = ttk.Notebook(self)
        self.notebook.pack(fill="both", expand=True)
        self.empty = ttk.Label(self, text="Este comportamiento no tiene física.", foreground="#777")

    # --- Datos ---------------------------------------------------------------

    def load(self, behavior, data, size, stats=None, sprite_cb=None):
        """behavior: entrada de behaviors.json; data: {vista: {...}} del archivo;
        size: (w, h) de la caja; stats: los del personaje (p. ej. charge_time);
        sprite_cb(pose) -> (imagen de la celda, anchor_x, foot_y) o None."""
        self.behavior = behavior
        self.size = size
        self.stats = stats or {}
        self.sprite_cb = sprite_cb
        fields = behavior.get("physics", {})
        self.data = {view: {k: (data.get(view, {}).get(k, f["default"])) for k, f in fs.items()}
                     for view, fs in fields.items()}
        self._build(fields)

    def set_size(self, size, stats=None):
        self.size = size
        if stats is not None:
            self.stats = stats

    def get_data(self):
        """{vista: {clave: valor}} con solo las vistas y claves del comportamiento."""
        return {view: dict(values) for view, values in self.data.items()}

    def reset_view(self, view):
        for key, f in self.behavior.get("physics", {}).get(view, {}).items():
            self.vars[(view, key)].set(f["default"])
            self._changed(view, key)

    # --- Interfaz ------------------------------------------------------------

    def _build(self, fields):
        for tab in self.notebook.tabs():
            self.notebook.forget(tab)
        for child in list(self.notebook.winfo_children()):
            child.destroy()
        self.vars, self.sliders, self.canvases, self.texts = {}, {}, {}, {}
        self.views = list(fields)
        if not fields:
            self.notebook.pack_forget()
            self.empty.pack(anchor="w", pady=20)
            return
        self.empty.pack_forget()
        self.notebook.pack(fill="both", expand=True)
        for view, fs in fields.items():
            page = ttk.Frame(self.notebook, padding=6)
            self.notebook.add(page, text=f"  {VIEW_LABELS.get(view, view)}  ")
            scroll = ScrollFrame(page, width=560)
            scroll.pack(side="left", fill="y")
            grid = ttk.Frame(scroll.inner)
            grid.pack(fill="x")
            for row, (key, f) in enumerate(fs.items()):
                var = tk.DoubleVar(value=self.data[view][key])
                self.vars[(view, key)] = var
                ttk.Label(grid, text=f.get("label", key), width=24).grid(row=row * 2, column=0, sticky="w")
                s = NumberSlider(grid, var, f["min"], f["max"], f["step"], length=220,
                                 command=lambda v=view, k=key: self._changed(v, k))
                s.grid(row=row * 2, column=1, sticky="we")
                self.sliders[(view, key)] = s
                ttk.Label(grid, text=f.get("unit", ""), width=6).grid(row=row * 2, column=2, sticky="w")
                ttk.Label(grid, text=f.get("help", ""), foreground="#777", wraplength=340).grid(
                    row=row * 2 + 1, column=0, columnspan=3, sticky="w", pady=(0, 4))
            ttk.Button(scroll.inner, text="Valores por defecto",
                       command=lambda v=view: self.reset_view(v)).pack(anchor="w", pady=8)
            right = ttk.Frame(page)
            right.pack(side="left", fill="both", expand=True, padx=(10, 0))
            c = tk.Canvas(right, background="#20242c", highlightthickness=0, width=520, height=360)
            c.pack(fill="both", expand=True)
            self.canvases[view] = c
            txt = ttk.Label(right, text="", justify="left", font=("TkFixedFont", 10))
            txt.pack(anchor="w", pady=6)
            self.texts[view] = txt

    def _changed(self, view, key):
        f = self.behavior["physics"][view][key]
        value = self.vars[(view, key)].get()
        self.data[view][key] = int(round(value)) if f["step"] >= 1 else round(value, 3)
        if self.on_change:
            self.on_change()

    def current_view(self):
        if not self.views:
            return None
        try:
            return self.views[self.notebook.index("current")]
        except tk.TclError:
            return self.views[0]

    # --- Simulación ----------------------------------------------------------

    def tick(self, dt):
        self.sim_t += dt
        view = self.current_view()
        if view:
            self.draw(view)

    def draw(self, view):
        c = self.canvases[view]
        c.delete("all")
        cw, ch = c.winfo_width(), c.winfo_height()
        if cw < 50:
            return
        t = self.data[view]
        if "jump_speed" in t:
            self._draw_jump(c, view, t, cw, ch)
        elif "amplitude" in t:
            self._draw_path(c, view, simulate_wave(t)["points"], cw, ch, "fly",
                            "Simulación: avanza y ondula",
                            f"Ondulación: {2 * t.get('amplitude', 0):.0f} px de alto, "
                            f"una vuelta cada {2 * math.pi / max(t.get('wave_speed', 0.01), 0.01):.1f} s\n"
                            f"Velocidad: {t.get('speed', 0):.0f} px/s = "
                            f"{t.get('speed', 0) / 32:.1f} baldosas de 32 px por segundo")
        elif "gravity" in t:
            res = simulate_fall_walk(t)
            extra = ""
            if "charge_speed" in t:
                charge = t["charge_speed"] * self.stats.get("charge_time", 0.9)
                extra = f"\nEmbestida: {t['charge_speed']:.0f} px/s × {self.stats.get('charge_time', 0.9):.2f} s = {charge:.0f} px"
            self._draw_path(c, view, res["points"], cw, ch, "walk",
                            "Simulación: cae desde 3 baldosas y anda",
                            f"Caída de 96 px: {res['fall_time']:.2f} s · "
                            f"velocidad: {t.get('speed', 0):.0f} px/s = {t.get('speed', 0) / 32:.1f} baldosas/s" + extra)
        else:
            speed = t.get("speed", 0)
            pts = [(speed * i * DT, 0.0) for i in range(61)]
            self._draw_path(c, view, pts, cw, ch, "run" if view == "top" else "walk",
                            "Simulación: lo que recorre en 1 segundo",
                            f"Velocidad: {speed:.0f} px/s = {speed / 32:.1f} baldosas de 32 px por segundo")

    def _frame(self, c, scale, pose, x0, y0, x1, y1, key):
        """Sprite del personaje (si lo hay) o la caja, en el rectángulo dado."""
        drew = False
        sprite = self.sprite_cb(pose) if self.sprite_cb else None
        if sprite:
            img, ax, ay = sprite
            size = max(1, int(img.width * scale))
            if size > 4:
                photo = ImageTk.PhotoImage(img.resize((size, size), Image.NEAREST))
                self._photos[key] = photo
                c.create_image((x0 + x1) / 2 - ax * scale, y1 - ay * scale, image=photo, anchor="nw")
                drew = True
        c.create_rectangle(x0, y0, x1, y1, outline="#50dcff", width=1 if drew else 2)

    def _grid(self, c, ox, gy, scale, cw):
        step = 32 * scale
        if step > 6:
            x = ox % step
            while x < cw:
                c.create_line(x, 0, x, gy, fill="#2c313b")
                x += step
            y = gy
            while y > 0:
                c.create_line(0, y, cw, y, fill="#2c313b")
                y -= step
        c.create_line(0, gy, cw, gy, fill="#9a7b4f", width=3)

    def _draw_path(self, c, view, pts, cw, ch, pose, title, text):
        w, h = self.size
        xs = [x for x, _ in pts] or [0]
        ys = [y for _, y in pts] or [0]
        world_w = max(xs) + w * 3
        world_h = max(-min(ys) + h * 1.3, h * 2)
        scale = min((cw - 40) / max(world_w, 1), (ch - 60) / max(world_h, 1))
        ox, gy = 20 + w * scale, ch - 30
        self._grid(c, ox, gy, scale, cw)
        sp = [(ox + (x + w / 2) * scale, gy + y * scale) for x, y in pts]
        for i in range(0, len(sp) - 1, 2):
            c.create_line(*sp[i], *sp[i + 1], fill="#2ee59d", width=2)
        dur = len(pts) * DT + 0.5
        i = min(int((self.sim_t % dur) / DT), len(pts) - 1)
        px, py = pts[i]
        self._frame(c, scale, pose, ox + px * scale, gy + (py - h) * scale, ox + (px + w) * scale, gy + py * scale, view)
        c.create_text(12, 12, anchor="nw", fill="#ddd", font=("TkDefaultFont", 11, "bold"), text=title)
        c.create_text(cw - 12, 12, anchor="ne", fill="#888", text="cuadrícula de 32 px · caja de colisión en azul")
        self.texts[view].configure(text=text)

    def _draw_jump(self, c, view, t, cw, ch):
        w, h = self.size
        full = simulate_jump(t, math.inf)
        short = simulate_jump(t, 0)
        double = simulate_jump(t, math.inf, air_jump=True) if t.get("air_jumps", 0) > 0 else None
        runs = [r for r in (short, full, double) if r]
        world_w = max(r["distance"] for r in runs) + w * 3
        world_h = max(max(r["height"] for r in runs) + h * 1.3, h * 2)
        scale = min((cw - 40) / world_w, (ch - 60) / world_h)
        ox, gy = 20 + w * scale, ch - 30
        self._grid(c, ox, gy, scale, cw)

        def to_screen(x, y):
            return ox + x * scale, gy + y * scale

        for res, color in ((short, "#ff9f43"), (full, "#2ee59d"), (double, "#c38bff")):
            if not res:
                continue
            pts = [to_screen(x + w / 2, y) for x, y in res["points"]]
            for i in range(0, len(pts) - 1, 2):
                c.create_line(*pts[i], *pts[i + 1], fill=color, width=2)
            apex_i = min(range(len(res["points"])), key=lambda i: res["points"][i][1])
            axp, ayp = res["points"][apex_i]
            x0, y0 = to_screen(axp, ayp - h)
            x1, y1 = to_screen(axp + w, ayp)
            c.create_rectangle(x0, y0, x1, y1, outline=color, dash=(3, 2))
            c.create_text(x1 + 8, y1, anchor="w", fill=color, text=f"{res['height']:.0f} px")

        # Muñeco recorriendo el salto (el doble, si lo hay) en bucle.
        main = double or full
        pts = main["points"]
        dur = main["airtime"] + 0.6
        i = min(int((self.sim_t % dur) * 60), len(pts) - 1)
        px, py = pts[i]
        rising = i + 1 < len(pts) and pts[i + 1][1] < py
        pose = "idle" if i == len(pts) - 1 else ("jump" if rising else "fall")
        x0, y0 = to_screen(px, py - h)
        x1, y1 = to_screen(px + w, py)
        self._frame(c, scale, pose, x0, y0, x1, y1, view)

        c.create_text(12, 12, anchor="nw", fill="#ddd", font=("TkDefaultFont", 11, "bold"),
                      text="Simulación: corre a la derecha y salta")
        c.create_text(12, 32, anchor="nw", fill="#2ee59d", text="■ manteniendo el botón (salto completo)")
        c.create_text(12, 50, anchor="nw", fill="#ff9f43", text="■ con un toque (salto corto)")
        if double:
            c.create_text(12, 68, anchor="nw", fill="#c38bff", text="■ con doble salto en lo más alto")
        c.create_text(cw - 12, 12, anchor="ne", fill="#888", text="cuadrícula de 32 px · caja de colisión en azul")

        accel_time = t["run_speed"] / max(t["ground_accel"], 1)
        stop_time = t["run_speed"] / max(t["ground_decel"], 1)
        lines = [
            f"Salto completo: {full['height']:6.0f} px de alto ({full['height'] / max(h, 1):.2f} veces su altura), "
            f"{full['airtime']:.2f} s en el aire, {full['distance']:.0f} px de largo",
            f"Salto corto:    {short['height']:6.0f} px de alto, {short['airtime']:.2f} s en el aire, "
            f"{short['distance']:.0f} px de largo",
        ]
        if double:
            lines.append(f"Doble salto:    {double['height']:6.0f} px de alto, {double['distance']:.0f} px de largo")
        lines += [
            f"Fórmula: altura ≈ impulso² / (2 × gravedad) = {t['jump_speed']:.0f}² / {2 * t['gravity']:.0f} = "
            f"{t['jump_speed'] ** 2 / (2 * max(t['gravity'], 1)):.0f} px",
            f"Arranque: {accel_time:.2f} s hasta {t['run_speed']:.0f} px/s · frenada: {stop_time:.2f} s · "
            f"baldosas de 32 px saltables: {int(max(r['height'] for r in runs) // 32)}",
        ]
        self.texts[view].configure(text="\n".join(lines))
