#!/usr/bin/env python3
"""Lanzador de todas las herramientas de usagi-core en un solo programa. Es
lo que compila scripts/build-tools.sh: un único ejecutable (con Python,
Pillow y Tk dentro) en vez de uno por herramienta, que ocuparían diez veces
más. Ver docs/tecnica/herramientas.md, "Herramientas compiladas".

Uso:
  usagi-tools level-editor [argumentos]     # cualquier herramienta, con sus argumentos
  usagi-tools --list                        # las que hay
  usagi-tools                               # desde una terminal: menú para elegir la herramienta;
                                            # con doble clic (sin terminal): el lanzador gráfico
  level-editor [argumentos]                 # un enlace con el nombre de la herramienta
                                            # (los crea build-tools.sh) hace lo mismo

Sin compilar también funciona: python3 tools/usagi_tools.py level-editor.
"""

# Todo lo que importan las herramientas, importado aquí para que PyInstaller
# lo meta en el ejecutable (solo analiza este archivo; las herramientas van
# dentro como código fuente y se cargan al pedirlas).
import argparse  # noqa: F401
import copy  # noqa: F401
import functools  # noqa: F401
import hashlib  # noqa: F401
import html  # noqa: F401
import http.server  # noqa: F401
import importlib.util  # noqa: F401
import json  # noqa: F401
import math  # noqa: F401
import os  # noqa: F401
import queue  # noqa: F401
import random  # noqa: F401
import re  # noqa: F401
import runpy
import shutil  # noqa: F401
import socket  # noqa: F401
import struct  # noqa: F401
import tempfile  # noqa: F401
import threading  # noqa: F401
import subprocess  # noqa: F401
import sys
import time  # noqa: F401
import unicodedata  # noqa: F401
import tkinter  # noqa: F401
import urllib.request  # noqa: F401
import wave  # noqa: F401
import webbrowser  # noqa: F401
import zipfile  # noqa: F401
from pathlib import Path
from tkinter import colorchooser, filedialog, messagebox, simpledialog, ttk  # noqa: F401

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, ImageTk  # noqa: F401

TOOLS = {
    "launcher": "lanzador gráfico: un botón para cada herramienta",
    "level-editor": "editor de niveles",
    "character-editor": "editor de personajes",
    "anim-editor": "editor de animaciones",
    "world-editor": "editor de mundos (y data/game.json)",
    "cutscene-editor": "editor de cinemáticas",
    "pack-sprites": "empaqueta sprites, elementos, imágenes y fuentes extra",
    "pack-music": "prepara la música (necesita ffmpeg con libopenmpt para los módulos)",
    "fonts": "hornea las fuentes del juego (necesita bin/usagi)",
    "gen-tiles": "dibuja las baldosas y decorados propios",
    "gen-ships": "dibuja las naves y el fondo del matamarcianos",
    "gen-music": "genera las pistas de música de demostración",
    "gen-sfx": "genera los efectos de sonido (CC0) del juego",
    "sfx-editor": "editor de efectos de sonido",
    "export": "exporta un juego (Linux/Steam Deck, web, Android, Linux ARM...)",
    "new-game": "crea un juego nuevo en games/ (pregunta con menús)",
}


def tools_dir():
    """Donde están los .py de las herramientas: dentro del ejecutable
    (PyInstaller los descomprime en sys._MEIPASS) o junto a este archivo."""
    if getattr(sys, "frozen", False):
        return Path(getattr(sys, "_MEIPASS")) / "tools"
    return Path(__file__).resolve().parent


def main():
    me = Path(sys.argv[0]).name
    for ext in (".exe", ".py"):
        me = me.removesuffix(ext)
    if me in TOOLS:
        name, args = me, sys.argv[1:]
    elif len(sys.argv) > 1 and sys.argv[1] in TOOLS:
        name, args = sys.argv[1], sys.argv[2:]
    elif len(sys.argv) == 1 and sys.stdin.isatty() and sys.stdout.isatty():
        sys.path.insert(0, str(tools_dir()))
        import menu
        name, args = menu.choose("¿Qué herramienta?", list(TOOLS.items())), []
    elif len(sys.argv) == 1:
        name, args = "launcher", []   # sin terminal (doble clic): el lanzador gráfico
    else:
        print(__doc__.split("\n\n")[1])
        print("Herramientas:")
        for n, text in TOOLS.items():
            print(f"  {n:18} {text}")
        sys.exit(0 if "--list" in sys.argv or "-h" in sys.argv or "--help" in sys.argv else 2)
    base = tools_dir()
    sys.path.insert(0, str(base))
    sys.argv = [name] + args
    runpy.run_path(str(base / f"{name}.py"), run_name="__main__")


if __name__ == "__main__":
    main()
