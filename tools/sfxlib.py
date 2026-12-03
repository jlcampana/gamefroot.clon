"""Sintetizador de efectos de sonido, al estilo de sfxr (el de los juegos de
las game jams): un oscilador (cuadrada, sierra, triángulo, seno o ruido) con
el tono que sube o baja, una envolvente (ataque, mantenimiento, caída),
vibrato, un arpegio (un salto de tono a mitad) y un filtro de graves. Todo
sale de un diccionario de parámetros (el JSON de assets/sfx/<nombre>.json),
así que un sonido se puede guardar, retocar y volver a generar igual.

Lo usan tools/gen-sfx.py (genera los .wav) y tools/sfx-editor.py (el editor).
Ver docs/tecnica/sonidos.md.

Parámetros (todos opcionales; entre corchetes, el valor por defecto):
  wave        "square" | "saw" | "triangle" | "sine" | "noise"   ["square"]
  freq        tono al empezar, en Hz                             [440]
  slide       cuánto cambia el tono, en octavas por segundo      [0]
              (positivo sube, negativo baja)
  min_freq    el tono no baja de aquí (Hz)                       [30]
  duty        ancho del pulso de la cuadrada (0.05..0.5)         [0.5]
  duty_sweep  cuánto cambia el ancho, por segundo                [0]
  attack      s hasta el volumen máximo                          [0.005]
  sustain     s a volumen máximo                                 [0.08]
  punch       golpe extra al empezar el mantenimiento (0..1)     [0]
  decay       s hasta el silencio                                [0.15]
  vib_depth   vibrato: cuánto (fracción del tono, 0..0.5)        [0]
  vib_speed   vibrato: veces por segundo                         [6]
  arp_mult    arpegio: el tono se multiplica por esto...         [1]
  arp_time    ...a los tantos segundos                           [0]
  lowpass     filtro de agudos: 0..1 (1 = sin filtro)            [1]
  volume      0..1                                               [0.6]
  repeat      el sonido se repite N veces (como una ráfaga)      [1]
"""

import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
WAVES = ["square", "saw", "triangle", "sine", "noise"]

DEFAULTS = {
    "wave": "square", "freq": 440.0, "slide": 0.0, "min_freq": 30.0, "duty": 0.5, "duty_sweep": 0.0,
    "attack": 0.005, "sustain": 0.08, "punch": 0.0, "decay": 0.15, "vib_depth": 0.0, "vib_speed": 6.0,
    "arp_mult": 1.0, "arp_time": 0.0, "lowpass": 1.0, "volume": 0.6, "repeat": 1,
}

# Rangos (para el editor y para el "aleatorio parecido").
RANGES = {
    "freq": (40, 2400), "slide": (-8, 8), "min_freq": (20, 1000), "duty": (0.05, 0.5), "duty_sweep": (-1, 1),
    "attack": (0, 0.5), "sustain": (0, 1), "punch": (0, 1), "decay": (0.01, 1.5), "vib_depth": (0, 0.5),
    "vib_speed": (0, 30), "arp_mult": (0.5, 2.5), "arp_time": (0, 1), "lowpass": (0.05, 1), "volume": (0, 1),
    "repeat": (1, 6),
}


def params(p):
    """Los parámetros completos (los que faltan, por defecto)."""
    out = dict(DEFAULTS)
    out.update({k: v for k, v in (p or {}).items() if k in DEFAULTS})
    return out


def duration(p):
    p = params(p)
    return (p["attack"] + p["sustain"] + p["decay"]) * max(1, int(p["repeat"]))


def render(p, seed=1):
    """Las muestras (floats entre -1 y 1) del sonido."""
    p = params(p)
    rnd = random.Random(seed)
    one = p["attack"] + p["sustain"] + p["decay"]
    n_one = max(1, int(one * RATE))
    reps = max(1, int(p["repeat"]))
    out = []
    lp_state = 0.0
    for _ in range(reps):
        phase = 0.0
        noise_val = rnd.uniform(-1, 1)
        for i in range(n_one):
            t = i / RATE
            # Tono: sube o baja `slide` octavas por segundo; arpegio a arp_time.
            f = p["freq"] * (2 ** (p["slide"] * t))
            if p["arp_time"] > 0 and t >= p["arp_time"]:
                f *= p["arp_mult"]
            if p["vib_depth"] > 0:
                f *= 1 + p["vib_depth"] * math.sin(2 * math.pi * p["vib_speed"] * t)
            f = max(p["min_freq"], min(f, RATE / 2 - 1))
            last = phase
            phase = (phase + f / RATE) % 1.0
            w = p["wave"]
            if w == "square":
                duty = min(0.95, max(0.05, p["duty"] + p["duty_sweep"] * t))
                v = 1.0 if phase < duty else -1.0
            elif w == "saw":
                v = 2 * phase - 1
            elif w == "triangle":
                v = 4 * phase - 1 if phase < 0.5 else 3 - 4 * phase
            elif w == "sine":
                v = math.sin(2 * math.pi * phase)
            else:
                # Ruido: un valor nuevo 32 veces por ciclo del "tono" (como
                # sfxr): más tono = ruido más agudo.
                if int(phase * 32) != int(last * 32) or phase < last:
                    noise_val = rnd.uniform(-1, 1)
                v = noise_val
            # Envolvente: ataque, mantenimiento (con "punch") y caída.
            if t < p["attack"]:
                env = t / p["attack"] if p["attack"] > 0 else 1
            elif t < p["attack"] + p["sustain"]:
                k = (t - p["attack"]) / p["sustain"] if p["sustain"] > 0 else 1
                env = 1 + p["punch"] * (1 - k)
            else:
                env = max(0.0, 1 - (t - p["attack"] - p["sustain"]) / p["decay"]) if p["decay"] > 0 else 0
            v *= env
            # Filtro de agudos (paso bajo de un polo).
            a = p["lowpass"]
            lp_state = lp_state + a * (v - lp_state)
            out.append(lp_state * p["volume"])
    # Sin saturar: si el golpe ("punch") se pasa, se baja todo un poco.
    peak = max((abs(s) for s in out), default=0)
    if peak > 0.95:
        out = [s * 0.95 / peak for s in out]
    return out


