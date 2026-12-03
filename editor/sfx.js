// Sintetizador de efectos de sonido al estilo de sfxr: lo mismo que
// tools/sfxlib.py (si cambias la fórmula allí, cámbiala aquí). Los parámetros
// se guardan en assets/sfx/<nombre>.json y el sonido en src/sfx/<nombre>.wav.
// Ver docs/tecnica/sonidos.md.

import { el } from "./comun.js";

export const RATE = 22050;
export const WAVES = { square: "cuadrada", saw: "sierra", triangle: "triángulo", sine: "seno", noise: "ruido" };

export const DEFAULTS = {
  wave: "square", freq: 440.0, slide: 0.0, min_freq: 30.0, duty: 0.5, duty_sweep: 0.0,
  attack: 0.005, sustain: 0.08, punch: 0.0, decay: 0.15, vib_depth: 0.0, vib_speed: 6.0,
  arp_mult: 1.0, arp_time: 0.0, lowpass: 1.0, volume: 0.6, repeat: 1,
};

export const RANGES = {
  freq: [40, 2400], slide: [-8, 8], min_freq: [20, 1000], duty: [0.05, 0.5], duty_sweep: [-1, 1],
  attack: [0, 0.5], sustain: [0, 1], punch: [0, 1], decay: [0.01, 1.5], vib_depth: [0, 0.5],
  vib_speed: [0, 30], arp_mult: [0.5, 2.5], arp_time: [0, 1], lowpass: [0.05, 1], volume: [0, 1],
  repeat: [1, 6],
};

export const LABELS = {
  freq: "Tono (Hz)", slide: "Sube o baja", min_freq: "Tono mínimo", duty: "Pulso (cuadrada)", duty_sweep: "Cambio del pulso",
  attack: "Ataque (s)", sustain: "Mantiene (s)", punch: "Golpe", decay: "Se apaga en (s)", vib_depth: "Vibrato",
  vib_speed: "Vibrato: rapidez", arp_mult: "Salto de tono", arp_time: "Salto a los (s)", lowpass: "Filtro (1 = sin filtro)",
  volume: "Volumen", repeat: "Repeticiones",
};

export function params(p) {
  const out = { ...DEFAULTS };
  for (const [k, v] of Object.entries(p || {})) if (k in DEFAULTS) out[k] = v;
  return out;
}

/** Generador pseudoaleatorio con semilla (el azar del ruido se repite igual). */
function rng(seed) {
  let s = (seed * 2654435761) >>> 0 || 1;
  return () => { s ^= s << 13; s >>>= 0; s ^= s >> 17; s ^= s << 5; s >>>= 0; return s / 4294967296; };
}

/** Las muestras (entre -1 y 1) del sonido: = render de sfxlib.py. */
export function render(p0, seed = 1) {
  const p = params(p0);
  const rnd = rng(seed);
  const uni = () => rnd() * 2 - 1;
  const one = p.attack + p.sustain + p.decay;
  const nOne = Math.max(1, Math.floor(one * RATE));
  const reps = Math.max(1, Math.floor(p.repeat));
  const out = new Float32Array(nOne * reps);
  let lp = 0, k = 0;
  for (let r = 0; r < reps; r++) {
    let phase = 0, noise = uni();
    for (let i = 0; i < nOne; i++) {
      const t = i / RATE;
      let f = p.freq * 2 ** (p.slide * t);
      if (p.arp_time > 0 && t >= p.arp_time) f *= p.arp_mult;
      if (p.vib_depth > 0) f *= 1 + p.vib_depth * Math.sin(2 * Math.PI * p.vib_speed * t);
      f = Math.max(p.min_freq, Math.min(f, RATE / 2 - 1));
      const last = phase;
      phase = (phase + f / RATE) % 1;
      let v;
      if (p.wave === "square") v = phase < Math.min(0.95, Math.max(0.05, p.duty + p.duty_sweep * t)) ? 1 : -1;
      else if (p.wave === "saw") v = 2 * phase - 1;
      else if (p.wave === "triangle") v = phase < 0.5 ? 4 * phase - 1 : 3 - 4 * phase;
      else if (p.wave === "sine") v = Math.sin(2 * Math.PI * phase);
      else {
        if (Math.floor(phase * 32) !== Math.floor(last * 32) || phase < last) noise = uni();
        v = noise;
      }
      let env;
      if (t < p.attack) env = p.attack > 0 ? t / p.attack : 1;
      else if (t < p.attack + p.sustain) env = 1 + p.punch * (1 - (p.sustain > 0 ? (t - p.attack) / p.sustain : 1));
      else env = p.decay > 0 ? Math.max(0, 1 - (t - p.attack - p.sustain) / p.decay) : 0;
      v *= env;
      lp += p.lowpass * (v - lp);
      out[k++] = lp * p.volume;
    }
  }
  let peak = 0;
  for (const s of out) peak = Math.max(peak, Math.abs(s));
  if (peak > 0.95) for (let i = 0; i < out.length; i++) out[i] *= 0.95 / peak;
  return out;
}

