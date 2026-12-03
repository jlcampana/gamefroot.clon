#!/usr/bin/env python3
"""Editor de efectos de sonido: retocar los sonidos del juego o hacer
nuevos, al estilo de sfxr. Ver docs/tecnica/sonidos.md.

Cada sonido es un JSON de parámetros en games/<juego>/assets/sfx/ (el
sintetizador está en tools/sfxlib.py) y, al guardar, su .wav en
games/<juego>/src/sfx/, que es lo que suena en el juego con sfx.play.

  tools/sfx-editor.py [--game game_poc] [--sound jump]

- Presets: un sonido nuevo del tipo elegido (moneda, disparo, explosión...),
  distinto cada vez.
- Parecido: cambia un poco todos los números (para probar variaciones).
- Escuchar: con el reproductor que haya en el sistema (paplay, pw-play,
  aplay o afplay). Sin ninguno, avisa (se puede escuchar en el juego).
"""

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import tkinter as tk
    from tkinter import messagebox, simpledialog, ttk
    import sfxlib
    import spritelib
    from tkwidgets import NumberSlider
except ImportError as e:  # pragma: no cover
    sys.exit(f"Falta una dependencia ({e}). Ejecuta: scripts/install-deps.sh sfx-editor")

NAME_RE = re.compile(r"^[a-z0-9_]+$")

PRESET_NAMES = {"coin": "Moneda", "shoot": "Disparo", "explosion": "Explosión", "powerup": "Mejora",
                "hit": "Golpe", "jump": "Salto", "blip": "Pitido"}
WAVE_NAMES = {"square": "cuadrada", "saw": "sierra", "triangle": "triángulo", "sine": "seno", "noise": "ruido"}

# (parámetro, texto, paso, unidad)
SLIDERS = [
    ("freq", "Tono al empezar", 1, "Hz"),
    ("slide", "Sube o baja el tono", 0.05, "oct/s"),
    ("min_freq", "Tono mínimo", 1, "Hz"),
    ("duty", "Ancho del pulso (cuadrada)", 0.01, ""),
    ("duty_sweep", "Cambio del ancho", 0.01, "/s"),
    ("attack", "Ataque", 0.005, "s"),
    ("sustain", "Mantenimiento", 0.005, "s"),
    ("punch", "Golpe al empezar", 0.01, ""),
    ("decay", "Caída", 0.005, "s"),
    ("vib_depth", "Vibrato: cuánto", 0.01, ""),
    ("vib_speed", "Vibrato: rapidez", 0.5, "/s"),
    ("arp_mult", "Salto de tono: por cuánto", 0.01, "x"),
    ("arp_time", "Salto de tono: cuándo", 0.005, "s"),
    ("lowpass", "Filtro (1 = sin filtro)", 0.01, ""),
    ("volume", "Volumen", 0.01, ""),
    ("repeat", "Repeticiones", 1, "veces"),
]


def player_command():
    """El primer reproductor de sonido que haya en el sistema (o None)."""
    for cmd in (["paplay"], ["pw-play"], ["aplay", "-q"], ["afplay"]):
        if shutil.which(cmd[0]):
            return cmd
    return None


