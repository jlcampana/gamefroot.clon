#!/usr/bin/env python3
"""Genera pistas de música de demostración, propias y de dominio público
(CC0): bucles cortos de "chiptune" (onda cuadrada para la melodía, triangular
para el bajo y ruido para la percusión), como en las consolas de 8 bits.

Sirven para probar el selector de música de los niveles, el título y las
cinemáticas sin depender de música con licencia. Para música de verdad, la
guía es docs/tecnica/trackers.md (y tools/pack-music.py).

Escribe games/<juego>/assets/music/<pista>.wav (mono, 8 bits, 11025 Hz: unos
90 KB por cada 8 s). Después, tools/pack-music.py --game <juego> los copia a
src/music/, que es donde los busca Usagi.

Uso:
  tools/gen-music.py --game game_poc
  tools/gen-music.py --game shmup
  tools/gen-music.py --game kiko
"""

import argparse
import math
import random
import sys
import wave
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import menu  # noqa: E402
import spritelib  # noqa: E402

RATE = 11025

# Notas: nombre -> semitonos desde La 4 (440 Hz). "-" = silencio.
NOTES = {"C": -9, "C#": -8, "D": -7, "D#": -6, "E": -5, "F": -4, "F#": -3, "G": -2, "G#": -1, "A": 0, "A#": 1, "B": 2}


def freq(note):
    """"E5" -> Hz."""
    name, octave = note[:-1], int(note[-1])
    return 440.0 * 2 ** ((NOTES[name] + (octave - 4) * 12) / 12)


def square(f, t, duty=0.5):
    return 1.0 if (f * t) % 1.0 < duty else -1.0


def triangle(f, t):
    p = (f * t) % 1.0
    return 4 * p - 1 if p < 0.5 else 3 - 4 * p


def render(song):
    """song = {bpm, steps (por compás), lead, bass, drums, duty}. lead y bass:
    listas de notas o "-", una por paso; drums: "k" (bombo), "s" (caja), "h"
    (charles) o "-". Devuelve las muestras (-1..1)."""
    step = 60.0 / song["bpm"] / 4           # semicorcheas
    n = len(song["lead"])
    total = int(step * n * RATE)
    out = [0.0] * total
    rnd = random.Random(1)
    for voice, gen, vol in (("lead", "square", 0.28), ("bass", "triangle", 0.35)):
        for i, note in enumerate(song[voice]):
            if note == "-":
                continue
            # Una nota dura hasta la siguiente ("." = se alarga).
            length = 1
            while i + length < n and song[voice][i + length] == ".":
                length += 1
            if note == ".":
                continue
            f = freq(note)
            start = int(i * step * RATE)
            end = min(total, int((i + length) * step * RATE))
            for s in range(start, end):
                t = (s - start) / RATE
                env = min(1.0, t * 200) * max(0.0, 1 - t / (length * step) * 0.6)
                v = square(f, t, song.get("duty", 0.5)) if gen == "square" else triangle(f, t)
                out[s] += v * vol * env
    for i, d in enumerate(song["drums"]):
        if d == "-":
            continue
        start = int(i * step * RATE)
        dur = {"k": 0.12, "s": 0.10, "h": 0.03}[d]
        for s in range(start, min(total, start + int(dur * RATE))):
            t = (s - start) / RATE
            env = 1 - t / dur
            if d == "k":
                v = math.sin(2 * math.pi * (120 - 300 * t) * t)
            else:
                v = rnd.uniform(-1, 1)
            out[s] += v * env * (0.4 if d == "k" else 0.25 if d == "s" else 0.12)
    return out


def write_wav(path, samples):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(1)
        w.setframerate(RATE)
        w.writeframes(bytes(int(max(-1, min(1, v)) * 120 + 128) for v in samples))


def bars(*parts):
    """Junta trozos escritos como texto: "E5 . G5 - ..." -> lista."""
    out = []
    for p in parts:
        out += p.split()
    return out


