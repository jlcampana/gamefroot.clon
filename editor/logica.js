// La lógica de un nivel: mecanismos (puertas, pinchos, botones, personajes que
// aparecen, grupos de baldosas, plataformas que se mueven, bloques que caen) y
// disparadores ("cuando pase esto, haz aquello"). El formato es el de
// core/mechanisms.lua y core/triggers.lua (docs/tecnica/disparadores.md), el
// mismo que escribe tools/level-editor.py (tools/levelmech.py).
//
// Todo va en coordenadas de baldosas. app.js le pasa lo que necesita con initLogica().

import { $, el } from "./comun.js";
import { SOUND_LABELS } from "./recursos.js";

export const MECH_TYPES = {
  door: ["Puerta", "Arrastra: las casillas que tapa. Se abre con un disparador."],
  spikes: ["Pinchos", "Arrastra en horizontal: su largo. Salen con un disparador (o solos, cada poco)."],
  button: ["Botón", "Clic donde va. Al pisarlo o dispararle, pasa lo que digas."],
  spawner: ["Aparece un enemigo", "Clic donde aparecerá (lo eliges a la derecha)."],
  group: ["Grupo de baldosas", "Arrastra sobre baldosas ya puestas: se podrán mostrar u ocultar (puentes, muros secretos)."],
  platform: ["Plataforma que se mueve", "Arrastra en horizontal: su ancho. Después, a dónde va."],
  falling: ["Bloque que cae", "Arrastra en horizontal: su ancho. Tiembla al pisarlo y cae."],
};
const ID_PREFIX = { door: "puerta", spikes: "pinchos", button: "boton", spawner: "aparece", group: "grupo",
  trigger: "disparador", platform: "plataforma", falling: "bloque" };
const STATES = {
  door: { closed: "cerrada", open: "abierta" },
  spikes: { hidden: "escondidos", out: "fuera" },
  group: { visible: "se ve", hidden: "escondido" },
};
const OPS_BY_TYPE = {
  door: ["open", "close", "toggle"], spikes: ["extend", "retract", "toggle"], group: ["show", "hide", "toggle"],
  button: ["press", "release"], spawner: ["spawn"], platform: ["start", "stop", "toggle"], falling: ["drop"],
};
const ACTION_NAMES = {
  open: "abrir", close: "cerrar", extend: "sacar", retract: "esconder", show: "mostrar", hide: "ocultar",
  toggle: "cambiar", press: "pulsar", release: "soltar", spawn: "hacer aparecer", start: "arrancar", stop: "parar",
  drop: "dejar caer", reveal: "enseñar con la cámara", enable: "activar el disparador", disable: "apagar el disparador",
  sfx: "sonar", music: "poner la música", shake: "temblar la pantalla", flash: "destello blanco",
};
const WHEN_NAMES = {
  player_enters: "un jugador entra en la zona",
  button: "se pulsa el botón",
  enemies_dead: "no quedan enemigos",
  timer: "pasan unos segundos",
  start: "empieza el nivel",
};
const BUTTON_PRESS = { both: "pisarlo o dispararle", step: "solo pisarlo", shot: "solo dispararle" };
const DOOR_OPEN = { slide_up: "se mete hacia arriba", fade: "se desvanece" };
const PLATFORM_LOOP = { pingpong: "ida y vuelta", loop: "vuelve al principio", once: "una vez y se para" };
const PLATFORM_START = { always: "siempre", step: "al pisarla", trigger: "con un disparador" };

let E = null; // lo que da app.js: {S, ts, sx, sy, zoom, changeProp, render, drawTile, enemies, elements, sounds, music, status}

export function initLogica(env) {
  E = env;
}

const lv = () => E.S.level;
const mechs = () => (lv().mechanisms ||= []);
const triggers = () => (lv().triggers ||= []);

function usedIds() {
  return new Set([...mechs().map((m) => m.id), ...triggers().map((t) => t.id), ...(lv().entries || []).map((e) => e.id)]);
}

function newId(kind) {
  const used = usedIds();
  const prefix = ID_PREFIX[kind] || kind;
  let n = 1;
  while (used.has(`${prefix}_${n}`)) n++;
  return `${prefix}_${n}`;
}

// --- Paleta --------------------------------------------------------------------

/** Elementos de la paleta "Lógica" (app.js los dibuja). */
export function paletteItems() {
  const icon = (type) => (g) => drawIcon(g, type);
  return [
    ...Object.entries(MECH_TYPES).map(([type, [label, help]]) => ({ label, help, brush: { kind: "mech", type }, icon: icon(type) })),
    { label: "Zona: cuando entres…", help: "Arrastra un rectángulo: cuando un jugador entre ahí, pasa lo que digas.",
      brush: { kind: "zone" }, icon: icon("zone") },
  ];
}