class SfxEditor(tk.Tk):
    def __init__(self, game=None, sound=None):
        super().__init__()
        self.title("Editor de sonidos")
        self.geometry("1150x720")
        self.params = None
        self.name = None
        self.dirty = False
        self.loading = False
        self._build()
        games = spritelib.list_games()
        self.game_box.configure(values=games)
        self.select_game(game or (games[0] if games else None), sound)

    # --- Interfaz ------------------------------------------------------------

    def _build(self):
        bar = ttk.Frame(self, padding=6)
        bar.pack(fill="x")
        ttk.Label(bar, text="Juego:").pack(side="left")
        self.game_box = ttk.Combobox(bar, state="readonly", width=14)
        self.game_box.pack(side="left", padx=(2, 10))
        self.game_box.bind("<<ComboboxSelected>>", lambda e: self.select_game(self.game_box.get()))
        ttk.Label(bar, text="Sonido:").pack(side="left")
        self.sound_box = ttk.Combobox(bar, state="readonly", width=16)
        self.sound_box.pack(side="left", padx=(2, 10))
        self.sound_box.bind("<<ComboboxSelected>>", lambda e: self.select_sound(self.sound_box.get()))
        for text, cmd in (("Nuevo…", self.new_sound), ("Guardar (Ctrl+S)", self.save), ("Escuchar (espacio)", self.play)):
            ttk.Button(bar, text=text, command=cmd).pack(side="left", padx=3)
        self.status = ttk.Label(bar, text="", foreground="#555")
        self.status.pack(side="left", padx=10)
        self.bind("<Control-s>", lambda e: self.save())
        self.bind("<space>", lambda e: self.play())

        body = ttk.Frame(self, padding=6)
        body.pack(fill="both", expand=True)
        left = ttk.LabelFrame(body, text="Empezar de", padding=6)
        left.pack(side="left", fill="y")
        for kind, label in PRESET_NAMES.items():
            ttk.Button(left, text=label, width=14, command=lambda k=kind: self.apply_preset(k)).pack(pady=2)
        ttk.Separator(left).pack(fill="x", pady=6)
        ttk.Button(left, text="Parecido", width=14, command=self.mutate).pack(pady=2)
        ttk.Button(left, text="El de partida", width=14, command=self.reset_sound).pack(pady=2)

        mid = ttk.LabelFrame(body, text="Cómo suena", padding=6)
        mid.pack(side="left", fill="y", padx=6)
        wf = ttk.Frame(mid)
        wf.pack(anchor="w", pady=(0, 6))
        ttk.Label(wf, text="Onda", width=24).pack(side="left")
        self.wave_var = tk.StringVar(value="square")
        for w in sfxlib.WAVES:
            ttk.Radiobutton(wf, text=WAVE_NAMES[w], value=w, variable=self.wave_var,
                            command=self.on_change).pack(side="left")
        self.vars = {}
        for key, label, step, unit in SLIDERS:
            r = ttk.Frame(mid)
            r.pack(anchor="w", fill="x")
            ttk.Label(r, text=label, width=24).pack(side="left")
            lo, hi = sfxlib.RANGES[key]
            var = tk.DoubleVar(value=sfxlib.DEFAULTS[key])
            self.vars[key] = var
            NumberSlider(r, var, lo, hi, step, length=200, command=self.on_change).pack(side="left")
            ttk.Label(r, text=unit, width=6).pack(side="left")

        right = ttk.LabelFrame(body, text="La onda", padding=6)
        right.pack(side="left", fill="both", expand=True)
        self.canvas = tk.Canvas(right, background="#1d2b53", highlightthickness=0, height=260)
        self.canvas.pack(fill="both", expand=True)
        self.canvas.bind("<Configure>", lambda e: self.draw_wave())
        self.info = ttk.Label(right, text="", foreground="#555", wraplength=380, justify="left")
        self.info.pack(anchor="w", pady=6)

    def set_status(self, text):
        self.status.configure(text=text)

    # --- Datos ---------------------------------------------------------------

    def sfx_dir(self):
        return spritelib.GAME_DIR / "assets/sfx"

    def out_dir(self):
        return spritelib.GAME_DIR / "src/sfx"

    def list_sounds(self):
        d = self.sfx_dir()
        return sorted(p.stem for p in d.glob("*.json")) if d.is_dir() else []

    def select_game(self, game, sound=None):
        if not game:
            return
        spritelib.use_game(game)
        self.game_box.set(game)
        sounds = self.list_sounds()
        self.sound_box.configure(values=sounds)
        if sound in sounds or sounds:
            self.select_sound(sound if sound in sounds else sounds[0])
        else:
            self.set_status("Este juego no tiene sonidos: tools/gen-sfx.py --game " + game)

    def select_sound(self, name):
        self.name = name
        self.sound_box.set(name)
        self.params = sfxlib.params(json.loads((self.sfx_dir() / f"{name}.json").read_text()))
        self.load_into_ui()
        self.dirty = False
        self.update_title()

    def load_into_ui(self):
        self.loading = True
        try:
            self.wave_var.set(self.params["wave"])
            for key, var in self.vars.items():
                var.set(self.params[key])
        finally:
            self.loading = False
        self.draw_wave()

    def on_change(self):
        if self.loading or self.params is None:
            return
        self.params["wave"] = self.wave_var.get()
        for key, var in self.vars.items():
            v = var.get()
            self.params[key] = int(round(v)) if key == "repeat" else round(v, 4)
        self.dirty = True
        self.update_title()
        self.draw_wave()

    def apply_preset(self, kind):
        import random
        self.params = sfxlib.params(sfxlib.preset(kind, random.randrange(1 << 30)))
        self.load_into_ui()
        self.dirty = True
        self.update_title()
        self.play()

    def mutate(self):
        import random
        self.params = sfxlib.params(sfxlib.mutate(self.params, 0.06, random.randrange(1 << 30)))
        self.load_into_ui()
        self.dirty = True
        self.update_title()
        self.play()

    def reset_sound(self):
        """Vuelve al sonido de partida (si es uno de los que pide el código)."""
        import importlib.util
        spec = importlib.util.spec_from_file_location("gen_sfx", Path(__file__).resolve().parent / "gen-sfx.py")
        gen = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(gen)
        if self.name not in gen.SOUNDS:
            self.set_status(f"{self.name} no es de los de partida")
            return
        self.params = sfxlib.params(gen.starting(self.name))
        self.load_into_ui()
        self.dirty = True
        self.update_title()

    def save(self):
        if not self.name:
            return False
        self.sfx_dir().mkdir(parents=True, exist_ok=True)
        (self.sfx_dir() / f"{self.name}.json").write_text(json.dumps(self.params, indent=2) + "\n")
        sfxlib.write_wav(self.out_dir() / f"{self.name}.wav", sfxlib.render(self.params))
        self.dirty = False
        self.update_title()
        self.set_status(f"Guardado {self.name} (assets/sfx/{self.name}.json y src/sfx/{self.name}.wav)")
        return True

    def new_sound(self):
        name = simpledialog.askstring("Nuevo sonido", "Nombre (a-z, 0-9 y _; es el de sfx.play):", parent=self)
        if not name:
            return
        if not NAME_RE.match(name):
            messagebox.showerror("Nombre no válido", "Solo letras minúsculas, números y _.")
            return
        self.create_sound(name)

    def create_sound(self, name, kind="blip"):
        self.name = name
        self.params = sfxlib.params(sfxlib.preset(kind, 1))
        self.save()
        self.sound_box.configure(values=self.list_sounds())
        self.sound_box.set(name)
        self.load_into_ui()

    def update_title(self):
        self.title(f"{'*' if self.dirty else ''}Editor de sonidos — {spritelib.GAME or ''} / {self.name or ''}")

    # --- Escuchar y dibujar ------------------------------------------------------

    def play(self):
        if self.params is None:
            return False
        cmd = player_command()
        if not cmd:
            self.set_status("No hay reproductor de sonido (paplay, pw-play, aplay): pruébalo en el juego")
            return False
        tmp = Path(tempfile.gettempdir()) / "usagi-sfx-editor.wav"
        sfxlib.write_wav(tmp, sfxlib.render(self.params))
        subprocess.Popen(cmd + [str(tmp)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True

    def draw_wave(self):
        c = self.canvas
        c.delete("all")
        if self.params is None:
            return
        w, h = max(c.winfo_width(), 50), max(c.winfo_height(), 50)
        samples = sfxlib.render(self.params)
        n = len(samples)
        step = max(1, n // w)
        mid = h / 2
        c.create_line(0, mid, w, mid, fill="#5f574f")
        for x in range(min(w, n // step)):
            seg = samples[x * step:(x + 1) * step] or [0]
            c.create_line(x, mid - max(seg) * mid * 0.95, x, mid - min(seg) * mid * 0.95 + 1, fill="#29adff")
        self.info.configure(text=f"Dura {sfxlib.duration(self.params):.2f} s. Suena en el juego con "
                                 f"sfx.play(\"{self.name}\").")


def main():
    parser = argparse.ArgumentParser(description="Editor de efectos de sonido.")
    parser.add_argument("--game", help="carpeta dentro de games/")
    parser.add_argument("--sound", help="sonido a abrir (su nombre)")
    args = parser.parse_args()
    app = SfxEditor(game=args.game, sound=args.sound)
    app.mainloop()


if __name__ == "__main__":
    main()