SONGS = {
    "game_poc": {
        # Aventura: alegre, en Do mayor.
        "aventura": {
            "bpm": 132, "duty": 0.5,
            "lead": bars("E5 . G5 . C6 . G5 . E5 . D5 . C5 . . .",
                         "D5 . F5 . A5 . F5 . D5 . C5 . B4 . . .",
                         "E5 . G5 . C6 . E6 . D6 . C6 . A5 . . .",
                         "G5 . F5 . E5 . D5 . C5 . . . - - - -"),
            "bass": bars("C3 . . . C3 . . . A2 . . . A2 . . .",
                         "D3 . . . D3 . . . G2 . . . G2 . . .",
                         "C3 . . . C3 . . . F2 . . . F2 . . .",
                         "G2 . . . G2 . . . C3 . . . C3 . . ."),
            "drums": bars(*["k - h - s - h - k - h k s - h -"] * 4),
        },
        # Jefe: tenso, en La menor y más rápido.
        "jefe": {
            "bpm": 156, "duty": 0.25,
            "lead": bars("A4 - A4 C5 - A4 E5 . D5 - C5 - B4 . G#4 .",
                         "A4 - A4 C5 - A4 F5 . E5 - D5 - C5 . B4 .",
                         "A4 - A4 C5 - A4 E5 . D5 - C5 - B4 . G#4 .",
                         "A4 . C5 . E5 . A5 . G#5 . . . E5 . . ."),
            "bass": bars(*["A2 - A2 - A2 - A2 - F2 - F2 - E2 - E2 -"] * 4),
            "drums": bars(*["k h s h k k s h k h s h k k s s"] * 4),
        },
    },
    "kiko": {
        # El Rey Esqueleto (capítulo 9 de Kiko; también la alerta del castillo):
        # una marcha oscura en Re menor. La "aventura" de Kiko es la de game_poc
        # (la copió tools/new-game.py).
        "jefe": {
            "bpm": 150, "duty": 0.25,
            "lead": bars("D5 . F5 . A5 . D6 . C#6 . A5 . E5 . . .",
                         "D5 . F5 . A5 . G5 . F5 . E5 . C#5 . . .",
                         "A#4 . D5 . F5 . A#5 . A5 . G5 . F5 . E5 .",
                         "D5 - D5 - F5 - A5 - G5 . F5 . E5 . C#5 ."),
            "bass": bars("D2 - D3 - D2 - D3 - A1 - A2 - A1 - A2 -",
                         "D2 - D3 - D2 - D3 - A1 - A2 - C#2 - C#3 -",
                         "A#1 - A#2 - A#1 - A#2 - F2 - F3 - F2 - F3 -",
                         "A1 - A2 - A1 - A2 - A1 - A2 - C#2 - C#3 -"),
            "drums": bars(*["k - s - k k s - k - s - k k s s"] * 4),
        },
        # El título (capítulo 10): alegre y saltarina, en Sol mayor.
        "titulo": {
            "bpm": 140, "duty": 0.5,
            "lead": bars("G5 . B5 . D6 . B5 . C6 . A5 . F#5 . . .",
                         "G5 . B5 . D6 . G6 . F#6 . E6 . D6 . . .",
                         "E6 . D6 . C6 . B5 . A5 . B5 . C6 . . .",
                         "D6 . B5 . A5 . F#5 . G5 . . . - - - -"),
            "bass": bars("G2 - G3 - G2 - G3 - C3 - C4 - D3 - D4 -",
                         "G2 - G3 - G2 - G3 - E2 - E3 - D3 - D4 -",
                         "C3 - C4 - C3 - C4 - G2 - G3 - A2 - A3 -",
                         "D3 - D4 - D3 - D4 - G2 - G3 - G2 - G3 -"),
            "drums": bars(*["k - h - s - h - k - h k s - h -"] * 4),
        },
        # El final y los créditos: lenta y contenta, en Do mayor.
        "final": {
            "bpm": 96, "duty": 0.5,
            "lead": bars("E5 . . . G5 . . . C6 . . . B5 . A5 .",
                         "G5 . . . F5 . . . E5 . . . D5 . . .",
                         "F5 . . . A5 . . . C6 . . . E6 . D6 .",
                         "C6 . . . G5 . . . C6 . . . - - - -"),
            "bass": bars("C3 . . . G2 . . . A2 . . . E2 . . .",
                         "F2 . . . C3 . . . G2 . . . G2 . . .",
                         "F2 . . . A2 . . . C3 . . . G2 . . .",
                         "C3 . . . G2 . . . C3 . . . - - - -"),
            "drums": bars(*["k - - - h - - - s - - - h - - -"] * 4),
        },
    },
    "shmup": {
        # El mar: rápida y luminosa, en Sol mayor.
        "mar": {
            "bpm": 150, "duty": 0.5,
            "lead": bars("G5 . D5 . G5 . B5 . A5 . G5 . D5 . . .",
                         "E5 . G5 . B5 . D6 . C6 . B5 . A5 . . .",
                         "G5 . D5 . G5 . B5 . A5 . G5 . E5 . . .",
                         "F#5 . A5 . D6 . F#5 . G5 . . . - - - -"),
            "bass": bars("G2 - G3 - G2 - G3 - E2 - E3 - E2 - E3 -",
                         "C3 - C4 - C3 - C4 - D3 - D4 - D3 - D4 -",
                         "G2 - G3 - G2 - G3 - E2 - E3 - E2 - E3 -",
                         "D3 - D4 - D3 - D4 - G2 - G3 - G2 - G3 -"),
            "drums": bars(*["k - h k s - h - k - h k s - h h"] * 4),
        },
        # La nave nodriza: grave y amenazante.
        "nodriza": {
            "bpm": 140, "duty": 0.125,
            "lead": bars("E4 . . . F4 . . . E4 . . . D#4 . . .",
                         "E4 . G4 . B4 . . . A#4 . . . A4 . . .",
                         "E4 . . . F4 . . . E4 . . . D#4 . . .",
                         "E4 . G4 . B4 . E5 . D#5 . . . B4 . . ."),
            "bass": bars(*["E2 E2 - E2 E2 - E2 - F2 F2 - F2 E2 - D#2 -"] * 4),
            "drums": bars(*["k - k - s - k - k - k - s - s s"] * 4),
        },
    },
}


def main():
    parser = argparse.ArgumentParser(description="Genera pistas de música de demostración (CC0).")
    parser.add_argument("--game", help="carpeta dentro de games/")
    args = parser.parse_args()
    try:
        game = spritelib.use_game(menu.pick_game(args.game))
    except ValueError as e:
        sys.exit(f"Error: {e}")
    songs = SONGS.get(game)
    if not songs:
        sys.exit(f"No hay pistas de demostración para {game} (añádelas a SONGS)")
    for name, song in songs.items():
        for voice in ("lead", "bass", "drums"):
            assert len(song[voice]) == len(song["lead"]), f"{name}: {voice} no mide lo mismo que lead"
        path = spritelib.GAME_DIR / "assets/music" / f"{name}.wav"
        write_wav(path, render(song))
        print(f"  {path.relative_to(spritelib.ROOT)}")
    print("Después: tools/pack-music.py --game " + game)


if __name__ == "__main__":
    main()