function drawIcon(g, type) {
  g.clearRect(0, 0, 40, 40);
  g.lineWidth = 2;
  if (type === "door") { g.fillStyle = "#ab5236"; g.fillRect(12, 4, 16, 32); g.fillStyle = "#ffec27"; g.fillRect(23, 20, 3, 3); }
  if (type === "spikes") { g.fillStyle = "#c2c3c7"; for (let i = 0; i < 3; i++) { g.beginPath(); g.moveTo(6 + i * 10, 32); g.lineTo(11 + i * 10, 14); g.lineTo(16 + i * 10, 32); g.fill(); } g.fillStyle = "#5f574f"; g.fillRect(4, 32, 32, 4); }
  if (type === "button") { g.fillStyle = "#5f574f"; g.fillRect(8, 30, 24, 6); g.fillStyle = "#ff004d"; g.fillRect(13, 24, 14, 6); }
  if (type === "spawner") { g.strokeStyle = "#ff77a8"; g.setLineDash([4, 3]); g.strokeRect(10, 8, 20, 26); g.setLineDash([]); g.fillStyle = "#ff77a8"; g.font = "bold 16px system-ui"; g.fillText("!", 17, 27); }
  if (type === "group") { g.strokeStyle = "#29adff"; g.setLineDash([4, 3]); g.strokeRect(5, 14, 30, 14); g.setLineDash([]); g.fillStyle = "#29adff55"; g.fillRect(5, 14, 30, 14); }
  if (type === "platform") { g.fillStyle = "#ffa300"; g.fillRect(6, 18, 28, 8); g.strokeStyle = "#ffa300"; g.beginPath(); g.moveTo(6, 32); g.lineTo(34, 32); g.stroke(); g.beginPath(); g.moveTo(30, 29); g.lineTo(34, 32); g.lineTo(30, 35); g.stroke(); }
  if (type === "falling") { g.fillStyle = "#83769c"; g.fillRect(8, 10, 24, 14); g.strokeStyle = "#1d2b53"; g.beginPath(); g.moveTo(18, 10); g.lineTo(22, 17); g.lineTo(18, 24); g.stroke(); g.fillStyle = "#83769c"; for (const x of [12, 20, 28]) g.fillRect(x, 28, 2, 6); }
  if (type === "zone") { g.fillStyle = "#ffec2744"; g.fillRect(6, 6, 28, 28); g.strokeStyle = "#ffec27"; g.setLineDash([4, 3]); g.strokeRect(6, 6, 28, 28); g.setLineDash([]); g.fillStyle = "#ffec27"; g.font = "bold 13px system-ui"; g.fillText("⚡", 13, 25); }
}

// --- Crear, mover, borrar -------------------------------------------------------

function rectCells(a, b) {
  const out = [];
  for (let y = Math.min(a.y, b.y); y <= Math.max(a.y, b.y); y++) for (let x = Math.min(a.x, b.x); x <= Math.max(a.x, b.x); x++) out.push([x, y]);
  return out;
}

/** Crea lo que dice el pincel, arrastrado de la celda a a la b. Devuelve lo creado (o null). */
export function create(brush, a, b) {
  const x0 = Math.min(a.x, b.x), x1 = Math.max(a.x, b.x);
  if (brush.kind === "zone") {
    const t = { id: newId("trigger"), when: "player_enters", zone: [x0, Math.min(a.y, b.y), x1 - x0 + 1, Math.abs(a.y - b.y) + 1], once: true, do: [] };
    triggers().push(t);
    select({ kind: "trigger", id: t.id });
    return t;
  }
  const id = newId(brush.type);
  let m;
  switch (brush.type) {
    case "door": m = { id, type: "door", tiles: rectCells(a, b), state: "closed", open: "slide_up" }; break;
    case "spikes": m = { id, type: "spikes", x: x0, y: a.y, length: x1 - x0 + 1, state: "hidden" }; break;
    case "button": m = { id, type: "button", x: b.x, y: b.y, press: "both" }; break;
    case "spawner": m = { id, type: "spawner", x: b.x, y: b.y, character: E.enemies()[0]?.[0] || "" }; break;
    case "platform": m = { id, type: "platform", x: x0, y: a.y, w: x1 - x0 + 1, path: [[x0, a.y], [x0 + 4, a.y]], speed: 60, wait: 0.5, loop: "pingpong", start: "always" }; break;
    case "falling": m = { id, type: "falling", x: x0, y: a.y, w: x1 - x0 + 1, shake: 0.5, respawn: 3 }; break;
    case "group": {
      // Las baldosas del rectángulo pasan del nivel al grupo.
      const tiles = [];
      for (const [x, y] of rectCells(a, b)) {
        const t = E.S.tiles.get(`${x},${y}`);
        if (t) { tiles.push({ ...t }); E.S.tiles.delete(`${x},${y}`); }
      }
      if (!tiles.length) { E.status("El grupo se hace con baldosas ya puestas: arrastra por encima de ellas.", true); return null; }
      m = { id, type: "group", state: "visible", tiles: tiles.sort((p, q) => p.y - q.y || p.x - q.x) };
      break;
    }
    default: return null;
  }
  mechs().push(m);
  select({ kind: "mech", id });
  return m;
}