const pick = (r, list) => list[Math.floor(r() * list.length)];
const between = (r, a, b) => a + r() * (b - a);

/** Un sonido de partida del tipo `kind` (= preset de sfxlib.py). */
export function preset(kind, seed = Date.now()) {
  const r = rng(seed);
  const u = (a, b) => between(r, a, b);
  switch (kind) {
    case "coin": return { wave: pick(r, ["square", "sine"]), freq: u(700, 1200), duty: 0.5, attack: 0, sustain: u(0.03, 0.08), punch: u(0.2, 0.6), decay: u(0.15, 0.3), arp_mult: u(1.3, 1.6), arp_time: u(0.03, 0.08), volume: 0.5 };
    case "shoot": return { wave: pick(r, ["square", "saw"]), freq: u(600, 1400), slide: -u(3, 7), duty: u(0.1, 0.4), attack: 0, sustain: u(0.02, 0.06), decay: u(0.08, 0.18), volume: 0.4 };
    case "explosion": return { wave: "noise", freq: u(100, 400), slide: -u(0.5, 2.5), attack: 0, sustain: u(0.05, 0.2), punch: u(0.3, 0.8), decay: u(0.3, 0.7), lowpass: u(0.3, 0.8), volume: 0.7 };
    case "powerup": return { wave: pick(r, ["square", "triangle"]), freq: u(250, 500), slide: u(1.5, 4), duty: 0.4, attack: 0, sustain: u(0.1, 0.25), decay: u(0.15, 0.35), vib_depth: u(0, 0.08), vib_speed: u(10, 20), volume: 0.5 };
    case "hit": return { wave: pick(r, ["noise", "square", "saw"]), freq: u(200, 700), slide: -u(2, 6), duty: 0.3, attack: 0, sustain: u(0.01, 0.04), decay: u(0.06, 0.16), lowpass: u(0.5, 1), volume: 0.6 };
    case "jump": return { wave: "square", freq: u(250, 450), slide: u(2, 4.5), duty: u(0.2, 0.5), attack: 0, sustain: u(0.04, 0.1), decay: u(0.08, 0.18), volume: 0.45 };
    default: return { wave: pick(r, ["square", "sine", "triangle"]), freq: u(500, 1100), duty: 0.5, attack: 0, sustain: u(0.02, 0.05), decay: u(0.02, 0.06), volume: 0.4 };
  }
}

export const PRESETS = { coin: "🪙 moneda", shoot: "🔫 disparo", explosion: "💥 explosión", powerup: "⭐ mejora", hit: "👊 golpe", jump: "🦘 salto", blip: "🔘 blip" };

/** Uno "parecido": cada número cambia un poco (= mutate de sfxlib.py). */
export function mutate(p, amount = 0.1, seed = Date.now()) {
  const r = rng(seed);
  const out = { ...p };
  for (const [k, [lo, hi]] of Object.entries(RANGES)) {
    if (k in out && k !== "repeat") out[k] = Math.min(hi, Math.max(lo, out[k] + (r() * 2 - 1) * amount * (hi - lo)));
  }
  return out;
}

