#!/usr/bin/env python3
"""Lanzador gráfico de las herramientas: una ventana con un botón para cada
cosa (jugar, los editores, preparar el juego, generar dibujos, exportar,
crear un juego nuevo, la documentación), sobre el juego que se elija
arriba. Para no tener que escribir órdenes en la terminal.

  tools/launcher.py
  bin/tools/usagi-tools          (compilado: con doble clic, sin terminal, abre esto)

Cada botón lanza la herramienta como un programa aparte, con --game del
juego elegido. Lo que escriben las herramientas sin ventana (empaquetar,
exportar...) sale abajo, en el registro; las que siguen en marcha (el juego,
un editor, el servidor web de la exportación) se ven en la lista "En marcha"
y se pueden parar. Ver docs/tecnica/herramientas.md.
"""

import importlib.util
import queue
import subprocess
import sys
import threading
import tkinter as tk
from pathlib import Path
from tkinter import messagebox, ttk

sys.path.insert(0, str(Path(__file__).resolve().parent))
import spritelib  # noqa: E402

TOOLS = Path(__file__).resolve().parent
ROOT = spritelib.ROOT

# (texto del botón, qué hace, herramienta, argumentos; "{game}" = el juego elegido)
GROUPS = [
    ("Jugar", [
        ("Jugar", "con recarga en vivo: guarda en un editor y el juego cambia", "dev.sh", ["{game}"]),
        ("Jugar con debug", "cajas, coordenadas y estados (F1); opciones con F2", "dev.sh", ["{game}", "--debug"]),
        ("Jugar invencible", "debug y sin que te quiten vidas, para probar niveles", "dev.sh",
         ["{game}", "--debug", "--god"]),
    ]),
    ("Editores", [
        ("Niveles", "suelo, plataformas, enemigos, trampas, la meta...", "level-editor", ["--game", "{game}"]),
        ("Personajes", "el jugador y los enemigos: vidas, velocidad, física", "character-editor", ["--game", "{game}"]),
        ("Animaciones", "los dibujos que se mueven (sprites)", "anim-editor", ["--game", "{game}"]),
        ("Mundos y juego", "salas pegadas, el mapa del mundo y la pestaña Juego", "world-editor", ["--game", "{game}"]),
        ("Cinemáticas", "diálogos, retratos, ilustraciones", "cutscene-editor", ["--game", "{game}"]),
        ("Sonidos", "saltos, disparos, monedas... hechos con números", "sfx-editor", ["--game", "{game}"]),
    ]),
    ("Preparar el juego", [
        ("Empaquetar sprites", "dibujos, baldosas e imágenes -> sprites.png", "pack-sprites", ["--game", "{game}"]),
        ("Preparar la música", "los módulos de tracker -> .ogg", "pack-music", ["--game", "{game}"]),
        ("Hornear las letras", "las fuentes de game.json -> font.png", "fonts", ["--game", "{game}"]),
        ("Generar los sonidos", "los .wav de los sonidos (crea los que falten)", "gen-sfx", ["--game", "{game}"]),
    ]),
    ("Dibujos y música de ejemplo (CC0)", [
        ("Baldosas y decorados", "vuelve a dibujar las baldosas propias", "gen-tiles", ["--game", "{game}"]),
        ("Naves y mar", "los dibujos del matamarcianos", "gen-ships", ["--game", "{game}"]),
        ("Música de ejemplo", "las pistas de demostración", "gen-music", ["--game", "{game}"]),
    ]),
]

# Herramientas que abren su propia ventana: no hace falta esperar a que acaben.
WINDOWED = {"dev.sh", "level-editor", "character-editor", "anim-editor", "world-editor", "cutscene-editor",
            "sfx-editor"}


def command(tool, args):
    """La orden que lanza una herramienta: el .py (o, compilado, el propio
    ejecutable con el nombre de la herramienta) o un script de tools/."""
    if tool.endswith(".sh"):
        return [str(ROOT / "tools" / tool)] + args
    if getattr(sys, "frozen", False):
        return [sys.executable, tool] + args
    return [sys.executable, str(TOOLS / f"{tool}.py")] + args