/** Caja de un mecanismo, en baldosas: {x, y, w, h}. */
function cellBox(m) {
  if (m.tiles?.length) {
    const xs = m.tiles.map((t) => (Array.isArray(t) ? t[0] : t.x)), ys = m.tiles.map((t) => (Array.isArray(t) ? t[1] : t.y));
    return { x: Math.min(...xs), y: Math.min(...ys), w: Math.max(...xs) - Math.min(...xs) + 1, h: Math.max(...ys) - Math.min(...ys) + 1 };
  }
  return { x: m.x ?? 0, y: m.y ?? 0, w: m.length ?? m.w ?? 1, h: 1 };
}

/** Lo de la lógica que hay en una casilla: {kind, id} o null (lo de arriba primero). */
export function hit(cell) {
  const inBox = (b) => cell.x >= b.x && cell.x < b.x + b.w && cell.y >= b.y && cell.y < b.y + b.h;
  for (let i = mechs().length - 1; i >= 0; i--) {
    if (!hidden(mechs()[i].id) && inBox(cellBox(mechs()[i]))) return { kind: "mech", id: mechs()[i].id };
  }
  for (let i = triggers().length - 1; i >= 0; i--) {
    const z = triggers()[i].zone;
    if (z && !hidden(triggers()[i].id) && inBox({ x: z[0], y: z[1], w: z[2], h: z[3] })) return { kind: "trigger", id: triggers()[i].id };
  }
  return null;
}

export function find(sel) {
  if (sel?.kind === "mech") return mechs().find((m) => m.id === sel.id) || null;
  if (sel?.kind === "trigger") return triggers().find((t) => t.id === sel.id) || null;
  return null;
}

/** Oculto en el editor (el ojo de la lista de la escena): no se dibuja ni se toca. */
const hidden = (id) => E.S.hiddenIds?.has(id);

/** Lo de la lógica para la lista de la escena: [{sel, label, icon}]. */
export function sceneItems() {
  return [
    ...mechs().map((m) => ({ sel: { kind: "mech", id: m.id }, label: `${m.id} · ${MECH_TYPES[m.type]?.[0] || m.type}` })),
    ...triggers().filter((t) => t.zone).map((t) => ({ sel: { kind: "trigger", id: t.id }, label: `⚡ ${t.id}` })),
  ];
}

/** Dónde está (en baldosas) para centrar la vista: {x, y, w, h}. */
export function boxOf(sel) {
  const o = find(sel);
  if (!o) return null;
  if (sel.kind === "trigger") return o.zone ? { x: o.zone[0], y: o.zone[1], w: o.zone[2], h: o.zone[3] } : null;
  return cellBox(o);
}

export function move(sel, dx, dy) {
  const o = find(sel);
  if (!o || (!dx && !dy)) return;
  if (sel.kind === "trigger") { o.zone[0] += dx; o.zone[1] += dy; return; }
  for (const p of o.path || []) { p[0] += dx; p[1] += dy; }
  if (o.tiles?.length) {
    for (const t of o.tiles) {
      if (Array.isArray(t)) { t[0] += dx; t[1] += dy; } else { t.x += dx; t.y += dy; }
    }
  } else { o.x += dx; o.y += dy; }
}

/** Quita un mecanismo o disparador y lo que apuntaba a él. Un grupo devuelve sus baldosas al nivel. */
export function remove(sel) {
  const o = find(sel);
  if (!o) return;
  if (sel.kind === "mech") {
    lv().mechanisms = mechs().filter((m) => m !== o);
    if (o.type === "group") for (const t of o.tiles) E.S.tiles.set(`${t.x},${t.y}`, { ...t });
    if (o.type === "button") lv().triggers = triggers().filter((t) => !(t.when === "button" && t.button === o.id));
  } else {
    lv().triggers = triggers().filter((t) => t !== o);
  }
  for (const t of triggers()) t.do = (t.do || []).filter((a) => a.target !== o.id);
  if (E.S.sel?.id === o.id) select(null);
}

