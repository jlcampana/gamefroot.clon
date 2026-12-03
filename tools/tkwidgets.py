"""Widgets de Tkinter compartidos por los editores (tools/anim-editor.py y
tools/level-editor.py). Ver docs/tecnica/herramientas.md."""

import math
import tkinter as tk
from tkinter import ttk


# --- Slider con caja numérica ---------------------------------------------------

class NumberSlider(ttk.Frame):
    """Slider y, al lado, una caja para escribir el número directamente.

    Los dos comparten la variable: mover el slider cambia la caja y escribir
    en la caja (Intro, o al salir de ella) mueve el slider. Al entrar en la
    caja se selecciona su texto, así lo que escribas lo sustituye. Un valor
    fuera del rango se ajusta al mínimo o al máximo."""

    def __init__(self, parent, variable, from_, to, resolution=1, length=240, command=None):
        super().__init__(parent)
        self.var = variable
        self.resolution = resolution
        self.command = command
        self.from_, self.to = from_, to
        self.scale = tk.Scale(self, from_=from_, to=to, resolution=resolution, orient="horizontal",
                              showvalue=False, length=length, variable=variable,
                              command=lambda _v: self._changed())
        self.scale.pack(side="left", fill="x", expand=True)
        self.text = tk.StringVar(value=self._fmt(variable.get()))
        self.entry = ttk.Spinbox(self, from_=-1e9, to=1e9, increment=resolution, width=8,
                                 textvariable=self.text, command=self._typed)
        self.entry.pack(side="left", padx=(4, 0))
        self.entry.bind("<Return>", lambda e: self._typed())
        self.entry.bind("<KP_Enter>", lambda e: self._typed())
        self.entry.bind("<FocusOut>", lambda e: self._typed())
        self.entry.bind("<FocusIn>", lambda e: self.after_idle(self._select_all))
        self.entry.bind("<Control-a>", lambda e: (self._select_all(), "break")[1])
        variable.trace_add("write", lambda *a: self._sync_text())

    def _fmt(self, v):
        try:
            v = float(v)
        except (TypeError, ValueError):
            return "0"
        if self.resolution >= 1:
            return str(int(round(v)))
        decimals = max(0, -int(math.floor(math.log10(self.resolution))))
        return f"{v:.{decimals}f}"

    def _sync_text(self):
        try:
            self.text.set(self._fmt(self.var.get()))
        except tk.TclError:
            pass

    def _select_all(self):
        self.entry.selection_range(0, "end")
        self.entry.icursor("end")

    def _typed(self):
        raw = self.text.get().strip().replace(",", ".")
        try:
            value = float(raw)
        except ValueError:
            self._sync_text()   # texto no numérico: se restaura el valor
            return
        value = min(max(value, self.from_), self.to)
        self.var.set(value)
        self._sync_text()
        self._changed()

    def _changed(self):
        if self.command:
            self.command()


class ScrollFrame(ttk.Frame):
    """Marco con barra de desplazamiento vertical (y rueda del ratón)."""

    def __init__(self, parent, width=600):
        super().__init__(parent)
        self.canvas = tk.Canvas(self, highlightthickness=0, width=width)
        bar = ttk.Scrollbar(self, orient="vertical", command=self.canvas.yview)
        self.inner = ttk.Frame(self.canvas)
        self.inner.bind("<Configure>", lambda e: self.canvas.configure(scrollregion=self.canvas.bbox("all")))
        self.canvas.create_window((0, 0), window=self.inner, anchor="nw")
        self.canvas.configure(yscrollcommand=bar.set)
        self.canvas.pack(side="left", fill="both", expand=True)
        bar.pack(side="left", fill="y")
        for seq, delta in (("<Button-4>", -1), ("<Button-5>", 1)):
            self.inner.bind_all(seq, lambda e, d=delta: self._wheel(e, d), add="+")
        self.inner.bind_all("<MouseWheel>", lambda e: self._wheel(e, -1 if e.delta > 0 else 1), add="+")

    def _wheel(self, event, delta):
        # Solo si el ratón está encima de este marco.
        w = self.winfo_containing(event.x_root, event.y_root)
        while w is not None and w is not self:
            w = w.master
        if w is self:
            self.canvas.yview_scroll(delta, "units")


# --- Idioma que se edita ----------------------------------------------------------

class LangPicker(ttk.Frame):
    """"Idioma: [Español]" para los editores de textos (spritelib.EDIT_LANG).
    Con un solo idioma en el juego, no se ve. on_change() vuelve a cargar los
    campos de texto. refresh() después de cambiar de juego."""

    def __init__(self, parent, on_change):
        super().__init__(parent)
        import spritelib
        self.lib = spritelib
        self.on_change = on_change
        ttk.Label(self, text="Idioma:").pack(side="left")
        self.var = tk.StringVar()
        self.box = ttk.Combobox(self, state="readonly", textvariable=self.var, width=12)
        self.box.pack(side="left", padx=4)
        self.box.bind("<<ComboboxSelected>>", self._picked)
        self.codes = []

    def refresh(self):
        default, langs = self.lib.game_langs()
        self.codes = langs
        self.box["values"] = [self.lib.LANG_NAMES.get(c, c) for c in langs]
        cur = self.lib.edit_lang()
        if cur not in langs:
            self.lib.EDIT_LANG = None
            cur = default
        self.var.set(self.lib.LANG_NAMES.get(cur, cur))
        self.visible = len(langs) > 1

    def _picked(self, _event=None):
        i = self.box.current()
        if 0 <= i < len(self.codes):
            self.lib.EDIT_LANG = self.codes[i]
            self.on_change()