def load_tool(name, folder=TOOLS):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), folder / f"{name}.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class Launcher(tk.Tk):
    def __init__(self, game=None):
        super().__init__()
        self.title("Herramientas de usagi-core")
        self.geometry("980x780")
        self.minsize(820, 600)
        self.running = []          # [(nombre, Popen)]
        self.lines = queue.Queue()  # lo que escriben los programas (lo leen sus hilos)

        top = ttk.Frame(self, padding=(10, 8))
        top.pack(fill="x")
        ttk.Label(top, text="Juego:", font=("TkDefaultFont", 11, "bold")).pack(side="left")
        self.game_var = tk.StringVar()
        self.game_box = ttk.Combobox(top, state="readonly", textvariable=self.game_var, width=24)
        self.game_box.pack(side="left", padx=6)
        ttk.Button(top, text="Nuevo juego…", command=self.new_game).pack(side="left", padx=4)
        ttk.Button(top, text="Exportar…", command=self.export).pack(side="left", padx=4)
        ttk.Button(top, text="Documentación", command=self.docs).pack(side="left", padx=4)
        self.refresh_games(game)

        body = ttk.Frame(self, padding=(10, 0))
        body.pack(fill="x")
        self.buttons = {}
        for col, (title, items) in enumerate(GROUPS):
            frame = ttk.LabelFrame(body, text=title, padding=6)
            frame.grid(row=0, column=col, sticky="nsew", padx=4, pady=4)
            body.columnconfigure(col, weight=1)
            for label, help_text, tool, args in items:
                b = ttk.Button(frame, text=label, command=lambda lb=label, t=tool, a=args: self.run(lb, t, a))
                b.pack(fill="x", pady=(4, 0))
                ttk.Label(frame, text=help_text, foreground="#666", wraplength=210, justify="left",
                          font=("TkDefaultFont", 8)).pack(fill="x")
                self.buttons[label] = b

        bottom = ttk.Frame(self, padding=10)
        bottom.pack(fill="both", expand=True)
        side = ttk.Frame(bottom)
        side.pack(side="right", fill="y", padx=(8, 0))
        ttk.Label(side, text="En marcha").pack(anchor="w")
        self.running_list = tk.Listbox(side, height=8, width=26)
        self.running_list.pack(fill="y", expand=True)
        ttk.Button(side, text="Parar", command=self.stop_selected).pack(fill="x", pady=4)
        ttk.Label(bottom, text="Registro").pack(anchor="w")
        self.log = tk.Text(bottom, height=14, wrap="word", font=("TkFixedFont", 9), state="disabled")
        scroll = ttk.Scrollbar(bottom, command=self.log.yview)
        self.log.configure(yscrollcommand=scroll.set)
        scroll.pack(side="right", fill="y")
        self.log.pack(fill="both", expand=True)
        self.write("Elige el juego arriba y pulsa un botón. Lo que hagan las herramientas sale aquí.\n")
        self.after(100, self.poll)
        self.protocol("WM_DELETE_WINDOW", self.on_close)

    # --- Juegos ---------------------------------------------------------------

    def refresh_games(self, select=None):
        games = spritelib.list_games()
        self.game_box.configure(values=games)
        if select in games:
            self.game_var.set(select)
        elif self.game_var.get() not in games:
            self.game_var.set(games[0] if games else "")

    # --- Lanzar y registrar ---------------------------------------------------

    def write(self, text):
        self.log.configure(state="normal")
        self.log.insert("end", text)
        self.log.see("end")
        self.log.configure(state="disabled")

    def run(self, label, tool, args, on_done=None):
        """Lanza una herramienta. on_done(código de salida), al terminar."""
        game = self.game_var.get()
        if any("{game}" in a for a in args) and not game:
            messagebox.showinfo("Falta el juego", "Primero crea o elige un juego.")
            return None
        cmd = command(tool, [a.replace("{game}", game) for a in args])
        self.write(f"\n> {label} ({game})\n" if game else f"\n> {label}\n")
        try:
            proc = subprocess.Popen(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    stdin=subprocess.DEVNULL, text=True, bufsize=1)
        except OSError as e:
            self.write(f"  no se pudo lanzar: {e}\n")
            return None
        name = f"{label} ({game})" if game else label
        self.running.append((name, proc))
        self.refresh_running()

        def reader():
            for line in proc.stdout:
                self.lines.put(("line", line))
            proc.wait()
            self.lines.put(("done", (name, proc, on_done)))
        threading.Thread(target=reader, daemon=True).start()
        return proc

    def poll(self):
        """Pasa al registro lo que han escrito los programas (desde el hilo de Tk)."""
        try:
            while True:
                kind, data = self.lines.get_nowait()
                if kind == "line":
                    self.write("  " + data)
                else:
                    name, proc, on_done = data
                    self.running = [(n, p) for n, p in self.running if p is not proc]
                    self.refresh_running()
                    code = proc.returncode
                    self.write(f"  [{name}: terminado]\n" if code in (0, -15) else f"  [{name}: ERROR ({code})]\n")
                    if on_done:
                        on_done(code)
        except queue.Empty:
            pass
        self.after(100, self.poll)

    def refresh_running(self):
        self.running_list.delete(0, "end")
        for name, _ in self.running:
            self.running_list.insert("end", name)

    def stop_selected(self):
        sel = self.running_list.curselection()
        if not sel and len(self.running) == 1:
            sel = (0,)
        for i in sel:
            if i < len(self.running):
                self.running[i][1].terminate()

    def on_close(self):
        if self.running and not messagebox.askyesno(
                "Salir", "Hay cosas en marcha (" + ", ".join(n for n, _ in self.running) + "). ¿Cerrarlas y salir?"):
            return
        for _, p in self.running:
            p.terminate()
        self.destroy()

    def docs(self):
        """La documentación en HTML (scripts/docs-html.py) y abrirla. Se carga
        el script del repositorio y se ejecuta aquí mismo: compilado no hay
        Python para lanzarlo aparte."""
        import webbrowser
        self.write("\n> Documentación\n")
        try:
            dh = load_tool("docs-html", ROOT / "scripts")
            broken = [b for b in dh.build(dh.OUT) if not b[3]]
        except Exception as e:  # noqa: BLE001 (cualquier fallo, al registro)
            self.write(f"  no se pudo generar: {e}\n")
            return
        index = dh.OUT / "index.html"
        self.write(f"  {index.relative_to(ROOT)}" + (f" ({len(broken)} enlaces rotos)" if broken else "") + "\n")
        webbrowser.open(index.as_uri())

    # --- Diálogos -------------------------------------------------------------

    def new_game(self):
        """Lo que pregunta tools/new-game.py, en una ventana."""
        ng = load_tool("new-game")
        win = tk.Toplevel(self)
        win.title("Nuevo juego")
        win.transient(self)
        frm = ttk.Frame(win, padding=12)
        frm.pack(fill="both", expand=True)
        name_var, title_var = tk.StringVar(value="mi_juego"), tk.StringVar(value="Mi juego")
        view_var = tk.StringVar(value=f"side: {ng.VIEWS['side']}")
        size_var = tk.StringVar(value=f"640x360: {ng.SIZES['640x360']}")
        players_var = tk.IntVar(value=1)
        rows = [
            ("Carpeta (minúsculas y _)", ttk.Entry(frm, textvariable=name_var, width=30)),
            ("Título", ttk.Entry(frm, textvariable=title_var, width=30)),
            ("Cómo se juega", ttk.Combobox(frm, state="readonly", textvariable=view_var, width=60,
                                           values=[f"{k}: {v}" for k, v in ng.VIEWS.items()])),
            ("Tamaño de pantalla", ttk.Combobox(frm, state="readonly", textvariable=size_var, width=60,
                                                values=[f"{k}: {v}" for k, v in ng.SIZES.items()])),
            ("Jugadores a la vez", ttk.Spinbox(frm, from_=1, to=4, textvariable=players_var, width=4)),
        ]
        for i, (label, widget) in enumerate(rows):
            ttk.Label(frm, text=label).grid(row=i, column=0, sticky="w", pady=3, padx=(0, 8))
            widget.grid(row=i, column=1, sticky="w", pady=3)

        def create():
            name = name_var.get().strip()
            if not ng.NAME_RE.match(name):
                messagebox.showerror("Nombre no válido", "Solo minúsculas, números y _, empezando por una letra.",
                                     parent=win)
                return
            if (spritelib.GAMES_DIR / name).exists():
                messagebox.showerror("Ya existe", f"Ya hay un juego games/{name}/.", parent=win)
                return
            args = [name, "--title", title_var.get().strip() or name, "--view", view_var.get().split(":")[0],
                    "--size", size_var.get().split(":")[0], "--players", str(players_var.get())]
            win.destroy()

            def done(code):
                if code == 0:
                    self.refresh_games(name)
            self.run("Nuevo juego", "new-game", args, on_done=done)
        ttk.Button(frm, text="Crear", command=create).grid(row=len(rows), column=1, sticky="e", pady=(10, 0))
        return win

    def export(self):
        """Lo que pregunta tools/export.py, en una ventana."""
        if not self.game_var.get():
            messagebox.showinfo("Falta el juego", "Primero crea o elige un juego.")
            return None
        ex = load_tool("export")
        win = tk.Toplevel(self)
        win.title(f"Exportar {self.game_var.get()}")
        win.transient(self)
        frm = ttk.Frame(win, padding=12)
        frm.pack(fill="both", expand=True)
        ttk.Label(frm, text="¿Para dónde?").pack(anchor="w")
        checks = {}
        for dest, text in ex.DESCRIPTIONS.items():
            checks[dest] = tk.BooleanVar(value=dest in ("linux", "web"))
            ttk.Checkbutton(frm, text=f"{dest}: {text}", variable=checks[dest]).pack(anchor="w")
        serve, install = tk.BooleanVar(), tk.BooleanVar()
        ttk.Separator(frm).pack(fill="x", pady=6)
        ttk.Checkbutton(frm, text="Servir la versión web en la red de casa (para la consola o el móvil)",
                        variable=serve).pack(anchor="w")
        ttk.Checkbutton(frm, text="Instalar el APK en la consola conectada por USB", variable=install).pack(anchor="w")

        def go():
            dests = [d for d, v in checks.items() if v.get()]
            if not dests and not serve.get() and not install.get():
                return
            args = ["{game}"] + dests + (["--serve"] if serve.get() else []) + (["--install"] if install.get() else [])
            win.destroy()
            self.run("Exportar", "export", args)
        ttk.Button(frm, text="Exportar", command=go).pack(anchor="e", pady=(10, 0))
        return win


def main():
    import argparse
    parser = argparse.ArgumentParser(description="Lanzador gráfico de las herramientas.")
    parser.add_argument("--game", help="el juego elegido al abrir")
    args = parser.parse_args()
    Launcher(args.game).mainloop()


if __name__ == "__main__":
    main()