/** Cambia un id y las referencias a él (= rename de tools/levelmech.py). */
function rename(oldId, newId) {
  for (const m of mechs()) if (m.id === oldId) m.id = newId;
  for (const t of triggers()) {
    if (t.id === oldId) t.id = newId;
    if (t.button === oldId) t.button = newId;
    for (const a of t.do || []) if (a.target === oldId) a.target = newId;
  }
  if (E.S.sel?.id === oldId) E.S.sel.id = newId;
}

// --- Dibujo ------------------------------------------------------------------------

/** Dibuja la lógica encima del nivel. `preview`: {brush, a, b} mientras se arrastra. */
export function draw(ctx, preview) {
  const T = E.ts(), z = E.zoom();
  const X = (cx) => E.sx(cx * T), Y = (cy) => E.sy(cy * T), L = (n) => n * T * z;
  const sel = E.S.sel;
  ctx.save();
  for (const t of triggers()) {
    if (!t.zone || hidden(t.id)) continue;
    const [x, y, w, h] = t.zone;
    ctx.fillStyle = "rgba(255,236,39,0.12)";
    ctx.fillRect(X(x), Y(y), L(w), L(h));
    ctx.setLineDash([6, 4]);
    ctx.strokeStyle = sel?.id === t.id ? "#fff" : "rgba(255,236,39,0.8)";
    ctx.lineWidth = sel?.id === t.id ? 2 : 1;
    ctx.strokeRect(X(x) + 0.5, Y(y) + 0.5, L(w), L(h));
    ctx.setLineDash([]);
    label(ctx, `⚡ ${t.id}${t.do?.length ? "" : " (sin acciones)"}`, X(x) + 3, Y(y) + 13, "#ffec27");
  }
  for (const m of mechs()) {
    if (hidden(m.id)) continue;
    const b = cellBox(m);
    ctx.globalAlpha = 1;
    switch (m.type) {
      case "door": {
        const open = m.state === "open";
        for (const t of m.tiles) {
          const [cx, cy] = Array.isArray(t) ? t : [t.x, t.y];
          ctx.fillStyle = open ? "rgba(171,82,54,0.35)" : "#ab5236";
          ctx.fillRect(X(cx), Y(cy), L(1), L(1));
          ctx.strokeStyle = "#5f2a1a";
          ctx.strokeRect(X(cx) + 0.5, Y(cy) + 0.5, L(1) - 1, L(1) - 1);
        }
        break;
      }
      case "spikes": {
        ctx.fillStyle = "#5f574f";
        ctx.fillRect(X(b.x), Y(b.y + 1) - L(0.15), L(b.w), L(0.15));
        ctx.fillStyle = m.state === "out" ? "#c2c3c7" : "rgba(194,195,199,0.35)";
        const n = b.w * 3;
        for (let i = 0; i < n; i++) {
          const x0 = X(b.x) + L(b.w) * i / n, wq = L(b.w) / n;
          ctx.beginPath(); ctx.moveTo(x0, Y(b.y + 1) - L(0.15)); ctx.lineTo(x0 + wq / 2, Y(b.y) + L(0.3)); ctx.lineTo(x0 + wq, Y(b.y + 1) - L(0.15)); ctx.fill();
        }
        break;
      }
      case "button":
        ctx.fillStyle = "#5f574f"; ctx.fillRect(X(b.x) + L(0.1), Y(b.y + 1) - L(0.15), L(0.8), L(0.15));
        ctx.fillStyle = "#ff004d"; ctx.fillRect(X(b.x) + L(0.25), Y(b.y + 1) - L(0.35), L(0.5), L(0.2));
        break;
      case "spawner":
        ctx.setLineDash([4, 3]); ctx.strokeStyle = "#ff77a8"; ctx.lineWidth = 1;
        ctx.strokeRect(X(b.x) + 0.5, Y(b.y - 1) + 0.5, L(1), L(2)); ctx.setLineDash([]);
        label(ctx, `aparece: ${E.enemyName(m.character) || "?"}`, X(b.x), Y(b.y - 1) - 3, "#ff77a8");
        break;
      case "group":
        ctx.globalAlpha = m.state === "hidden" ? 0.35 : 1;
        for (const t of m.tiles) E.drawTile(t, X(t.x), Y(t.y), L(1));
        ctx.globalAlpha = 1;
        ctx.setLineDash([4, 3]); ctx.strokeStyle = "#29adff";
        ctx.strokeRect(X(b.x) + 0.5, Y(b.y) + 0.5, L(b.w), L(b.h)); ctx.setLineDash([]);
        break;
      case "platform": {
        const path = m.path || [];
        ctx.strokeStyle = "rgba(255,163,0,0.8)"; ctx.setLineDash([5, 4]); ctx.lineWidth = 1;
        ctx.beginPath();
        path.forEach(([px, py], i) => (i ? ctx.lineTo : ctx.moveTo).call(ctx, X(px) + L(b.w) / 2, Y(py) + L(0.25)));
        ctx.stroke(); ctx.setLineDash([]);
        for (const [px, py] of path.slice(1)) { ctx.strokeStyle = "rgba(255,163,0,0.5)"; ctx.strokeRect(X(px) + 0.5, Y(py) + 0.5, L(b.w), L(0.5)); }
        ctx.fillStyle = "#ffa300"; ctx.fillRect(X(b.x), Y(b.y), L(b.w), L(0.5));
        break;
      }
      case "falling":
        ctx.fillStyle = "#83769c"; ctx.fillRect(X(b.x), Y(b.y), L(b.w), L(1));
        ctx.strokeStyle = "#1d2b53"; ctx.beginPath();
        for (let i = 0; i < b.w; i++) { ctx.moveTo(X(b.x + i + 0.5), Y(b.y)); ctx.lineTo(X(b.x + i + 0.65), Y(b.y + 0.5)); ctx.lineTo(X(b.x + i + 0.45), Y(b.y + 1)); }
        ctx.stroke();
        break;
    }
    if (sel?.id === m.id) {
      ctx.strokeStyle = "#fff"; ctx.lineWidth = 2;
      ctx.strokeRect(X(b.x) - 1, Y(b.y) - 1, L(b.w) + 2, L(b.h) + 2);
    }
    if (z >= 0.75 && m.type !== "spawner") label(ctx, m.id, X(b.x), Y(b.y) - 3, "#fff");
  }
  if (preview) {
    const { brush, a, b } = preview;
    const x0 = Math.min(a.x, b.x), y0 = Math.min(a.y, b.y);
    let w = Math.abs(a.x - b.x) + 1, h = Math.abs(a.y - b.y) + 1;
    if (["spikes", "platform", "falling"].includes(brush.type)) h = 1;
    if (["button", "spawner"].includes(brush.type)) { w = 1; h = 1; }
    ctx.strokeStyle = brush.kind === "zone" ? "#ffec27" : "#fff";
    ctx.lineWidth = 2;
    ctx.setLineDash([6, 4]);
    ctx.strokeRect(X(["button", "spawner"].includes(brush.type) ? b.x : x0), Y(["button", "spawner"].includes(brush.type) ? b.y : ["spikes", "platform", "falling"].includes(brush.type) ? a.y : y0), L(w), L(h));
    ctx.setLineDash([]);
  }
  ctx.restore();
}

