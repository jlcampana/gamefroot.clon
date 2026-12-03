"""Menús de terminal para las herramientas: si una herramienta se ejecuta
sin decirle qué hacer (sin juego, sin destinos...), en vez de fallar
pregunta con una lista numerada. Solo pregunta si hay alguien delante (una
terminal de verdad): en las pruebas o en un script, la herramienta falla con
su mensaje de siempre.

  game = menu.pick_game(args.game)                  # el juego (o el único que haya)
  t = menu.choose("¿Qué destino?", [("web", "navegador"), ("linux", "PC con Linux")])
  ts = menu.choose_many("¿Qué destinos?", [...])    # varios: "1 3", "1-3" o "todos"
  if menu.confirm("¿Seguro?"): ...

Ver docs/tecnica/herramientas.md.
"""

import sys

import spritelib


def interactive():
    """¿Hay alguien delante? (entrada y salida en una terminal)."""
    return sys.stdin.isatty() and sys.stdout.isatty()


def _norm(options):
    """[valor] o [(valor, explicación)] -> [(valor, explicación)]."""
    return [o if isinstance(o, tuple) else (o, "") for o in options]


def _show(title, options):
    print(f"\n{title}")
    width = max(len(str(v)) for v, _ in options)
    for i, (value, text) in enumerate(options, 1):
        print(f"  {i:2}) {str(value):{width}}  {text}".rstrip())


def _ask(prompt):
    try:
        return input(prompt).strip()
    except (EOFError, KeyboardInterrupt):
        print()
        sys.exit("Cancelado.")


def choose(title, options, default=None):
    """Elige una opción. Devuelve su valor. Enter = `default` (si hay)."""
    options = _norm(options)
    _show(title, options)
    hint = f" [{[v for v, _ in options].index(default) + 1}]" if default is not None else ""
    while True:
        answer = _ask(f"Número{hint} (q para salir): ")
        if answer == "" and default is not None:
            return default
        if answer.lower() in ("q", "salir"):
            sys.exit("Cancelado.")
        if answer.isdigit() and 1 <= int(answer) <= len(options):
            return options[int(answer) - 1][0]
        for value, _ in options:
            if answer == str(value):
                return value
        print(f"  Escribe un número del 1 al {len(options)}.")


def _parse_many(answer, n):
    """'1 3', '1,3', '2-4' o 'todos' -> índices (desde 0), o None si no vale."""
    if answer.lower() in ("t", "todos", "todo", "all", "*"):
        return list(range(n))
    out = []
    for part in answer.replace(",", " ").split():
        lo, _, hi = part.partition("-")
        if not lo.isdigit() or (hi and not hi.isdigit()):
            return None
        a, b = int(lo), int(hi or lo)
        if not (1 <= a <= b <= n):
            return None
        out += [i - 1 for i in range(a, b + 1) if i - 1 not in out]
    return out or None


def choose_many(title, options):
    """Elige una o varias opciones. Devuelve la lista de valores."""
    options = _norm(options)
    _show(title, options)
    while True:
        answer = _ask("Números (p. ej. 1 3, 1-3 o todos; q para salir): ")
        if answer.lower() in ("q", "salir"):
            sys.exit("Cancelado.")
        picked = _parse_many(answer, len(options))
        if picked is not None:
            return [options[i][0] for i in picked]
        print(f"  Escribe números del 1 al {len(options)}, separados por espacios.")


def confirm(question, default=True):
    answer = _ask(f"{question} [{'S/n' if default else 's/N'}]: ").lower()
    return default if answer == "" else answer in ("s", "si", "sí", "y", "yes")


def text(question, default=""):
    answer = _ask(f"{question}{f' [{default}]' if default else ''}: ")
    return answer or default


def pick_game(name=None):
    """El juego: el que se ha dicho, el único que haya o, con alguien
    delante, el que se elija en un menú. Si no se puede saber, None (y
    spritelib.use_game da el error de siempre)."""
    games = spritelib.list_games()
    if name or len(games) <= 1 or not interactive():
        return name
    return choose("¿Con qué juego?", games)