let audio = null;
export function play(samples) {
  audio ||= new AudioContext();
  const buf = audio.createBuffer(1, Math.max(1, samples.length), RATE);
  buf.copyToChannel(samples, 0);
  const src = audio.createBufferSource();
  src.buffer = buf;
  src.connect(audio.destination);
  src.start();
}

/** WAV mono de 16 bits a 22050 Hz (= write_wav de sfxlib.py). */
export function wav(samples, rate = RATE) {
  const out = new DataView(new ArrayBuffer(44 + samples.length * 2));
  const str = (o, s) => [...s].forEach((c, i) => out.setUint8(o + i, c.charCodeAt(0)));
  str(0, "RIFF"); out.setUint32(4, 36 + samples.length * 2, true); str(8, "WAVE");
  str(12, "fmt "); out.setUint32(16, 16, true); out.setUint16(20, 1, true); out.setUint16(22, 1, true);
  out.setUint32(24, rate, true); out.setUint32(28, rate * 2, true); out.setUint16(32, 2, true); out.setUint16(34, 16, true);
  str(36, "data"); out.setUint32(40, samples.length * 2, true);
  for (let i = 0; i < samples.length; i++) out.setInt16(44 + i * 2, Math.round(Math.max(-1, Math.min(1, samples[i])) * 32000), true);
  return new Blob([out.buffer], { type: "audio/wav" });
}

/** Diálogo del sintetizador. Resuelve con {params, samples} al Guardar, o null. */
export function editSound(title, start) {
  let p = params(start || preset("blip"));
  const sliders = {};
  const waveSel = el("select", { onchange: () => { p.wave = waveSel.value; play(render(p)); } },
    Object.entries(WAVES).map(([k, t]) => el("option", { value: k }, t)));
  const sync = () => {
    waveSel.value = p.wave;
    for (const [k, s] of Object.entries(sliders)) { s.input.value = p[k]; s.out.textContent = fmt(p[k]); }
  };
  const fmt = (v) => (Math.abs(v) >= 100 ? Math.round(v) : Math.round(v * 100) / 100);
  const grid = el("div", { class: "sfx-grid" });
  for (const [k, [lo, hi]] of Object.entries(RANGES)) {
    const out = el("span", { class: "char-value" });
    const input = el("input", {
      type: "range", min: lo, max: hi, step: k === "repeat" ? 1 : (hi - lo) / 200,
      oninput: () => { p[k] = Number(input.value); out.textContent = fmt(p[k]); },
      onchange: () => play(render(p)),
    });
    sliders[k] = { input, out };
    grid.append(el("label", {}, LABELS[k] || k, el("div", { class: "row" }, input, out)));
  }
  const presets = el("div", { class: "row sfx-presets" },
    Object.entries(PRESETS).map(([k, t]) => el("button", { type: "button", onclick: () => { p = params(preset(k)); sync(); play(render(p)); } }, t)),
    el("button", { type: "button", title: "Uno parecido", onclick: () => { p = mutate(p); sync(); play(render(p)); } }, "🎲 parecido"));
  const dlg = el("dialog", { class: "sfx-dialog" },
    el("form", { method: "dialog" },
      el("h2", {}, title),
      el("p", { class: "small" }, "Pulsa un tipo para empezar, 🎲 para uno parecido, y retoca con los deslizadores."),
      presets,
      el("div", { class: "row" }, el("label", {}, "Onda", waveSel),
        el("button", { type: "button", class: "sfx-play", onclick: () => play(render(p)) }, "▶ Escuchar")),
      grid,
      el("menu", {},
        el("button", { value: "cancel", formnovalidate: true }, "Cancelar"),
        el("button", { value: "ok", class: "primary" }, "Guardar"))));
  document.body.append(dlg);
  sync();
  dlg.showModal();
  return new Promise((resolve) => {
    dlg.addEventListener("close", () => {
      const ok = dlg.returnValue === "ok";
      dlg.remove();
      resolve(ok ? { params: p, samples: render(p) } : null);
    });
  });
}