function label(ctx, text, x, y, color) {
  ctx.font = "11px system-ui";
  const w = ctx.measureText(text).width;
  ctx.fillStyle = "rgba(0,0,0,0.6)";
  ctx.fillRect(x - 1, y - 10, w + 4, 13);
  ctx.fillStyle = color;
  ctx.fillText(text, x + 1, y);
}

// --- Selección y propiedades -------------------------------------------------------

export function select(sel) {
  E.S.sel = sel;
  renderProps();
  E.render();
}

const field = (label, input, help) => el("label", {}, label, input, help ? el("span", { class: "small" }, help) : null);
const options = (obj, value) => {
  const s = el("select", {}, Object.entries(obj).map(([v, t]) => el("option", { value: v }, t)));
  s.value = value;
  return s;
};
const number = (value, min, max, step = 1) => el("input", { type: "number", min, max, step, value });

/** Las propiedades de lo seleccionado, si es de la lógica (app.js las pone en el panel de la derecha). */
export function selectionProps() {
  const o = find(E.S.sel);
  if (!o) return [];
  return E.S.sel.kind === "mech" ? mechProps(o) : triggerSummary(o);
}

/** La lista de disparadores del nivel (pestaña Niveles) y, a través de app.js, el panel de la derecha. */
export function renderProps() {
  const box = $("logic-props");
  if (!box || !E.S.level) return;
  E.refresh?.();
  const parts = [];
  parts.push(el("h2", {}, "Disparadores"));
  const list = triggers();
  if (!list.length) parts.push(el("p", { class: "small" }, "Ninguno todavía. Pon una zona ⚡ (paleta, Lógica) o un botón, o añade uno aquí:"));
  for (const t of list) {
    parts.push(el("button", { type: "button", class: `trig-row${E.S.sel?.id === t.id ? " active" : ""}`, onclick: () => editTrigger(t) },
      el("b", {}, t.id), " ", sentence(t)));
  }
  parts.push(el("div", { class: "row trig-add" },
    el("button", { type: "button", onclick: () => addTrigger("start") }, "＋ Al empezar"),
    el("button", { type: "button", onclick: () => addTrigger("timer") }, "＋ Tiempo"),
    el("button", { type: "button", onclick: () => addTrigger("enemies_dead") }, "＋ Sin enemigos")));
  box.replaceChildren(...parts);
}