def write_wav(path, samples):
    """WAV mono de 16 bits a 22050 Hz."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32000)) for s in samples))


# --- Presets: sonidos de partida, como los botones de sfxr ---------------------

def preset(kind, seed=None):
    """Parámetros de un sonido del tipo `kind`, con algo de azar (seed)."""
    r = random.Random(seed)
    if kind == "coin":
        return {"wave": r.choice(["square", "sine"]), "freq": r.uniform(700, 1200), "duty": 0.5, "attack": 0,
                "sustain": r.uniform(0.03, 0.08), "punch": r.uniform(0.2, 0.6), "decay": r.uniform(0.15, 0.3),
                "arp_mult": r.uniform(1.3, 1.6), "arp_time": r.uniform(0.03, 0.08), "volume": 0.5}
    if kind == "shoot":
        return {"wave": r.choice(["square", "saw"]), "freq": r.uniform(600, 1400), "slide": -r.uniform(3, 7),
                "duty": r.uniform(0.1, 0.4), "attack": 0, "sustain": r.uniform(0.02, 0.06),
                "decay": r.uniform(0.08, 0.18), "volume": 0.4}
    if kind == "explosion":
        return {"wave": "noise", "freq": r.uniform(100, 400), "slide": -r.uniform(0.5, 2.5), "attack": 0,
                "sustain": r.uniform(0.05, 0.2), "punch": r.uniform(0.3, 0.8), "decay": r.uniform(0.3, 0.7),
                "lowpass": r.uniform(0.3, 0.8), "volume": 0.7}
    if kind == "powerup":
        return {"wave": r.choice(["square", "triangle"]), "freq": r.uniform(250, 500), "slide": r.uniform(1.5, 4),
                "duty": 0.4, "attack": 0, "sustain": r.uniform(0.1, 0.25), "decay": r.uniform(0.15, 0.35),
                "vib_depth": r.uniform(0, 0.08), "vib_speed": r.uniform(10, 20), "volume": 0.5}
    if kind == "hit":
        return {"wave": r.choice(["noise", "square", "saw"]), "freq": r.uniform(200, 700), "slide": -r.uniform(2, 6),
                "duty": 0.3, "attack": 0, "sustain": r.uniform(0.01, 0.04), "decay": r.uniform(0.06, 0.16),
                "lowpass": r.uniform(0.5, 1), "volume": 0.6}
    if kind == "jump":
        return {"wave": "square", "freq": r.uniform(250, 450), "slide": r.uniform(2, 4.5),
                "duty": r.uniform(0.2, 0.5), "attack": 0, "sustain": r.uniform(0.04, 0.1),
                "decay": r.uniform(0.08, 0.18), "volume": 0.45}
    if kind == "blip":
        return {"wave": r.choice(["square", "sine", "triangle"]), "freq": r.uniform(500, 1100), "duty": 0.5,
                "attack": 0, "sustain": r.uniform(0.02, 0.05), "decay": r.uniform(0.02, 0.06), "volume": 0.4}
    raise ValueError(f"preset desconocido: {kind}")


PRESETS = ["coin", "shoot", "explosion", "powerup", "hit", "jump", "blip"]


def mutate(p, amount=0.1, seed=None):
    """Un sonido "parecido": cada número cambia un poco (amount = fracción de su rango)."""
    r = random.Random(seed)
    out = dict(p)
    for k, (lo, hi) in RANGES.items():
        if k in out and k != "repeat":
            out[k] = min(hi, max(lo, out[k] + r.uniform(-1, 1) * amount * (hi - lo)))
    return out