function change(fn) {
  E.changeProp(fn);
  renderProps();
  E.render();
}

function mechProps(m) {
  const out = [el("h2", {}, MECH_TYPES[m.type]?.[0] || m.type)];
  const id = el("input", { value: m.id });
  id.addEventListener("change", () => {
    const v = id.value.trim().toLowerCase().replace(/[^a-z0-9_]/g, "_");
    if (!v || (v !== m.id && usedIds().has(v))) { id.value = m.id; E.status("Ese nombre ya lo usa otra cosa del nivel.", true); return; }
    change(() => rename(m.id, v));
  });
  out.push(field("Nombre", id));
  const bind = (input, key, conv = (v) => v) => {
    input.addEventListener("change", () => change(() => { m[key] = conv(input.value); }));
    return input;
  };
  if (STATES[m.type]) out.push(field("Al empezar", bind(options(STATES[m.type], m.state), "state")));
  if (m.type === "door") out.push(field("Al abrirse", bind(options(DOOR_OPEN, m.open || "slide_up"), "open")));
  if (m.type === "spikes") {
    out.push(field("Largo (casillas)", bind(number(m.length, 1, 100), "length", (v) => Math.max(1, Math.round(Number(v) || 1)))));
    const cyc = el("input", { type: "checkbox", checked: !!m.cycle });
    cyc.addEventListener("change", () => change(() => { if (cyc.checked) m.cycle = { out: 1, hidden: 2 }; else delete m.cycle; }));
    out.push(el("label", { class: "check" }, cyc, "Salen y entran solos"));
    if (m.cycle) {
      const o = number(m.cycle.out, 0.1, 30, 0.1), h = number(m.cycle.hidden, 0.1, 30, 0.1);
      o.addEventListener("change", () => change(() => { m.cycle.out = Number(o.value) || 1; }));
      h.addEventListener("change", () => change(() => { m.cycle.hidden = Number(h.value) || 1; }));
      out.push(el("div", { class: "row" }, field("Fuera (s)", o), field("Dentro (s)", h)));
    }
  }
  if (m.type === "button") {
    out.push(field("Se pulsa al", bind(options(BUTTON_PRESS, m.press || "both"), "press")));
    const mine = triggers().filter((t) => t.when === "button" && t.button === m.id);
    out.push(el("p", { class: "small" }, mine.length ? "Al pulsarlo:" : "Todavía no hace nada:"));
    for (const t of mine) out.push(el("button", { type: "button", class: "trig-row", onclick: () => editTrigger(t) }, sentence(t)));
    out.push(el("button", { type: "button", class: "primary", onclick: () => addTrigger("button", { button: m.id }) }, "＋ Qué pasa al pulsarlo"));
  }
  if (m.type === "spawner") {
    const enemies = Object.fromEntries(E.enemies().map(([cid, c]) => [cid, c.name || cid]));
    out.push(field("Qué personaje", bind(options(enemies, m.character), "character"), "Aparece con la acción «hacer aparecer» de un disparador."));
  }
  if (m.type === "platform" || m.type === "falling") {
    out.push(field("Ancho (casillas)", bind(number(m.w, 1, 50), "w", (v) => Math.max(1, Math.round(Number(v) || 1)))));
  }
  if (m.type === "platform") {
    const end = m.path?.[m.path.length - 1] || [m.x, m.y];
    const dx = number(end[0] - m.x, -200, 200), dy = number(end[1] - m.y, -200, 200);
    const setEnd = () => change(() => { m.path = [[m.x, m.y], [m.x + Math.round(Number(dx.value) || 0), m.y + Math.round(Number(dy.value) || 0)]]; });
    dx.addEventListener("change", setEnd);
    dy.addEventListener("change", setEnd);
    out.push(el("div", { class: "row" }, field("Va → (casillas)", dx), field("Va ↓ (casillas)", dy)));
    out.push(el("p", { class: "small" }, "Negativo: a la izquierda o hacia arriba."));
    out.push(field("Velocidad (px/s)", bind(number(m.speed, 10, 600, 5), "speed", Number)));
    out.push(field("Espera en cada punta (s)", bind(number(m.wait, 0, 10, 0.1), "wait", Number)));
    out.push(field("Recorrido", bind(options(PLATFORM_LOOP, m.loop || "pingpong"), "loop")));
    out.push(field("Se mueve", bind(options(PLATFORM_START, m.start || "always"), "start")));
    const push = el("input", { type: "checkbox", checked: !!m.push });
    push.addEventListener("change", () => change(() => { if (push.checked) m.push = true; else delete m.push; }));
    out.push(el("label", { class: "check" }, push, "Empuja y aplasta contra las paredes"));
  }
  if (m.type === "falling") {
    out.push(field("Tiembla antes de caer (s)", bind(number(m.shake, 0, 5, 0.1), "shake", Number)));
    out.push(field("Vuelve a los (s, 0 = nunca)", bind(number(m.respawn, 0, 60, 0.5), "respawn", Number)));
  }
  out.push(el("p", {}, el("button", { type: "button", onclick: () => change(() => remove(E.S.sel)) }, "🗑 Quitar")));
  return out;
}

function triggerSummary(t) {
  return [
    el("h2", {}, "Zona ⚡"),
    el("p", { class: "small" }, sentence(t)),
    el("div", { class: "row" },
      el("button", { type: "button", class: "primary", onclick: () => editTrigger(t) }, "✏️ Qué pasa"),
      el("button", { type: "button", onclick: () => change(() => remove({ kind: "trigger", id: t.id })) }, "🗑 Quitar")),
  ];
}

/** "Cuando un jugador entra en la zona: abrir puerta_1, sonar trap". */
function sentence(t) {
  let when = WHEN_NAMES[t.when] || t.when;
  if (t.when === "button") when = `se pulsa ${t.button}`;
  if (t.when === "timer") when = `pasan ${t.seconds ?? 3} s`;
  const acts = (t.do || []).map(actionText).join(", ") || "nada todavía";
  return `Cuando ${when}: ${acts}${t.once === false ? " (cada vez)" : ""}`;
}

function actionText(a) {
  const name = ACTION_NAMES[a.action] || a.action;
  const what = a.target || a.name || "";
  return `${name}${what ? ` ${what}` : ""}${a.delay ? ` (a los ${a.delay} s)` : ""}`;
}

function addTrigger(when, extra = {}) {
  const t = { id: newId("trigger"), when, once: true, do: [], ...extra };
  if (when === "timer") t.seconds = 3;
  change(() => triggers().push(t));
  editTrigger(t);
}

// --- Diálogo de un disparador -------------------------------------------------------

function targetsFor(action) {
  if (["enable", "disable"].includes(action)) return triggers().map((t) => [t.id, t.id]);
  if (action === "reveal") return mechs().map((m) => [m.id, `${m.id} (${MECH_TYPES[m.type]?.[0] || m.type})`]);
  return mechs().filter((m) => OPS_BY_TYPE[m.type]?.includes(action)).map((m) => [m.id, `${m.id} (${MECH_TYPES[m.type]?.[0] || m.type})`]);
}

/** Edita un disparador en un diálogo: "Cuando ... → hacer ...". Los cambios se aplican al Aceptar. */
function editTrigger(orig) {
  const t = structuredClone(orig);
  t.do ||= [];
  const dlg = $("trigger-dialog");
  const body = $("trig-body");
  const pickups = Object.values(E.elements().objects || {}).map((o) => o.pickup).filter((p) => p?.startsWith("ability:"))
    .map((p) => p.slice(8));
  const render = () => {
    const when = options(WHEN_NAMES, t.when);
    when.addEventListener("change", () => {
      t.when = when.value;
      if (t.when === "timer") t.seconds ??= 3;
      if (t.when === "button") t.button ??= mechs().find((m) => m.type === "button")?.id;
      if (t.when === "player_enters" && !t.zone) t.zone = [0, 0, 2, 2];
      render();
    });
    const extra = [];
    if (t.when === "button") {
      const buttons = Object.fromEntries(mechs().filter((m) => m.type === "button").map((m) => [m.id, m.id]));
      if (!Object.keys(buttons).length) extra.push(el("p", { class: "error" }, "No hay botones en el nivel: pon uno (paleta, Lógica)."));
      else {
        const b = options(buttons, t.button);
        b.addEventListener("change", () => { t.button = b.value; });
        extra.push(b);
      }
    }
    if (t.when === "timer") {
      const s = number(t.seconds ?? 3, 0.1, 600, 0.1);
      s.addEventListener("change", () => { t.seconds = Number(s.value) || 1; });
      extra.push(el("span", {}, " segundos: ", s));
    }
    if (t.when === "player_enters") extra.push(el("span", { class: "small" }, " (la zona se mueve y se cambia en el nivel)"));
    if (t.when === "enemies_dead") extra.push(el("span", { class: "small" }, t.zone ? " (de su zona)" : " (en todo el nivel)"));

    const once = el("input", { type: "checkbox", checked: t.once !== false });
    once.addEventListener("change", () => { t.once = once.checked; });
    const req = options({ "": "nada", ...Object.fromEntries(pickups.map((p) => [p, p.replace("key_card", "tarjeta ").replace("key_", "llave ").replace("_", " ")])) }, t.requires || "");
    req.addEventListener("change", () => { if (req.value) t.requires = req.value; else delete t.requires; });
    const enabled = el("input", { type: "checkbox", checked: t.enabled !== false });
    enabled.addEventListener("change", () => { if (enabled.checked) delete t.enabled; else t.enabled = false; });

    const rows = t.do.map((a, i) => actionRow(t, a, i, render));
    body.replaceChildren(
      el("div", { class: "trig-when" }, el("b", {}, "CUANDO "), when, ...extra),
      el("div", { class: "row trig-opts" },
        el("label", { class: "check" }, once, "solo la primera vez"),
        el("label", { class: "check" }, enabled, "encendido desde el principio"),
        el("label", {}, "solo si tiene: ", req)),
      el("div", { class: "trig-do" }, el("b", {}, "HACER"), ...rows,
        el("button", { type: "button", onclick: () => { t.do.push({ action: "open", target: targetsFor("open")[0]?.[0] || "" }); render(); } }, "＋ Añadir acción")),
    );
  };
  render();
  $("trig-title").textContent = `Disparador ${t.id}`;
  $("trig-error").textContent = "";
  dlg.returnValue = "";
  const onClose = () => {
    dlg.removeEventListener("close", onClose);
    if (dlg.returnValue === "delete") { change(() => remove({ kind: "trigger", id: orig.id })); return; }
    if (dlg.returnValue !== "ok") return;
    t.do = t.do.filter((a) => a.action);
    change(() => {
      const i = triggers().findIndex((x) => x.id === orig.id);
      if (i >= 0) triggers()[i] = t;
    });
  };
  dlg.addEventListener("close", onClose);
  dlg.showModal();
}

function actionRow(t, a, i, rerender) {
  const act = options(ACTION_NAMES, a.action);
  act.addEventListener("change", () => {
    const next = { action: act.value };
    if (a.delay) next.delay = a.delay;
    const targets = targetsFor(act.value);
    if (targets.length) next.target = targets[0][0];
    if (act.value === "sfx") next.name = E.sounds()[0] || "";
    if (act.value === "music") next.name = E.music()[0] || "none";
    if (act.value === "shake") Object.assign(next, { time: 0.5, amount: 4 });
    if (act.value === "flash") next.time = 0.2;
    if (act.value === "reveal") Object.assign(next, { mode: "auto", time: 1.0 });
    t.do[i] = next;
    rerender();
  });
  const parts = [act];
  const targets = targetsFor(a.action);
  if (["sfx", "music", "shake", "flash"].includes(a.action)) {
    if (a.action === "sfx") {
      const s = options(Object.fromEntries(E.sounds().map((n) => [n, SOUND_LABELS[n] ? `${SOUND_LABELS[n]} (${n})` : n])), a.name);
      s.addEventListener("change", () => { a.name = s.value; });
      parts.push(s);
    }
    if (a.action === "music") {
      const s = options({ none: "(silencio)", ...Object.fromEntries(E.music().map((n) => [n, n])) }, a.name || "none");
      s.addEventListener("change", () => { a.name = s.value; });
      parts.push(s);
    }
    if (a.action === "shake" || a.action === "flash") {
      const tm = number(a.time ?? 0.5, 0.05, 10, 0.05);
      tm.addEventListener("change", () => { a.time = Number(tm.value) || 0.5; });
      parts.push(el("span", {}, " durante ", tm, " s"));
    }
  } else if (targets.length) {
    const s = options(Object.fromEntries(targets), a.target);
    if (!targets.some(([v]) => v === a.target)) { a.target = targets[0][0]; s.value = a.target; }
    s.addEventListener("change", () => { a.target = s.value; });
    parts.push(s);
  } else {
    parts.push(el("span", { class: "error" }, " no hay nada en el nivel que se pueda " + (ACTION_NAMES[a.action] || a.action)));
  }
  const delay = number(a.delay ?? 0, 0, 120, 0.1);
  delay.addEventListener("change", () => { const v = Number(delay.value) || 0; if (v) a.delay = v; else delete a.delay; });
  parts.push(el("span", { class: "small" }, " a los ", delay, " s"));
  parts.push(el("button", { type: "button", title: "Quitar esta acción", onclick: () => { t.do.splice(i, 1); rerender(); } }, "🗑"));
  return el("div", { class: "trig-action" }, ...parts);
}
