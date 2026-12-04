// Editor de niveles de mapach.dev.games (gamefroot.clon).
//
// Lee y escribe los niveles en el formato del kit de Lua (core/kit), el mismo
// que el editor de niveles de Python (tools/level-editor.py):
//   tiles   [{x, y, t, s?}]        en baldosas; t = id del elemento; s = pendiente
//   objects [{type, x, y, ...}]    x = centro, y = pies, en píxeles del mundo
// Ver docs/tecnica/niveles.md.

import { $, COLORS, api, ask, colorOf, el, nameError, startAnim, status } from "./comun.js";
import { initRecursos, uploadMusic } from "./recursos.js";
import { initPersonajes, openCharacters, openSprite, spriteLabel } from "./personajes.js";
import { initJuego } from "./juego.js";
import * as Logic from "./logica.js";

// --- Constantes -----------------------------------------------------------

// Formas de pendiente: altura del suelo en el borde izquierdo y en el derecho
// (fracción de baldosa). = SLOPES de tools/spritelib.py y core/tilemap.lua.
// Pendientes que ofrece la paleta: (etiqueta, [(dx, forma)...]).
const SLOPE_BRUSHES = [
  ["Sube 45°", [[0, "slope_r"]]],
  ["Baja 45°", [[0, "slope_l"]]],
  ["Sube suave", [[0, "slope_r_low"], [1, "slope_r_high"]]],
  ["Baja suave", [[0, "slope_l_high"], [1, "slope_l_low"]]],
];

const SLOPES = {
  slope_r: [0, 1], slope_l: [1, 0],
  slope_r_low: [0, 0.5], slope_r_high: [0.5, 1],
  slope_l_high: [1, 0.5], slope_l_low: [0.5, 0],
};

const ZOOMS = [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4];
const UNDO_MAX = 100;

// --- Estado ---------------------------------------------------------------

const S = {
  project: null,       // lo que devuelve GET /api/projects/{p}
  levelName: null,
  level: null,
  tiles: new Map(),    // "x,y" -> baldosa (la verdad mientras se edita; level.tiles al guardar)
  dirty: false,
  undo: [], redo: [],
  images: new Map(),   // ruta -> Image
  sheet: null,         // sprites.png del proyecto
  view: { x: -32, y: 0, zoom: 1 },
  tool: "paint",   // move (seleccionar) | paint | rect | erase | pan
  brush: null,         // {kind: "tile", id} | {kind: "object", type, character?}
  hover: null,         // {wx, wy} en píxeles del mundo
  drag: null,
  space: false,
  layer: -1,           // dónde van los decorados: -1 = el nivel; 0.. = capa de fondo (parallax)
  decorFront: false,   // en el nivel: delante de los personajes
  slopeTerrain: null,
  // Lo seleccionado (herramienta ➤): {kind: "object" | "decor", ref} | {kind: "item", ref, layer}
  // (un decorado de una capa de fondo) | {kind: "layer", i} | {kind: "mech" | "trigger", id} (logica.js).
  sel: null,
  stamp: Date.now(),   // para no usar dibujos viejos de la caché del navegador
  grid: localStorage.getItem("grid") !== "0",
  // Ocultos en el editor (el ojo de la escena; no se guarda): objetos, decorados y capas;
  // la lógica, por id; las baldosas, todas a la vez.
  hidden: new WeakSet(),
  hiddenIds: new Set(),
  hideTiles: false,
  folded: new Set(),   // grupos plegados en la lista de la escena
};

const canvas = $("canvas");
const ctx = canvas.getContext("2d");

// --- Imágenes -------------------------------------------------------------

function fileUrl(path) {
  return `/files/${S.project.name}/${path}?v=${S.stamp}`;
}

function loadImage(url) {
  if (S.images.has(url)) return S.images.get(url);
  const img = new Image();
  img.onload = () => render();
  img.src = url;
  S.images.set(url, img);
  return img;
}

function ready(img) {
  return img && img.complete && img.naturalWidth > 0;
}

/** La imagen de un elemento del catálogo (rutas relativas a assets/). */
function assetImage(path) {
  return path ? loadImage(fileUrl(`assets/${path}`)) : null;
}

// --- Catálogo -------------------------------------------------------------

function elements() {
  return S.project.elements;
}

function viewMode() {
  return S.level?.view?.mode || "side";
}

/** Secciones de baldosas que tienen sentido en la vista del nivel. */
function tileSections() {
  if (viewMode() === "top") return [["terrains", "Muros"], ["blocks", "Bloques"], ["floors", "Suelos"]];
  if (viewMode() === "autoscroll") return [["floors", "Fondo"], ["terrains", "Paredes"], ["blocks", "Bloques"]];
  return [["terrains", "Terrenos"], ["platforms", "Plataformas"], ["blocks", "Bloques"]];
}

const VIEW_NAMES = { side: "plataformas (de lado)", top: "desde arriba", autoscroll: "naves (la pantalla avanza sola)" };
const TEMPLATE_NAMES = { plataformas: "Plataformas (de lado)", arriba: "Aventura (desde arriba)", naves: "Naves (matamarcianos)" };

function tileElement(id) {
  for (const sec of ["terrains", "platforms", "blocks", "floors"]) {
    const e = elements()[sec]?.[id];
    if (e) return { sec, e };
  }
  return null;
}

function characters(type) {
  return Object.entries(S.project.characters)
    .filter(([, c]) => c.type === type && (c.views || ["side"]).includes(viewMode()));
}

/** Qué dibujo lleva una baldosa: el mismo autotiling que el juego
 *  (core/tilemap.lua): un terreno con otro terreno encima es "fill". */
function tileImage(t) {
  const found = tileElement(t.t);
  if (!found) return null;
  const { sec, e } = found;
  if (sec === "terrains") {
    const above = S.tiles.get(`${t.x},${t.y - 1}`);
    const covered = above && (above.s || elements().terrains?.[above.t]);
    return assetImage(t.s || !covered ? e.top : e.fill);
  }
  return assetImage(e.image);
}

// --- Objetos --------------------------------------------------------------

/** El dibujo con el que sale un personaje del nivel: el suyo ("sprite") o el
 *  de su script (= Characters.sprite de core/characters.lua). */
function objectSprite(o) {
  return o.sprite || objectCharacter(o)?.sprite || null;
}

/** La caja de choque de un dibujo (assets/anims/<sprite>.json: "box") o null (= Anim.size). */
function spriteBox(sprite) {
  const b = sprite && S.project.sprites?.[sprite]?.box;
  return b?.w && b?.h ? b : null;
}

/** Caja de un objeto en el mundo: {x, y, w, h} (x, y = esquina superior izquierda). */
function objectBox(o) {
  const c = objectCharacter(o);
  let w = 32, h = 32;
  const own = c && spriteBox(objectSprite(o));
  if (own) ({ w, h } = own);
  else if (c?.size) ({ w, h } = c.size);
  else {
    const e = elements().objects?.[o.type];
    if (e) { w = e.w || w; h = e.h || h; }
  }
  return { x: o.x - w / 2, y: o.y - h, w, h };
}

function objectCharacter(o) {
  const id = o.type === "player" ? o.character : o.type;
  return S.project.characters[id] || null;
}

function objectLabel(o) {
  const c = objectCharacter(o);
  if (c) return c.name || o.type;
  return elements().objects?.[o.type]?.label || o.type;
}

function hitObject(wx, wy) {
  const objs = S.level.objects;
  for (let i = objs.length - 1; i >= 0; i--) {
    if (S.hidden.has(objs[i])) continue;
    const b = objectBox(objs[i]);
    if (wx >= b.x && wx < b.x + b.w && wy >= b.y && wy < b.y + b.h) return i;
  }
  return -1;
}

// --- Deshacer -------------------------------------------------------------

function snapshot() {
  S.level.tiles = sortedTiles();
  return JSON.stringify(S.level);
}

function restore(json) {
  // Deshacer crea objetos nuevos: la selección y los ocultos se pasan por su posición en las listas.
  const lists = () => ({ object: S.level.objects, decor: S.level.decor || [], layer: layers() });
  const old = lists();
  const hidden = Object.fromEntries(Object.entries(old).map(([k, l]) => [k, l.flatMap((o, i) => (S.hidden.has(o) ? [i] : []))]));
  const sel = S.sel;
  const selAt = sel?.kind === "item" ? [layers().indexOf(sel.layer), sel.layer.items.indexOf(sel.ref)]
    : sel?.ref ? old[sel.kind].indexOf(sel.ref) : -1;
  setLevel(JSON.parse(json), S.levelName);
  const now = lists();
  for (const [k, idx] of Object.entries(hidden)) for (const i of idx) if (now[k][i]) S.hidden.add(now[k][i]);
  if (sel?.kind === "item") {
    const layer = layers()[selAt[0]], it = layer?.items?.[selAt[1]];
    S.sel = it ? { kind: "item", ref: it, layer } : null;
  } else if (sel?.ref) {
    S.sel = now[sel.kind][selAt] ? { kind: sel.kind, ref: now[sel.kind][selAt] } : null;
  }
  markDirty();
}

function pushUndo(before) {
  S.undo.push(before);
  if (S.undo.length > UNDO_MAX) S.undo.shift();
  S.redo = [];
  markDirty();
}

function undo() {
  if (!S.undo.length) return;
  S.redo.push(snapshot());
  restore(S.undo.pop());
}

function redo() {
  if (!S.redo.length) return;
  S.undo.push(snapshot());
  restore(S.redo.pop());
}

function markDirty() {
  S.dirty = true;
  updateTitle();
  refreshPanels();
  render();
}

function updateTitle() {
  document.title = `${S.dirty ? "● " : ""}${S.levelName || ""} · mapach.dev.games`;
  $("save").textContent = S.dirty ? "Guardar ●" : "Guardar";
}

// --- Editar ---------------------------------------------------------------

function ts() {
  return S.level.tile_size;
}

function cellAt(wx, wy) {
  return { x: Math.floor(wx / ts()), y: Math.floor(wy / ts()) };
}

function inside(x, y) {
  return x >= 0 && y >= 0 && x < S.level.width && y < S.level.height;
}

function paintTile(x, y) {
  const b = S.brush;
  if (b?.kind === "slope") {
    for (const [dx, shape] of b.parts) {
      if (inside(x + dx, y)) S.tiles.set(`${x + dx},${y}`, { x: x + dx, y, t: slopeTerrain(), s: shape });
    }
    return;
  }
  if (!inside(x, y) || b?.kind !== "tile") return;
  const old = S.tiles.get(`${x},${y}`);
  if (old && old.t === b.id && !old.s) return;
  S.tiles.set(`${x},${y}`, { x, y, t: b.id });
}

/** El terreno con el que se hacen las pendientes: el último elegido, o el primero. */
function slopeTerrain() {
  const terrains = Object.keys(elements().terrains || {});
  return terrains.includes(S.slopeTerrain) ? S.slopeTerrain : terrains[0];
}

// --- Decorados y capas de fondo ---

const snap8 = (v, free) => (free ? Math.round(v) : Math.round(v / 8) * 8);

function decorImage(id) {
  return assetImage(elements().decor?.[id]?.image);
}

function decorSize(id) {
  const img = decorImage(id);
  return ready(img) ? [img.naturalWidth, img.naturalHeight] : [32, 32];
}

function layers() {
  return (S.level.parallax ||= []);
}

function currentLayer() {
  return S.layer >= 0 ? layers()[S.layer] || null : null;
}

/** Dónde se ve cada copia de un elemento de capa, relativo a la vista (en px del
 *  mundo): como core/level.lua, x_pantalla = x − cámara.x × factor (y se repite). */
function layerItemPositions(layer, it) {
  const f = layer.factor ?? 0.5;
  const [w] = decorSize(it.id);
  let x = it.x - S.view.x * f;
  const y = it.y - S.view.y * f;
  const rep = layer.repeat || 0;
  if (rep <= 0) return [[x, y]];
  const out = [];
  const vw = canvas.getBoundingClientRect().width / S.view.zoom;
  x -= Math.floor((x + w) / rep) * rep;
  for (; x < vw && out.length < 200; x += rep) out.push([x, y]);
  return out;
}

/** Decorado del nivel bajo el ratón (el de más arriba): índice en level.decor o -1. */
function hitDecor(wx, wy) {
  const list = S.level.decor || [];
  const order = [...list.keys()].sort((a, b) => (!!list[b].front - !!list[a].front) || b - a);
  for (const i of order) {
    const d = list[i];
    if (S.hidden.has(d)) continue;
    const [w, h] = decorSize(d.id);
    if (wx >= d.x && wx < d.x + w && wy >= d.y && wy < d.y + h) return i;
  }
  return -1;
}

/** Elemento de la capa actual bajo el ratón: índice en sus items o -1. */
function hitLayerItem(wx, wy) {
  const layer = currentLayer();
  if (!layer || S.hidden.has(layer)) return -1;
  const vx = wx - S.view.x, vy = wy - S.view.y;
  for (let i = layer.items.length - 1; i >= 0; i--) {
    const it = layer.items[i];
    const [w, h] = decorSize(it.id);
    if (layerItemPositions(layer, it).some(([x, y]) => vx >= x && vx < x + w && vy >= y && vy < y + h)) return i;
  }
  return -1;
}

function placeDecor(wx, wy, free) {
  const id = S.brush.id;
  const [w, h] = decorSize(id);
  const layer = currentLayer();
  if (layer) {
    // Se coloca tal y como se verá con la cámara donde está ahora la vista.
    const f = layer.factor ?? 0.5;
    layer.items ||= [];
    layer.items.push({ id, x: snap8(wx - S.view.x + S.view.x * f - w / 2, free), y: snap8(wy - S.view.y + S.view.y * f - h / 2, free) });
    return;
  }
  (S.level.decor ||= []).push({ id, x: snap8(wx - w / 2, free), y: snap8(wy - h / 2, free), front: S.decorFront });
}

function eraseAt(wx, wy, objectsToo) {
  if (currentLayer()) {
    const i = hitLayerItem(wx, wy);
    if (i >= 0) {
      if (S.sel?.ref === currentLayer().items[i]) S.sel = null;
      currentLayer().items.splice(i, 1);
    }
    return;
  }
  if (objectsToo) {
    const i = hitObject(wx, wy);
    if (i >= 0) {
      const o = S.level.objects[i];
      if (o.type === "player" && (o.slot || 1) === 1) {
        status("El inicio del jugador no se borra: muévelo o ponlo en otro sitio.", true);
        return;
      }
      if (S.sel?.ref === o) S.sel = null;
      S.level.objects.splice(i, 1);
      return;
    }
    const lg = Logic.hit(cellAt(wx, wy));
    if (lg) {
      Logic.remove(lg);
      Logic.renderProps();
      return;
    }
    const d = hitDecor(wx, wy);
    if (d >= 0) {
      if (S.sel?.ref === S.level.decor[d]) S.sel = null;
      S.level.decor.splice(d, 1);
      return;
    }
  }
  if (S.hideTiles) return;
  const { x, y } = cellAt(wx, wy);
  S.tiles.delete(`${x},${y}`);
}

/** Centro de la casilla en x y su suelo en y: donde se apoyan los objetos. */
function snapObject(wx, wy) {
  const { x, y } = cellAt(wx, wy);
  return { x: x * ts() + ts() / 2, y: (y + 1) * ts() };
}

function placeObject(wx, wy) {
  const b = S.brush;
  if (b?.kind !== "object") return;
  const p = snapObject(wx, wy);
  if (p.x > S.level.width * ts() || p.y > S.level.height * ts()) return;
  const objs = S.level.objects;
  if (b.type === "player") {
    // Un inicio por jugador: se mueve el que hay (el 1 no lleva "slot").
    const slot = b.slot || 1;
    const old = objs.find((o) => o.type === "player" && (o.slot || 1) === slot);
    const start = { type: "player", character: b.character, x: p.x, y: p.y };
    if (slot > 1) start.slot = slot;
    if (old) Object.assign(old, start);
    else objs.push(start);
    return;
  }
  if (elements().objects?.[b.type]?.unique) {
    S.level.objects = objs.filter((o) => o.type !== b.type);
  }
  if (S.level.objects.some((o) => o.type === b.type && o.x === p.x && o.y === p.y)) return;
  S.level.objects.push({ type: b.type, x: p.x, y: p.y });
}

function sortedTiles() {
  return [...S.tiles.values()].sort((a, b) => a.x - b.x || a.y - b.y);
}

// --- Dibujo ---------------------------------------------------------------

function resize() {
  const r = canvas.getBoundingClientRect();
  const dpr = window.devicePixelRatio || 1;
  canvas.width = Math.round(r.width * dpr);
  canvas.height = Math.round(r.height * dpr);
  render();
}

function sx(wx) { return (wx - S.view.x) * S.view.zoom; }
function sy(wy) { return (wy - S.view.y) * S.view.zoom; }

let pending = false;
function render() {
  if (pending) return;
  pending = true;
  requestAnimationFrame(() => { pending = false; draw(); });
}

function draw() {
  const dpr = window.devicePixelRatio || 1;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.imageSmoothingEnabled = false;
  const cw = canvas.width / dpr, ch = canvas.height / dpr;
  ctx.fillStyle = "#121318";
  ctx.fillRect(0, 0, cw, ch);
  if (!S.level) return;

  const z = S.view.zoom, T = ts();
  const W = S.level.width * T, H = S.level.height * T;

  ctx.fillStyle = COLORS[S.level.background] || COLORS.BLUE;
  ctx.fillRect(sx(0), sy(0), W * z, H * z);

  drawLayers();
  // Editando una capa de fondo, lo de delante se ve más tenue.
  const fg = currentLayer() ? 0.3 : 1;
  ctx.globalAlpha = fg;
  drawDecor(false);

  // Baldosas visibles.
  const x0 = Math.max(0, Math.floor(S.view.x / T)), y0 = Math.max(0, Math.floor(S.view.y / T));
  const x1 = Math.min(S.level.width, Math.ceil((S.view.x + cw / z) / T));
  const y1 = Math.min(S.level.height, Math.ceil((S.view.y + ch / z) / T));
  for (let y = y0; y < y1 && !S.hideTiles; y++) {
    for (let x = x0; x < x1; x++) {
      const t = S.tiles.get(`${x},${y}`);
      if (t) drawTile(t, sx(x * T), sy(y * T), T * z);
    }
  }

  for (const o of S.level.objects) if (!S.hidden.has(o)) drawObject(o, fg);
  ctx.globalAlpha = fg;
  drawDecor(true);
  ctx.globalAlpha = 1;
  drawWaves();
  if (!currentLayer()) {
    const d = S.drag;
    Logic.draw(ctx, d?.logic && d.b ? { brush: d.brush, a: d.a, b: d.b } : null);
  }

  // Rejilla.
  if (S.grid && T * z >= 12) {
    ctx.strokeStyle = "rgba(255,255,255,0.08)";
    ctx.lineWidth = 1;
    ctx.beginPath();
    for (let x = x0; x <= x1; x++) { ctx.moveTo(Math.round(sx(x * T)) + 0.5, sy(y0 * T)); ctx.lineTo(Math.round(sx(x * T)) + 0.5, sy(y1 * T)); }
    for (let y = y0; y <= y1; y++) { ctx.moveTo(sx(x0 * T), Math.round(sy(y * T)) + 0.5); ctx.lineTo(sx(x1 * T), Math.round(sy(y * T)) + 0.5); }
    ctx.stroke();
  }

  // Borde del nivel y lo que se ve de una vez (la pantalla del juego) desde el inicio.
  ctx.strokeStyle = "rgba(255,255,255,0.5)";
  ctx.strokeRect(sx(0) + 0.5, sy(0) + 0.5, W * z, H * z);
  const scr = S.project.screen;
  const start = S.level.objects.find((o) => o.type === "player");
  if (start && scr) {
    const vx = Math.max(0, Math.min(W - scr.w, start.x - scr.w / 2));
    const vy = Math.max(0, Math.min(H - scr.h, start.y - scr.h / 2));
    ctx.setLineDash([6, 4]);
    ctx.strokeStyle = "rgba(255,236,39,0.6)";
    ctx.strokeRect(sx(vx) + 0.5, sy(vy) + 0.5, scr.w * z, scr.h * z);
    ctx.setLineDash([]);
  }

  drawSelection();
  drawHover();
  $("zoom-val").textContent = `${Math.round(z * 100)}%`;
  scheduleMinimap();
}

/** La caja (en el mundo) de lo seleccionado que no es de la lógica (esa la dibuja logica.js). */
function selectionBox() {
  const sel = S.sel;
  if (sel?.kind === "object" && S.level.objects.includes(sel.ref)) return objectBox(sel.ref);
  if (sel?.kind === "decor" && (S.level.decor || []).includes(sel.ref)) {
    const [w, h] = decorSize(sel.ref.id);
    return { x: sel.ref.x, y: sel.ref.y, w, h };
  }
  if (sel?.kind === "item" && sel.layer === currentLayer() && sel.layer.items.includes(sel.ref)) {
    const [w, h] = decorSize(sel.ref.id);
    const [x, y] = layerItemPositions(sel.layer, sel.ref)[0] || [0, 0];
    return { x: x + S.view.x, y: y + S.view.y, w, h };
  }
  return null;
}

/** Marco azul con asas en las esquinas y en medio de los lados. */
function drawSelection() {
  const b = selectionBox();
  if (!b) return;
  const z = S.view.zoom;
  const x = sx(b.x), y = sy(b.y), w = b.w * z, h = b.h * z;
  ctx.strokeStyle = "#3d8bff";
  ctx.lineWidth = 2;
  ctx.strokeRect(x, y, w, h);
  ctx.fillStyle = "#fff";
  for (const [hx, hy] of [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]]) {
    ctx.fillRect(x + hx * w - 3, y + hy * h - 3, 6, 6);
    ctx.strokeRect(x + hx * w - 3, y + hy * h - 3, 6, 6);
  }
}

function drawTile(t, x, y, size) {
  const img = tileImage(t);
  if (!ready(img)) {
    ctx.fillStyle = "#888";
    ctx.fillRect(x, y, size, size);
    return;
  }
  if (t.s && SLOPES[t.s]) {
    const [l, r] = SLOPES[t.s];
    ctx.save();
    ctx.beginPath();
    ctx.moveTo(x, y + size);
    ctx.lineTo(x, y + size - l * size);
    ctx.lineTo(x + size, y + size - r * size);
    ctx.lineTo(x + size, y + size);
    ctx.closePath();
    ctx.clip();
    ctx.drawImage(img, x, y, size, size);
    ctx.restore();
    return;
  }
  ctx.drawImage(img, x, y, size, size);
}

function drawDecor(front) {
  for (const d of S.level.decor || []) {
    if (!!d.front !== front || S.hidden.has(d)) continue;
    const img = decorImage(d.id);
    if (ready(img)) {
      ctx.drawImage(img, sx(d.x), sy(d.y), img.naturalWidth * S.view.zoom, img.naturalHeight * S.view.zoom);
    }
  }
}

/** Las capas de fondo, de lejos a cerca (las que no se editan, más tenues). */
function drawLayers() {
  const z = S.view.zoom;
  // Solo dentro del nivel: fuera, la cámara del juego no llega.
  ctx.save();
  ctx.beginPath();
  ctx.rect(sx(0), sy(0), S.level.width * ts() * z, S.level.height * ts() * z);
  ctx.clip();
  layers().forEach((layer, li) => {
    if (S.hidden.has(layer)) return;
    ctx.globalAlpha = S.layer < 0 || li === S.layer ? 1 : 0.35;
    for (const it of layer.items || []) {
      const img = decorImage(it.id);
      if (!ready(img)) continue;
      for (const [x, y] of layerItemPositions(layer, it)) {
        ctx.drawImage(img, x * z, y * z, img.naturalWidth * z, img.naturalHeight * z);
      }
    }
  });
  ctx.globalAlpha = 1;
  ctx.restore();
}

/** El primer fotograma de la animación de reposo (como Anim.start: "idle" o
 *  la primera que haya) de un personaje con su dibujo o con otro (`sprite`). */
function spriteFrame(c, sprite = c?.sprite) {
  const a = sprite && S.project.anims[sprite];
  if (!a || !ready(S.sheet)) return null;
  const name = startAnim(Object.keys(a.anims), sprite === c?.sprite ? c.anims : {}, "idle");
  const index = a.anims[name]?.frames?.[0];
  if (!index) return null;
  const cell = a.cell, cols = Math.floor(S.sheet.naturalWidth / cell);
  return { a, sx: ((index - 1) % cols) * cell, sy: Math.floor((index - 1) / cols) * cell, cell };
}

function drawObject(o, alpha = 1) {
  if (o.type === "player" && (o.slot || 1) > 1 && alpha === 1) alpha = 0.85;
  const z = S.view.zoom;
  const b = objectBox(o);
  const c = objectCharacter(o);
  ctx.globalAlpha = alpha;
  const f = c && spriteFrame(c, objectSprite(o));
  if (f) {
    // Como Anim.draw (core/anim.lua): el ancla del dibujo en el centro de los pies.
    ctx.drawImage(S.sheet, f.sx, f.sy, f.cell, f.cell,
      sx(o.x - f.a.anchor_x), sy(o.y - f.a.foot_y), f.cell * z, f.cell * z);
  } else {
    const e = elements().objects?.[o.type];
    const img = e?.decor && assetImage(elements().decor?.[e.decor]?.image);
    if (ready(img)) {
      const w = img.naturalWidth, h = img.naturalHeight;
      ctx.drawImage(img, sx(o.x - w / 2), sy(o.y - h), w * z, h * z);
    } else {
      ctx.fillStyle = colorOf(c?.color || e?.color);
      ctx.fillRect(sx(b.x), sy(b.y), b.w * z, b.h * z);
    }
  }
  ctx.strokeStyle = o.type === "player" ? "#4cc38a" : c ? "#ff6b6b" : "#ffec27";
  ctx.lineWidth = 1;
  ctx.strokeRect(sx(b.x) + 0.5, sy(b.y) + 0.5, b.w * z, b.h * z);
  if (z >= 0.75) {
    ctx.font = "11px system-ui";
    ctx.fillStyle = "#fff";
    ctx.fillText(o.type === "player" ? ((o.slot || 1) > 1 ? `Jugador ${o.slot}` : "Inicio") : objectLabel(o), sx(b.x), sy(b.y) - 3);
  }
  ctx.globalAlpha = 1;
}

function drawHover() {
  if (!S.hover || S.drag?.pan) return;
  const z = S.view.zoom, T = ts();
  const { x, y } = cellAt(S.hover.wx, S.hover.wy);
  if (S.tool === "paint" && S.brush?.kind === "object") {
    const p = snapObject(S.hover.wx, S.hover.wy);
    const o = { type: S.brush.type, character: S.brush.character, x: p.x, y: p.y };
    drawObject(o, 0.5);
    return;
  }
  if (S.tool === "paint" && S.brush?.kind === "decor") {
    const img = decorImage(S.brush.id);
    if (ready(img)) {
      const [w, h] = decorSize(S.brush.id);
      ctx.globalAlpha = 0.6;
      ctx.drawImage(img, sx(snap8(S.hover.wx - w / 2)), sy(snap8(S.hover.wy - h / 2)), w * z, h * z);
      ctx.globalAlpha = 1;
    }
    return;
  }
  if (S.tool === "move" || (S.tool === "erase" && currentLayer())) {
    const b = hoverBox(S.hover.wx, S.hover.wy);
    if (b) {
      ctx.strokeStyle = S.tool === "erase" ? "#ff6b6b" : "#fff";
      ctx.lineWidth = 2;
      ctx.strokeRect(sx(b.x), sy(b.y), b.w * z, b.h * z);
    }
    return;
  }
  if (S.drag?.rect) {
    const r = S.drag.rect, [ax, bx] = [Math.min(r.x0, x), Math.max(r.x0, x)], [ay, by] = [Math.min(r.y0, y), Math.max(r.y0, y)];
    ctx.strokeStyle = S.drag.erase ? "#ff6b6b" : "#fff";
    ctx.lineWidth = 2;
    ctx.strokeRect(sx(ax * T), sy(ay * T), (bx - ax + 1) * T * z, (by - ay + 1) * T * z);
    return;
  }
  if (!inside(x, y)) return;
  if ((S.tool === "paint" || S.tool === "rect") && S.brush?.kind === "tile") {
    ctx.globalAlpha = 0.6;
    drawTile({ x, y, t: S.brush.id }, sx(x * T), sy(y * T), T * z);
    ctx.globalAlpha = 1;
  }
  if (S.tool === "paint" && S.brush?.kind === "slope") {
    ctx.globalAlpha = 0.6;
    for (const [dx, shape] of S.brush.parts) drawTile({ x: x + dx, y, t: slopeTerrain(), s: shape }, sx((x + dx) * T), sy(y * T), T * z);
    ctx.globalAlpha = 1;
  }
  ctx.strokeStyle = S.tool === "erase" ? "#ff6b6b" : "#fff";
  ctx.lineWidth = 2;
  ctx.strokeRect(sx(x * T), sy(y * T), T * z, T * z);
}

/** La caja (en el mundo) de lo que se movería o borraría bajo el ratón. */
function hoverBox(wx, wy) {
  if (currentLayer()) {
    const layer = currentLayer();
    const i = hitLayerItem(wx, wy);
    if (i < 0) return null;
    const it = layer.items[i];
    const [w, h] = decorSize(it.id);
    const vx = wx - S.view.x, vy = wy - S.view.y;
    const [x, y] = layerItemPositions(layer, it).find(([x, y]) => vx >= x && vx < x + w && vy >= y && vy < y + h);
    return { x: x + S.view.x, y: y + S.view.y, w, h };
  }
  const i = hitObject(wx, wy);
  if (i >= 0) return objectBox(S.level.objects[i]);
  const d = hitDecor(wx, wy);
  if (d >= 0) {
    const [w, h] = decorSize(S.level.decor[d].id);
    return { x: S.level.decor[d].x, y: S.level.decor[d].y, w, h };
  }
  return null;
}

// --- Ratón y teclado ------------------------------------------------------

function worldAt(ev) {
  const r = canvas.getBoundingClientRect();
  return {
    wx: (ev.clientX - r.left) / S.view.zoom + S.view.x,
    wy: (ev.clientY - r.top) / S.view.zoom + S.view.y,
  };
}

canvas.addEventListener("contextmenu", (ev) => ev.preventDefault());

canvas.addEventListener("pointerdown", (ev) => {
  if (!S.level) return;
  canvas.setPointerCapture(ev.pointerId);
  const w = worldAt(ev);
  if (ev.button === 1 || (ev.button === 0 && (S.space || S.tool === "pan"))) {
    S.drag = { pan: true, cx: ev.clientX, cy: ev.clientY, vx: S.view.x, vy: S.view.y };
    return;
  }
  const before = snapshot();
  const layer = currentLayer();
  const tileBrush = S.brush?.kind === "tile" || S.brush?.kind === "slope";
  if (ev.button === 0 && S.tool === "rect") {
    const c = cellAt(w.wx, w.wy);
    if (layer || S.brush?.kind !== "tile") { status("El rectángulo rellena con baldosas: elige una en Piezas (y en «Los decorados van», a la derecha, el nivel).", true); return; }
    S.drag = { rect: { x0: c.x, y0: c.y }, before };
  } else if (ev.button === 2 && S.tool === "rect" && !layer) {
    const c = cellAt(w.wx, w.wy);
    S.drag = { rect: { x0: c.x, y0: c.y }, erase: true, before };
  } else if (ev.button === 2 || (ev.button === 0 && S.tool === "erase")) {
    S.drag = { erase: true, before, objects: true };
    eraseAt(w.wx, w.wy, true);
  } else if (ev.button === 0 && S.tool === "move" && !layer && hitObject(w.wx, w.wy) < 0 && Logic.hit(cellAt(w.wx, w.wy))) {
    const sel = Logic.hit(cellAt(w.wx, w.wy));
    Logic.select(sel);
    S.drag = { logicMove: sel, last: cellAt(w.wx, w.wy), before };
  } else if (ev.button === 0 && S.tool === "move") {
    // Seleccionar (y arrastrar para mover); en el vacío, no queda nada seleccionado.
    if (layer) {
      const i = hitLayerItem(w.wx, w.wy);
      if (i < 0) { select(null); return; }
      const it = layer.items[i];
      select({ kind: "item", ref: it, layer });
      S.drag = { moveItem: it, ox: it.x - w.wx, oy: it.y - w.wy, before };
    } else {
      const i = hitObject(w.wx, w.wy);
      if (i >= 0) {
        select({ kind: "object", ref: S.level.objects[i] });
        S.drag = { move: S.level.objects[i], before };
      } else {
        const d = hitDecor(w.wx, w.wy);
        if (d < 0) { select(null); return; }
        const it = S.level.decor[d];
        select({ kind: "decor", ref: it });
        S.drag = { moveItem: it, ox: it.x - w.wx, oy: it.y - w.wy, before };
      }
    }
  } else if (ev.button === 0 && S.tool === "paint" && (S.brush?.kind === "mech" || S.brush?.kind === "zone")) {
    if (layer) { status("La lógica va en el nivel: en «Los decorados van» (a la derecha), elige el nivel.", true); return; }
    const c = cellAt(w.wx, w.wy);
    S.drag = { logic: true, brush: S.brush, a: c, b: c, before };
  } else if (ev.button === 0 && S.tool === "paint") {
    if (S.brush?.kind === "decor") {
      placeDecor(w.wx, w.wy, ev.shiftKey);
      S.drag = { before };
    } else if (layer) {
      status("Estás poniendo cosas en una capa de fondo: ahí solo van decorados. En «Los decorados van» (a la derecha), elige el nivel.", true);
      return;
    } else if (tileBrush) {
      if (S.hideTiles) { status("Las baldosas están ocultas (el ojo de «Baldosas», a la derecha).", true); return; }
      S.drag = { paint: true, before };
      const { x, y } = cellAt(w.wx, w.wy);
      paintTile(x, y);
    } else {
      placeObject(w.wx, w.wy);
      S.drag = { before };
    }
  }
  render();
});

canvas.addEventListener("pointermove", (ev) => {
  if (!S.level) return;
  const w = worldAt(ev);
  S.hover = w;
  const d = S.drag;
  if (d?.pan) {
    S.view.x = d.vx - (ev.clientX - d.cx) / S.view.zoom;
    S.view.y = d.vy - (ev.clientY - d.cy) / S.view.zoom;
  } else if (d?.paint) {
    const { x, y } = cellAt(w.wx, w.wy);
    paintTile(x, y);
  } else if (d?.erase) {
    eraseAt(w.wx, w.wy, false); // al arrastrar, solo baldosas
  } else if (d?.move) {
    const p = snapObject(w.wx, w.wy);
    if (p.x <= S.level.width * ts() && p.y <= S.level.height * ts()) Object.assign(d.move, p);
  } else if (d?.logic) {
    d.b = cellAt(w.wx, w.wy);
  } else if (d?.logicMove) {
    const c = cellAt(w.wx, w.wy);
    Logic.move(d.logicMove, c.x - d.last.x, c.y - d.last.y);
    d.last = c;
  } else if (d?.moveItem) {
    d.moveItem.x = snap8(w.wx + d.ox, ev.shiftKey);
    d.moveItem.y = snap8(w.wy + d.oy, ev.shiftKey);
  }
  const c = cellAt(w.wx, w.wy);
  $("lv-info").textContent = `Casilla ${c.x}, ${c.y} · ${Math.round(w.wx)}, ${Math.round(w.wy)} px`;
  render();
});

function endDrag(ev) {
  const d = S.drag;
  S.drag = null;
  if (d?.logic) {
    if (Logic.create(d.brush, d.a, d.b)) {
      // Después de poner algo, se selecciona para ajustarlo (herramienta Mover).
      setTool("move");
    }
  }
  if (d?.rect && S.hover) {
    const c = cellAt(S.hover.wx, S.hover.wy);
    for (let y = Math.min(d.rect.y0, c.y); y <= Math.max(d.rect.y0, c.y); y++) {
      for (let x = Math.min(d.rect.x0, c.x); x <= Math.max(d.rect.x0, c.x); x++) {
        if (d.erase) S.tiles.delete(`${x},${y}`);
        else paintTile(x, y);
      }
    }
  }
  if (d?.before !== undefined && d.before !== snapshot()) pushUndo(d.before);
  render();
}
canvas.addEventListener("pointerup", endDrag);
canvas.addEventListener("pointercancel", endDrag);
canvas.addEventListener("pointerleave", () => { S.hover = null; render(); });

canvas.addEventListener("wheel", (ev) => {
  if (!S.level) return;
  ev.preventDefault();
  if (!ev.ctrlKey && Math.abs(ev.deltaX) > Math.abs(ev.deltaY)) {
    S.view.x += ev.deltaX / S.view.zoom;
    render();
    return;
  }
  const r = canvas.getBoundingClientRect();
  zoomStep(ev.deltaY < 0 ? 1 : -1, ev.clientX - r.left, ev.clientY - r.top);
}, { passive: false });

/** Un paso de zoom, dejando quieto lo que hay en (px, py) (en el lienzo; por defecto, el centro). */
function zoomStep(dir, px, py) {
  if (!S.level) return;
  const r = canvas.getBoundingClientRect();
  px ??= r.width / 2; py ??= r.height / 2;
  const i = ZOOMS.indexOf(S.view.zoom);
  const next = ZOOMS[Math.max(0, Math.min(ZOOMS.length - 1, i + dir))];
  const wx = px / S.view.zoom + S.view.x, wy = py / S.view.zoom + S.view.y;
  S.view.x = wx - px / next;
  S.view.y = wy - py / next;
  S.view.zoom = next;
  render();
}
$("zoom-in").addEventListener("click", () => zoomStep(1));
$("zoom-out").addEventListener("click", () => zoomStep(-1));

/** Centra la vista en una caja del mundo (en px). */
function centerOn(b) {
  const r = canvas.getBoundingClientRect();
  S.view.x = b.x + b.w / 2 - r.width / 2 / S.view.zoom;
  S.view.y = b.y + b.h / 2 - r.height / 2 / S.view.zoom;
  render();
}

document.addEventListener("keydown", (ev) => {
  if (ev.target.closest("input, select, textarea, dialog")) return;
  const k = ev.key.toLowerCase();
  if ((ev.ctrlKey || ev.metaKey) && k === "s") { ev.preventDefault(); save(); return; }
  if ((ev.ctrlKey || ev.metaKey) && k === "z") { ev.preventDefault(); ev.shiftKey ? redo() : undo(); return; }
  if ((ev.ctrlKey || ev.metaKey) && k === "y") { ev.preventDefault(); redo(); return; }
  if (ev.ctrlKey || ev.metaKey || ev.altKey) return;
  if (k === " ") { S.space = true; canvas.style.cursor = "grab"; ev.preventDefault(); }
  if (k === "b") setTool("paint");
  if (k === "e") setTool("erase");
  if (k === "v") setTool("move");
  if (k === "r") setTool("rect");
  if (k === "h") setTool("pan");
  if (k === "g") toggleGrid();
  if (k === "delete" || k === "backspace") { ev.preventDefault(); deleteSelection(); }
  if (k === "escape") select(null);
  const step = 64 / S.view.zoom;
  if (k === "arrowleft") S.view.x -= step;
  if (k === "arrowright") S.view.x += step;
  if (k === "arrowup") S.view.y -= step;
  if (k === "arrowdown") S.view.y += step;
  render();
});
document.addEventListener("keyup", (ev) => {
  if (ev.key === " ") { S.space = false; canvas.style.cursor = ""; }
});

function setTool(tool) {
  S.tool = tool;
  for (const b of document.querySelectorAll("[data-tool]")) b.classList.toggle("active", b.dataset.tool === tool);
  canvas.className = `tool-${tool}`;
  render();
}

function toggleGrid() {
  S.grid = !S.grid;
  localStorage.setItem("grid", S.grid ? "1" : "0");
  $("grid-toggle").classList.toggle("on", S.grid);
  render();
}
$("grid-toggle").addEventListener("click", toggleGrid);
$("grid-toggle").classList.toggle("on", S.grid);
for (const b of document.querySelectorAll("[data-tool]")) b.addEventListener("click", () => setTool(b.dataset.tool));

// --- Paleta ---------------------------------------------------------------

function paletteIcon(drawFn) {
  const c = document.createElement("canvas");
  c.width = c.height = 40;
  const g = c.getContext("2d");
  g.imageSmoothingEnabled = false;
  const paint = () => { g.clearRect(0, 0, 40, 40); drawFn(g); };
  paint();
  return { canvas: c, paint };
}

/** La parte con dibujo (sin el transparente de alrededor) de una celda de la
 *  hoja de sprites: el icono de la paleta se ve grande aunque la celda no. */
const opaqueCache = new Map();
function opaqueBox(img, x0, y0, cell) {
  const key = `${x0},${y0},${cell}`;
  if (opaqueCache.has(key)) return opaqueCache.get(key);
  const c = document.createElement("canvas");
  c.width = c.height = cell;
  const g = c.getContext("2d");
  g.drawImage(img, x0, y0, cell, cell, 0, 0, cell, cell);
  const px = g.getImageData(0, 0, cell, cell).data;
  let minX = cell, minY = cell, maxX = -1, maxY = -1;
  for (let y = 0; y < cell; y++) {
    for (let x = 0; x < cell; x++) {
      if (px[(y * cell + x) * 4 + 3] > 0) {
        minX = Math.min(minX, x); maxX = Math.max(maxX, x);
        minY = Math.min(minY, y); maxY = Math.max(maxY, y);
      }
    }
  }
  const r = maxX < 0 ? { x: x0, y: y0, w: cell, h: cell }
    : { x: x0 + minX, y: y0 + minY, w: maxX - minX + 1, h: maxY - minY + 1 };
  opaqueCache.set(key, r);
  return r;
}

/** Dibuja una imagen (o un trozo) encajada en el icono de 40x40. */
function fit(g, img, sx0 = 0, sy0 = 0, w = img.naturalWidth, h = img.naturalHeight) {
  const k = Math.min(40 / w, 40 / h);
  g.drawImage(img, sx0, sy0, w, h, (40 - w * k) / 2, (40 - h * k) / 2, w * k, h * k);
}

function buildPalette() {
  const root = $("palette-items");
  root.innerHTML = "";
  const repaint = [];
  const section = (title, items) => {
    if (!items.length) return;
    const wrap = document.createElement("div");
    wrap.className = "pal-sec";
    const h = document.createElement("h2");
    h.textContent = title;
    const grid = document.createElement("div");
    grid.className = "items";
    for (const it of items) {
      const btn = document.createElement("button");
      btn.className = "item";
      btn.title = it.label;
      const icon = paletteIcon(it.icon);
      repaint.push(icon.paint);
      btn.append(icon.canvas, Object.assign(document.createElement("span"), { textContent: it.label }));
      btn.addEventListener("click", () => {
        S.brush = it.brush;
        if (it.help) status(it.help);
        if (it.brush.kind === "tile" && elements().terrains?.[it.brush.id]) { S.slopeTerrain = it.brush.id; repaint.forEach((p) => p()); }
        if (S.tool !== "rect" || it.brush.kind !== "tile") setTool("paint");
        for (const b of root.querySelectorAll(".item")) b.classList.toggle("active", b === btn);
      });
      grid.append(btn);
    }
    wrap.append(h, grid);
    root.append(wrap);
  };

  for (const [sec, title] of tileSections()) {
    section(title, Object.entries(elements()[sec] || {}).map(([id, e]) => {
      const img = assetImage(e.image || e.top);
      return { label: e.label || id, brush: { kind: "tile", id }, icon: (g) => ready(img) && fit(g, img) };
    }));
    // Pendientes, del último terreno elegido (= SLOPE_BRUSHES de tools/level-editor.py).
    if (sec === "terrains" && viewMode() === "side" && Object.keys(elements().terrains || {}).length) {
      section("Pendientes", SLOPE_BRUSHES.map(([label, parts]) => ({
        label, brush: { kind: "slope", parts },
        icon: (g) => {
          const img = assetImage(elements().terrains[slopeTerrain()]?.top);
          if (!ready(img)) return;
          const n = parts.length, size = 40 / Math.max(n, 1.25);
          parts.forEach(([dx, shape], i) => {
            const [l, r] = SLOPES[shape];
            const x = (40 - size * n) / 2 + i * size, y = 40 - size - (40 - size) / 2;
            g.save();
            g.beginPath();
            g.moveTo(x, y + size); g.lineTo(x, y + size - l * size); g.lineTo(x + size, y + size - r * size); g.lineTo(x + size, y + size);
            g.closePath(); g.clip();
            g.drawImage(img, x, y, size, size);
            g.restore();
          });
        },
      })));
    }
  }
  const charItem = (type) => ([id, c]) => ({
    label: c.name || id,
    brush: type === "player" ? { kind: "object", type: "player", character: id } : { kind: "object", type: id },
    icon: (g) => {
      const f = spriteFrame(c);
      if (f) {
        const r = opaqueBox(S.sheet, f.sx, f.sy, f.cell);
        fit(g, S.sheet, r.x, r.y, r.w, r.h);
      }
      else { g.fillStyle = colorOf(c.color); g.fillRect(8, 8, 24, 24); }
    },
  });
  section("Jugador", characters("player").map(charItem("player")));
  // Con varios jugadores (⚙ Juego), un inicio para cada uno.
  const maxPlayers = S.project.game?.players?.max || 1;
  if (maxPlayers > 1) {
    const first = characters("player")[0];
    const extra = [];
    for (let slot = 2; slot <= maxPlayers; slot++) {
      const it = charItem("player")(first);
      extra.push({ ...it, label: `Jugador ${slot}`, brush: { ...it.brush, slot } });
    }
    if (first) section("Más jugadores", extra);
  }
  section("Enemigos", characters("enemy").map(charItem("enemy")));
  section("Objetos", Object.entries(elements().objects || {}).map(([id, e]) => {
    const img = e.decor && assetImage(elements().decor?.[e.decor]?.image);
    return {
      label: e.label || id, brush: { kind: "object", type: id },
      icon: (g) => {
        if (ready(img)) fit(g, img);
        else { g.fillStyle = colorOf(e.color, "YELLOW"); g.fillRect(8, 8, 24, 24); }
      },
    };
  }));
  // Sin los dibujos de los objetos (la bandera de la meta...): esos se ponen como objetos.
  const objectArt = new Set(Object.values(elements().objects || {}).map((o) => o.decor).filter(Boolean));
  section("Lógica", Logic.paletteItems());
  section("Decorados", Object.entries(elements().decor || {}).filter(([id]) => !objectArt.has(id)).map(([id, e]) => {
    const img = assetImage(e.image);
    return { label: e.label || id, brush: { kind: "decor", id }, icon: (g) => ready(img) && fit(g, img) };
  }));
  // Los dibujos llegan después: se repintan los iconos al cargar cada uno.
  for (const img of S.images.values()) img.addEventListener("load", () => repaint.forEach((p) => p()));
  S.sheet?.addEventListener("load", () => repaint.forEach((p) => p()));

  const first = root.querySelector(".item");
  if (first && !S.brush) first.click();
  filterPalette();
  renderChars();
}

/** Buscar en las piezas: solo las que tienen ese texto en el nombre. */
function filterPalette() {
  const q = $("palette-filter").value.trim().toLowerCase();
  for (const sec of document.querySelectorAll("#palette-items .pal-sec")) {
    let any = false;
    for (const b of sec.querySelectorAll(".item")) {
      const show = !q || b.title.toLowerCase().includes(q) || sec.querySelector("h2").textContent.toLowerCase().includes(q);
      b.hidden = !show;
      any ||= show;
    }
    sec.hidden = !any;
  }
}
$("palette-filter").addEventListener("input", filterPalette);

// --- Propiedades del nivel ------------------------------------------------

function fillProps() {
  const lv = S.level;
  $("lv-name").value = lv.name || "";
  $("lv-width").value = lv.width;
  $("lv-height").value = lv.height;
  paintBackground();
  const next = $("lv-next");
  next.innerHTML = '<option value="">(fin: pantalla de resultado)</option>' +
    S.project.levels.filter((l) => l !== S.levelName).map((l) => `<option value="${l}">nivel: ${l}</option>`).join("") +
    '<option value="scene:credits">los créditos (fin del juego)</option>';
  next.value = lv.next || "";
  const music = $("lv-music");
  music.innerHTML = '<option value="">(sigue la que sonaba)</option><option value="none">silencio</option>' +
    S.project.music.map((f) => f.split(".")[0]).map((m) => `<option value="${m}">${m}</option>`).join("") +
    '<option value="__upload">⤒ Subir música nueva…</option>';
  music.value = lv.music || "";
  $("lv-show-title").checked = !!lv.show_title;
  fillLayers();
  fillScroll();
  renderLevels();
  Logic.renderProps();
}

// --- Naves: avance de la pantalla y oleadas (core/waves.lua, docs/tecnica/autoscroll.md) ---

const PATHS = { straight: "en línea recta", sine: "haciendo eses", dive: "entra y se para", loop: "da una vuelta", swoop: "baja en curva" };
const AFTER = { leave: "sigue y se va", dive: "se lanza hacia el jugador", stay: "se queda disparando" };
const DIRECTIONS = { right: "hacia la derecha", left: "hacia la izquierda", up: "hacia arriba", down: "hacia abajo" };

function fillScroll() {
  const box = $("scroll-props");
  const on = viewMode() === "autoscroll";
  box.hidden = !on;
  if (!on) { box.replaceChildren(); return; }
  const v = S.level.view;
  const sel = (obj, value, onchange) => {
    const s = document.createElement("select");
    s.innerHTML = Object.entries(obj).map(([k, t]) => `<option value="${k}">${t}</option>`).join("");
    s.value = value;
    s.addEventListener("change", () => changeProp(() => onchange(s.value)));
    return s;
  };
  const num = (value, min, max, step, onchange) => {
    const i = Object.assign(document.createElement("input"), { type: "number", min, max, step, value });
    i.addEventListener("change", () => changeProp(() => onchange(Math.max(min, Math.min(max, Number(i.value) || 0)))));
    return i;
  };
  const label = (text, input) => { const l = document.createElement("label"); l.append(text, input); return l; };
  const enemies = Object.fromEntries(Object.entries(S.project.characters)
    .filter(([, c]) => c.type !== "player" && (c.views || []).includes("autoscroll")).map(([id, c]) => [id, c.name || id]));
  const waves = (S.level.waves ||= []);
  const parts = [
    Object.assign(document.createElement("h2"), { textContent: "La pantalla avanza" }),
    label("Hacia", sel(DIRECTIONS, v.direction || "right", (x) => { v.direction = x; })),
    label("Velocidad (px/s)", num(v.speed ?? 40, 5, 400, 5, (x) => { v.speed = x; })),
    Object.assign(document.createElement("h2"), { textContent: "Oleadas de enemigos" }),
  ];
  if (!Object.keys(enemies).length) parts.push(Object.assign(document.createElement("p"), { className: "small", textContent: "No hay enemigos de naves: créalos en 🧍 Personajes (qué hace: Trayectoria)." }));
  waves.forEach((w, i) => {
    const card = document.createElement("div");
    card.className = "wave";
    const del = Object.assign(document.createElement("button"), { type: "button", textContent: "🗑", title: "Quitar esta oleada" });
    del.addEventListener("click", () => changeProp(() => { waves.splice(i, 1); fillScroll(); }));
    const head = document.createElement("div");
    head.className = "row wave-head";
    head.append(Object.assign(document.createElement("b"), { textContent: `Oleada ${i + 1}` }), del);
    const row = (...els) => { const r = document.createElement("div"); r.className = "row"; r.append(...els); return r; };
    card.append(head,
      label("Sale a los (px recorridos)", num(w.at ?? 0, 0, 100000, 10, (x) => { w.at = x; })),
      label("Enemigo", sel(enemies, w.enemy, (x) => { w.enemy = x; })),
      row(label("Cuántos", num(w.count ?? 1, 1, 50, 1, (x) => { w.count = x; })),
        label("Cada (s)", num(w.interval ?? 0.3, 0.05, 10, 0.05, (x) => { w.interval = x; }))),
      label("Cómo se mueven", sel(PATHS, typeof w.path === "string" ? w.path : "straight", (x) => { w.path = x; })),
      label("Por dónde entran (0 a 1)", num(w.lane ?? 0.5, 0, 1, 0.05, (x) => { w.lane = x; })),
      label("Al acabar", sel(AFTER, w.after || "leave", (x) => { w.after = x; })));
    parts.push(card);
  });
  const add = Object.assign(document.createElement("button"), { type: "button", textContent: "＋ Oleada" });
  add.addEventListener("click", () => changeProp(() => {
    const last = waves.reduce((m, w) => Math.max(m, w.at || 0), -200);
    waves.push({ at: last + 200, enemy: Object.keys(enemies)[0] || "", count: 5, interval: 0.3, path: "straight", lane: 0.5 });
    fillScroll();
  }));
  parts.push(add);
  box.replaceChildren(...parts);
}

/** Dónde entra cada oleada (la línea del borde de la pantalla cuando la cámara ha avanzado `at`). */
function drawWaves() {
  if (viewMode() !== "autoscroll") return;
  const scr = S.project.screen, T = ts(), z = S.view.zoom;
  const W = S.level.width * T, H = S.level.height * T;
  const dir = S.level.view?.direction || "right";
  ctx.save();
  ctx.font = "11px system-ui";
  (S.level.waves || []).forEach((w, i) => {
    const at = w.at || 0;
    const horizontal = dir === "right" || dir === "left";
    const pos = dir === "right" ? at + scr.w : dir === "left" ? W - scr.w - at : dir === "down" ? at + scr.h : H - scr.h - at;
    ctx.strokeStyle = "rgba(255,119,168,0.9)";
    ctx.setLineDash([6, 4]);
    ctx.beginPath();
    if (horizontal) { ctx.moveTo(sx(pos), sy(0)); ctx.lineTo(sx(pos), sy(H)); } else { ctx.moveTo(sx(0), sy(pos)); ctx.lineTo(sx(W), sy(pos)); }
    ctx.stroke();
    ctx.setLineDash([]);
    const text = `oleada ${i + 1}: ${w.count || 1}× ${S.project.characters[w.enemy]?.name || w.enemy || "?"}`;
    const lane = Math.max(0, Math.min(1, w.lane ?? 0.5));
    const tx = horizontal ? sx(pos) + 4 : sx(lane * W), ty = horizontal ? sy(lane * H) : sy(pos) - 4;
    ctx.fillStyle = "rgba(0,0,0,0.6)";
    ctx.fillRect(tx - 2, ty - 11, ctx.measureText(text).width + 6, 14);
    ctx.fillStyle = "#ff77a8";
    ctx.fillText(text, tx, ty);
  });
  ctx.restore();
}

/** El panel de decorados: dónde se ponen y las capas de fondo. */
function fillLayers() {
  if (S.layer >= layers().length) S.layer = -1;
  const sel = $("lv-place");
  sel.innerHTML = '<option value="back">en el nivel, detrás de los personajes</option>' +
    '<option value="front">en el nivel, delante de los personajes</option>' +
    layers().map((l, i) => `<option value="${i}">fondo: ${l.name || `capa ${i + 1}`}</option>`).join("");
  sel.value = S.layer >= 0 ? String(S.layer) : S.decorFront ? "front" : "back";
  const layer = currentLayer();
  if (layer) {
    $("layer-name").value = layer.name || "";
    $("layer-factor").value = layer.factor ?? 0.5;
    $("layer-factor-out").textContent = `×${layer.factor ?? 0.5}`;
    $("layer-repeat").value = layer.repeat || 0;
  }
}

function changeProp(fn) {
  const before = snapshot();
  fn();
  if (before !== snapshot()) pushUndo(before);
}

$("lv-name").addEventListener("change", (ev) => { changeProp(() => { S.level.name = ev.target.value.trim(); }); renderLevels(); });
$("lv-next").addEventListener("change", (ev) => changeProp(() => {
  if (ev.target.value) S.level.next = ev.target.value; else delete S.level.next;
}));
$("lv-music").addEventListener("change", async (ev) => {
  let value = ev.target.value;
  if (value === "__upload") {
    ev.target.value = S.level.music || "";   // mientras se sube, la de antes
    value = await uploadMusic();             // recarga el proyecto (y este desplegable)
    if (!value) return;
  }
  changeProp(() => {
    if (value) S.level.music = value; else delete S.level.music;
  });
  $("lv-music").value = S.level.music || "";
});
$("lv-show-title").addEventListener("change", (ev) => changeProp(() => {
  if (ev.target.checked) S.level.show_title = true; else delete S.level.show_title;
}));
$("lv-place").addEventListener("change", (ev) => {
  const v = ev.target.value;
  S.layer = v === "back" || v === "front" ? -1 : Number(v);
  if (S.layer < 0) S.decorFront = v === "front";
  S.sel = S.layer >= 0 ? { kind: "layer", i: S.layer } : null;
  fillLayers();
  refreshPanels();
  render();
});
$("layer-add").addEventListener("click", () => changeProp(() => {
  layers().push({ name: `Fondo ${layers().length + 1}`, factor: 0.5, repeat: 0, items: [] });
  S.layer = layers().length - 1;
  S.sel = { kind: "layer", i: S.layer };
  fillLayers();
  status("Capa de fondo nueva: pon decorados en ella (cuanto más pequeño el factor, más lejos parece).");
}));
$("layer-del").addEventListener("click", () => {
  const layer = currentLayer();
  if (!layer || !confirm(`¿Borrar la capa «${layer.name}» y lo que tiene?`)) return;
  changeProp(() => { layers().splice(S.layer, 1); S.layer = -1; S.sel = null; fillLayers(); });
});
$("layer-name").addEventListener("change", (ev) => changeProp(() => { currentLayer().name = ev.target.value.trim() || "Fondo"; fillLayers(); }));
$("layer-factor").addEventListener("input", (ev) => { $("layer-factor-out").textContent = `×${ev.target.value}`; });
$("layer-factor").addEventListener("change", (ev) => changeProp(() => { currentLayer().factor = Number(ev.target.value); }));
$("layer-repeat").addEventListener("change", (ev) => changeProp(() => {
  currentLayer().repeat = Math.max(0, Math.min(10000, Math.round(Number(ev.target.value) || 0)));
}));
for (const key of ["width", "height"]) {
  $(`lv-${key}`).addEventListener("change", (ev) => {
    const min = key === "width" ? 10 : 6, max = key === "width" ? 1000 : 200;
    const n = Math.max(min, Math.min(max, Math.round(Number(ev.target.value) || 0)));
    ev.target.value = n;
    changeProp(() => resizeLevel(key, n));
  });
}

/** Cambia el tamaño; lo que se queda fuera se quita (el inicio del jugador, se mete dentro). */
function resizeLevel(key, n) {
  S.level[key] = n;
  for (const [k, t] of S.tiles) if (!inside(t.x, t.y)) S.tiles.delete(k);
  const W = S.level.width * ts(), H = S.level.height * ts();
  S.level.objects = S.level.objects.filter((o) => o.type === "player" || (o.x <= W && o.y <= H));
  const p = S.level.objects.find((o) => o.type === "player");
  if (p) { p.x = Math.min(p.x, W - ts() / 2); p.y = Math.min(p.y, H); }
}

// --- Proyectos y niveles --------------------------------------------------

function setLevel(level, name) {
  S.level = level;
  if (name !== S.levelName) { S.layer = -1; S.sel = null; S.hiddenIds.clear(); S.hideTiles = false; }
  S.levelName = name;
  S.level.objects ||= [];
  S.tiles = new Map(level.tiles.map((t) => [`${t.x},${t.y}`, t]));
  fillProps();
}

async function openProject(name) {
  S.project = await api("GET", `/api/projects/${name}`);
  S.images.clear();
  opaqueCache.clear();
  S.stamp = Date.now();
  S.sheet = loadImage(fileUrl("src/sprites.png"));
  S.brush = null;
  localStorage.setItem("project", name);
  fillLevelSelect();
  const last = localStorage.getItem(`level:${name}`);
  await openLevel(S.project.levels.includes(last) ? last : S.project.levels[0]);
  buildPalette();
}

/** Vuelve a leer el proyecto (tras cambiar dibujos, personajes o el juego)
 *  sin tocar el nivel que se está editando ni sus cambios sin guardar. */
async function reloadProject() {
  S.project = await api("GET", `/api/projects/${S.project.name}`);
  S.stamp = Date.now();
  S.images.clear();
  opaqueCache.clear();
  S.sheet = loadImage(fileUrl("src/sprites.png"));
  if (S.brush?.kind === "tile" && !tileElement(S.brush.id)) S.brush = null;
  if (S.brush?.kind === "object" && !elements().objects?.[S.brush.type] && !S.project.characters[S.brush.character || S.brush.type]) S.brush = null;
  fillProps();
  buildPalette();
  render();
}

async function openLevel(name) {
  if (!name) return;
  const level = await api("GET", `/api/projects/${S.project.name}/levels/${name}`);
  setLevel(level, name);
  S.undo = []; S.redo = [];
  S.dirty = false;
  updateTitle();
  $("level").value = name;
  localStorage.setItem(`level:${S.project.name}`, name);
  // Encuadre: abajo a la izquierda, donde suele empezar, con el zoom con el que cabe en altura.
  const r = canvas.getBoundingClientRect();
  const H = level.height * level.tile_size;
  S.view.zoom = [...ZOOMS].reverse().find((z) => H * z <= r.height - 24) || ZOOMS[0];
  // (A la izquierda, sitio para la barra de herramientas que flota encima.)
  S.view.x = -64 / S.view.zoom;
  S.view.y = H - (r.height - 16) / S.view.zoom;
  buildPalette();
  render();
}

async function refreshProjects(select) {
  const { projects } = await api("GET", "/api/projects");
  $("project").innerHTML = projects.map((p) => `<option value="${p.name}">${p.title || p.name} (${p.name})</option>`).join("");
  const want = select || localStorage.getItem("project");
  const name = projects.some((p) => p.name === want) ? want : projects[0]?.name;
  if (name) {
    $("project").value = name;
    await openProject(name);
  } else {
    newProject();
  }
}

async function save() {
  if (!S.level) return false;
  try {
    S.level.tiles = sortedTiles();
    await api("PUT", `/api/projects/${S.project.name}/levels/${S.levelName}`, S.level);
    S.dirty = false;
    updateTitle();
    status(`Guardado ${S.levelName} (${new Date().toLocaleTimeString()})`);
    // La copia de seguridad se sube en segundo plano: su estado, en un momento.
    setTimeout(refreshBackup, 3000);
    return true;
  } catch (e) {
    status(`No se pudo guardar: ${e.message}`, true);
    return false;
  }
}

function confirmDiscard() {
  return !S.dirty || confirm("Hay cambios sin guardar en este nivel. ¿Descartarlos?");
}

$("project").addEventListener("change", async (ev) => {
  if (!confirmDiscard()) { ev.target.value = S.project.name; return; }
  await openProject(ev.target.value).catch((e) => status(e.message, true));
});
$("level").addEventListener("change", (ev) => switchLevel(ev.target.value));
$("undo").addEventListener("click", undo);
$("redo").addEventListener("click", redo);
$("save").addEventListener("click", save);
window.addEventListener("beforeunload", (ev) => { if (S.dirty) ev.preventDefault(); });

// --- Diálogos -------------------------------------------------------------

async function newProject() {
  if (!confirmDiscard()) return;
  const { templates } = await api("GET", "/api/projects");
  const v = await ask("Proyecto nuevo",
    [{ label: "Nombre de la carpeta", placeholder: "mi_juego" }, { label: "Título del juego", placeholder: "Mi juego" },
      { label: "Tipo de juego", value: "plataformas", options: (templates || ["plataformas"]).map((t) => [t, TEMPLATE_NAMES[t] || t]) }],
    ([n, t]) => nameError(n) || (t ? "" : "Falta el título."));
  if (!v) return;
  try {
    await api("POST", "/api/projects", { name: v[0], title: v[1], template: v[2] });
    await refreshProjects(v[0]);
    status(`Proyecto ${v[0]} creado`);
  } catch (e) { status(e.message, true); }
}

/** Un nivel nuevo (= new_level de tools/level-editor.py):
 *  - de lado: suelo en las dos filas de abajo y el jugador al principio;
 *  - desde arriba: suelo y un muro alrededor, el jugador en medio;
 *  - naves: el fondo lleno, la pantalla avanza a la derecha y sin oleadas. */
function blankLevel(title, mode = viewMode()) {
  const T = S.level?.tile_size || elements().tile_size || 32;
  const players = Object.entries(S.project.characters).filter(([, c]) => c.type === "player");
  const player = (players.find(([, c]) => (c.views || ["side"]).includes(mode)) || players[0])?.[0];
  const first = (group, fallback) => Object.keys(elements()[group] || {})[0] || fallback;
  const tiles = [];
  const base = { version: 1, name: title, view: { mode }, tile_size: T, decor: [], parallax: [] };
  if (mode === "top") {
    const width = 40, height = 23, floor = first("floors", "meadow"), wall = first("terrains", "stone");
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      const edge = x === 0 || y === 0 || x === width - 1 || y === height - 1;
      tiles.push({ x, y, t: edge ? wall : floor });
    }
    return { ...base, width, height, background: "DARK_GREEN", tiles,
      objects: [{ type: "player", character: player, x: (width / 2) * T + T / 2, y: (height / 2 + 1) * T }] };
  }
  if (mode === "autoscroll") {
    const width = 60, height = Math.ceil((S.project.screen?.h || 360) / T), floor = first("floors", "sea");
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) tiles.push({ x, y, t: floor });
    return { ...base, view: { mode, direction: "right", speed: 40 }, width, height, background: "DARK_BLUE",
      map: { enabled: false }, tiles, waves: [],
      objects: [{ type: "player", character: player, x: 3 * T, y: Math.round(height * T / 2) }] };
  }
  const width = 100, height = 12, ground = first("terrains", "grass");
  for (let x = 0; x < width; x++) for (const y of [height - 2, height - 1]) tiles.push({ x, y, t: ground });
  return { ...base, width, height, background: "BLUE", tiles,
    objects: [{ type: "player", character: player, x: T * 2, y: (height - 2) * T }] };
}

async function newLevel() {
  if (!confirmDiscard()) return;
  const n = S.project.levels.length + 1;
  const v = await ask("Nivel nuevo",
    [{ label: "Nombre del archivo", value: `nivel${n}` }, { label: "Título", value: `Nivel ${n}` },
      { label: "Cómo se juega", value: viewMode(), options: Object.entries(VIEW_NAMES) }],
    ([name]) => nameError(name) || (S.project.levels.includes(name) ? "Ya hay un nivel con ese nombre." : ""));
  if (!v) return;
  try {
    await api("PUT", `/api/projects/${S.project.name}/levels/${v[0]}`, blankLevel(v[1] || v[0], v[2]));
    S.project.levels.push(v[0]);
    fillLevelSelect();
    await openLevel(v[0]);
  } catch (e) { status(e.message, true); }
}

$("new-project").addEventListener("click", newProject);
$("new-level").addEventListener("click", newLevel);
$("new-level-2").addEventListener("click", newLevel);

// --- Probar ---------------------------------------------------------------

let logTimer = null;

async function play() {
  if (!(await save())) return;
  const mode = $("play-mode").value;
  localStorage.setItem("play-mode", mode);
  $("play").disabled = true;
  try {
    if (mode === "web") {
      status("Preparando el juego para el navegador…");
      const { url } = await api("POST", `/api/projects/${S.project.name}/play-web`, { level: S.levelName });
      $("web-frame").src = url;
      $("web-link").href = url;
      $("web-player").showModal();
      status("Jugando en el navegador");
    } else {
      await api("POST", `/api/projects/${S.project.name}/play`, { level: S.levelName });
      status("Jugando en una ventana aparte");
      watchLog();
    }
  } catch (e) {
    status(e.message, true);
  } finally {
    $("play").disabled = false;
  }
}

/** Muestra la salida del juego mientras está abierto (los errores de Lua salen ahí). */
function watchLog() {
  clearInterval(logTimer);
  const tick = async () => {
    try {
      const { log, playing } = await api("GET", `/api/projects/${S.project.name}/log`);
      $("log").textContent = log;
      $("log").scrollTop = $("log").scrollHeight;
      if (playing !== S.project.name) clearInterval(logTimer);
    } catch { clearInterval(logTimer); }
  };
  setTimeout(tick, 800);
  logTimer = setInterval(tick, 2000);
}

$("play").addEventListener("click", play);

// --- Exportar -------------------------------------------------------------

$("export").addEventListener("click", () => {
  $("export-result").textContent = "";
  $("export-dialog").showModal();
});

for (const btn of document.querySelectorAll("[data-target]")) {
  btn.addEventListener("click", async () => {
    if (!(await save())) return;
    const target = btn.dataset.target;
    const all = document.querySelectorAll("[data-target]");
    all.forEach((b) => { b.disabled = true; });
    const result = $("export-result");
    result.textContent = `Exportando para ${btn.textContent.split("\n")[0].trim()}…` +
      (target === "android" ? " (la primera vez tarda varios minutos)" : "");
    const t0 = Date.now();
    try {
      const { url } = await api("POST", `/api/projects/${S.project.name}/export`, { target });
      const secs = Math.round((Date.now() - t0) / 1000);
      const name = url.split("/").pop();
      result.innerHTML = "";
      result.append(`Listo en ${secs} s: `, Object.assign(document.createElement("a"), { href: url, download: name, textContent: `descargar ${name}` }));
    } catch (e) {
      result.textContent = `No se pudo exportar: ${e.message}`;
    } finally {
      all.forEach((b) => { b.disabled = false; });
    }
  });
}
$("web-player").addEventListener("close", () => { $("web-frame").src = "about:blank"; });
// En ventana solo tiene sentido si el servidor está en este ordenador.
const sameMachine = ["localhost", "127.0.0.1", "[::1]"].includes(location.hostname);
$("play-mode").value = localStorage.getItem("play-mode") || (sameMachine ? "window" : "web");

// --- Copia de seguridad ---------------------------------------------------

function showBackup({ config, status }) {
  const btn = $("backup");
  btn.classList.toggle("ok", config.enabled && !status.error);
  btn.classList.toggle("fail", config.enabled && !!status.error);
  btn.title = !config.enabled ? "Copia de seguridad en GitHub (desactivada)"
    : status.error ? `Copia de seguridad: ${status.error}`
    : `Copia de seguridad: subida ${status.last_push || "pendiente"}`;
  const lines = [];
  if (status.last_commit) lines.push(`Último guardado: ${status.last_commit}`);
  lines.push(status.pushing ? "Subiendo a GitHub…" : `Última subida a GitHub: ${status.last_push || "todavía ninguna"}`);
  $("bk-status").textContent = config.enabled ? lines.join(" · ") : "Desactivada.";
  $("bk-error").textContent = status.error || "";
}

async function refreshBackup() {
  try { showBackup(await api("GET", "/api/backup")); } catch { /* sin servidor */ }
}

$("backup").addEventListener("click", async () => {
  const data = await api("GET", "/api/backup");
  const c = data.config;
  $("bk-enabled").checked = c.enabled;
  $("bk-remote").value = c.remote;
  $("bk-user").value = c.user;
  $("bk-token").value = "";
  $("bk-token").placeholder = c.has_token ? "(guardado: escribe otro para cambiarlo)" : "github_pat_…";
  $("bk-name").value = c.author_name;
  $("bk-email").value = c.author_email;
  showBackup(data);
  $("backup-dialog").showModal();
});

$("bk-save").addEventListener("click", async () => {
  try {
    const data = await api("PUT", "/api/backup", {
      enabled: $("bk-enabled").checked, remote: $("bk-remote").value, user: $("bk-user").value,
      token: $("bk-token").value, author_name: $("bk-name").value, author_email: $("bk-email").value,
    });
    $("bk-token").value = "";
    $("bk-token").placeholder = data.config.has_token ? "(guardado: escribe otro para cambiarlo)" : "github_pat_…";
    showBackup(data);
    $("bk-status").textContent = "Configuración guardada. " + $("bk-status").textContent;
  } catch (e) { $("bk-error").textContent = e.message; }
});

$("bk-now").addEventListener("click", async () => {
  $("bk-now").disabled = true;
  $("bk-error").textContent = "";
  $("bk-status").textContent = "Subiendo a GitHub…";
  try {
    await api("POST", "/api/backup/now");
  } catch (e) { $("bk-error").textContent = e.message; }
  await refreshBackup();
  $("bk-now").disabled = false;
});

// --- Selección y panel de la derecha (Escena y Propiedades) -------------

function select(sel) {
  S.sel = sel;
  if (sel?.kind === "item" && sel.layer !== currentLayer()) S.layer = layers().indexOf(sel.layer);
  refreshPanels();
  render();
}

function refreshPanels() {
  if (!S.level) return;
  renderScene();
  renderSelection();
}

/** Quita lo seleccionado (tecla Supr o el botón de las propiedades). */
function deleteSelection() {
  const sel = S.sel;
  if (!sel || sel.kind === "layer") return;
  if (sel.kind === "mech" || sel.kind === "trigger") { changeProp(() => Logic.remove(sel)); return; }
  if (sel.kind === "object" && sel.ref.type === "player" && (sel.ref.slot || 1) === 1) {
    status("El inicio del jugador no se borra: muévelo o ponlo en otro sitio.", true);
    return;
  }
  S.sel = null;
  changeProp(() => {
    if (sel.kind === "object") S.level.objects = S.level.objects.filter((o) => o !== sel.ref);
    if (sel.kind === "decor") S.level.decor = S.level.decor.filter((d) => d !== sel.ref);
    if (sel.kind === "item") sel.layer.items = sel.layer.items.filter((d) => d !== sel.ref);
  });
  refreshPanels();
}

/** Copia de lo seleccionado, una casilla a la derecha. */
function duplicateSelection() {
  const sel = S.sel;
  if (!sel?.ref || (sel.kind === "object" && sel.ref.type === "player")) return;
  const copy = { ...structuredClone(sel.ref), x: sel.ref.x + ts() };
  changeProp(() => {
    if (sel.kind === "object") S.level.objects.push(copy);
    if (sel.kind === "decor") S.level.decor.push(copy);
    if (sel.kind === "item") sel.layer.items.push(copy);
  });
  select({ ...sel, ref: copy });
}

function selectFromList(sel, box) {
  setTool("move");
  if (sel.kind === "mech" || sel.kind === "trigger") Logic.select(sel);
  else select(sel);
  if (box) centerIfOut(box);
}

/** Centra la vista en la caja (px del mundo) si no se ve. */
function centerIfOut(b) {
  const r = canvas.getBoundingClientRect(), z = S.view.zoom;
  const inView = sx(b.x) >= 0 && sy(b.y) >= 0 && sx(b.x + b.w) <= r.width && sy(b.y + b.h) <= r.height;
  if (!inView) centerOn(b);
}

function eyeButton(isHidden, onToggle) {
  return el("button", {
    type: "button", class: `eye${isHidden ? " off" : ""}`, title: isHidden ? "Enseñar" : "Ocultar (solo en el editor)",
    onclick: (ev) => { ev.stopPropagation(); onToggle(); refreshPanels(); render(); },
  }, isHidden ? "◌" : "👁");
}

/** Lista de todo lo que hay en el nivel, por grupos, con un ojo para ocultar cada cosa. */
function renderScene() {
  const root = $("scene-list");
  const groups = [];
  const toggleRef = (o) => (S.hidden.has(o) ? S.hidden.delete(o) : S.hidden.add(o));
  const row = (label, { on, hidden, toggle, pick, title }) => el("div", {
    class: `sc-row${on ? " on" : ""}${hidden ? " off" : ""}`, title: title || label, onclick: pick,
  }, toggle ? eyeButton(hidden, toggle) : el("span", { class: "eye" }, "·"), el("span", {}, label));
  const group = (key, title, rows, groupEye) => {
    if (!rows.length && !groupEye) return;
    const folded = S.folded.has(key);
    const head = el("div", {
      class: "sc-ghead", onclick: () => { folded ? S.folded.delete(key) : S.folded.add(key); renderScene(); },
    }, el("span", {}, folded ? "▸" : "▾"), groupEye || null, el("span", {}, title), el("span", { class: "n" }, String(rows.length)));
    groups.push(el("div", { class: "sc-group" }, head, folded ? null : rows));
  };
  const refRows = (list, kind, label, boxOf) => list.map((o) => row(label(o), {
    on: S.sel?.ref === o, hidden: S.hidden.has(o), toggle: () => toggleRef(o),
    pick: () => selectFromList(kind === "item" ? { kind, ref: o, layer: currentLayer() } : { kind, ref: o }, boxOf?.(o)),
  }));
  const groupEyeFor = (list) => list.length ? eyeButton(list.every((o) => S.hidden.has(o)), () => {
    const hide = !list.every((o) => S.hidden.has(o));
    for (const o of list) hide ? S.hidden.add(o) : S.hidden.delete(o);
  }) : null;
  const decorLabel = (d) => elements().decor?.[d.id]?.label || d.id;
  const decorBox = (d) => { const [w, h] = decorSize(d.id); return { x: d.x, y: d.y, w, h }; };

  group("layers", "Fondos (parallax)", layers().map((l, i) => row(l.name || `capa ${i + 1}`, {
    on: S.sel?.kind === "layer" && S.layer === i, hidden: S.hidden.has(l), toggle: () => toggleRef(l),
    pick: () => { S.layer = i; fillLayers(); select({ kind: "layer", i }); },
  })), null);
  const layer = currentLayer();
  if (layer) group("items", `En «${layer.name || "la capa"}»`, refRows(layer.items || [], "item", decorLabel), groupEyeFor(layer.items || []));
  const decor = S.level.decor || [];
  const back = decor.filter((d) => !d.front), front = decor.filter((d) => d.front);
  group("back", "Decorados detrás", refRows(back, "decor", decorLabel, decorBox), groupEyeFor(back));
  group("tiles", "Baldosas", [row(`${S.tiles.size} baldosas`, {
    hidden: S.hideTiles, toggle: () => { S.hideTiles = !S.hideTiles; }, pick: () => {},
  })], null);
  const objs = S.level.objects;
  const withSprite = (o, text) => (o.sprite ? `${text} (como ${spriteLabel(o.sprite)})` : text);
  const objLabel = (o) => withSprite(o, o.type === "player" ? `${(o.slot || 1) > 1 ? `Jugador ${o.slot}` : "Inicio"} · ${objectLabel(o)}` : objectLabel(o));
  group("objects", "Personajes y objetos", refRows(objs, "object", objLabel, objectBox), groupEyeFor(objs));
  group("front", "Decorados delante", refRows(front, "decor", decorLabel, decorBox), groupEyeFor(front));
  const T = ts();
  group("logic", "Lógica", Logic.sceneItems().map((it) => row(it.label, {
    on: S.sel?.id === it.sel.id, hidden: S.hiddenIds.has(it.sel.id),
    toggle: () => (S.hiddenIds.has(it.sel.id) ? S.hiddenIds.delete(it.sel.id) : S.hiddenIds.add(it.sel.id)),
    pick: () => {
      const b = Logic.boxOf(it.sel);
      selectFromList(it.sel, b && { x: b.x * T, y: b.y * T, w: b.w * T, h: b.h * T });
    },
  })), null);
  root.replaceChildren(...groups);
}

/** Icono (40×40) de un objeto del nivel o de un personaje. */
function objectIcon(o) {
  const c = objectCharacter(o);
  return paletteIcon((g) => {
    const f = c && spriteFrame(c, objectSprite(o));
    if (f) { const r = opaqueBox(S.sheet, f.sx, f.sy, f.cell); fit(g, S.sheet, r.x, r.y, r.w, r.h); return; }
    const e = elements().objects?.[o.type];
    const img = e?.decor && assetImage(elements().decor?.[e.decor]?.image);
    if (ready(img)) fit(g, img);
    else { g.fillStyle = colorOf(c?.color || e?.color, "YELLOW"); g.fillRect(8, 8, 24, 24); }
  }).canvas;
}

const behaviorLabel = (c) => (S.project.behaviors?.[c?.behavior]?.label || c?.behavior || "").split(" (")[0];

/** Qué hace un objeto del catálogo (moneda, meta...), en palabras. */
function objectDoes(e) {
  if (!e) return "";
  if (e.pickup?.startsWith("ability:")) return "Se recoge y da una habilidad nueva.";
  if (e.pickup) return `Se recoge (${e.pickup}).`;
  if (e.rest) return "Para descansar y guardar la partida.";
  if (e.unique) return "Solo hay uno por nivel.";
  return "";
}

function numberInput(value, onchange, step = 1) {
  const i = el("input", { type: "number", step, value: Math.round(value) });
  i.addEventListener("change", () => onchange(Math.round(Number(i.value) || 0)));
  return i;
}

/** Propiedades de lo seleccionado; sin nada, una ayuda. */
function renderSelection() {
  const box = $("sel-props");
  const sel = S.sel;
  const showLayer = sel?.kind === "layer" && !!currentLayer();
  $("layer-props").hidden = !showLayer;
  let parts;
  if (sel?.kind === "mech" || sel?.kind === "trigger") parts = Logic.selectionProps();
  else if (sel?.kind === "object" && S.level.objects.includes(sel.ref)) parts = objectProps(sel.ref);
  else if (sel?.kind === "decor" && (S.level.decor || []).includes(sel.ref)) parts = decorProps(sel.ref, false);
  else if (sel?.kind === "item" && sel.layer.items?.includes(sel.ref)) parts = decorProps(sel.ref, true);
  else if (showLayer) parts = [el("div", { class: "sel-head" }, el("b", {}, "Capa de fondo"))];
  else parts = [el("p", { class: "small" }, "Nada seleccionado. Con ➤ (V) haz clic en algo del nivel, o en la lista de arriba, para ver y cambiar sus propiedades. Las del nivel están en la pestaña Niveles (a la izquierda).")];
  box.replaceChildren(...parts);
}

function objectProps(o) {
  const isPlayer = o.type === "player";
  const c = objectCharacter(o);
  const e = elements().objects?.[o.type];
  const charId = isPlayer ? o.character : o.type;
  const kind = isPlayer ? `Jugador ${o.slot || 1} (dónde empieza)` : c ? "Enemigo" : "Objeto";
  const out = [el("div", { class: "sel-head" }, objectIcon(o), el("div", {}, el("b", {}, objectLabel(o)), el("div", { class: "small" }, kind)))];

  // El "script": el personaje (comportamiento, física, poses) u objeto que es.
  const script = el("select", {});
  const opt = ([id, x]) => el("option", { value: id }, x.name || x.label || id);
  if (isPlayer) script.append(...characters("player").map(opt));
  else {
    const enemies = characters("enemy"), objects = Object.entries(elements().objects || {});
    if (enemies.length) script.append(el("optgroup", { label: "Enemigos" }, enemies.map(opt)));
    if (objects.length) script.append(el("optgroup", { label: "Objetos" }, objects.map(opt)));
  }
  if (![...script.options].some((x) => x.value === charId)) script.append(el("option", { value: charId }, objectLabel(o)));
  script.value = charId;
  script.addEventListener("change", () => changeProp(() => {
    if (isPlayer) o.character = script.value;
    else {
      if (elements().objects?.[script.value]?.unique) S.level.objects = S.level.objects.filter((x) => x === o || x.type !== script.value);
      o.type = script.value;
    }
  }));
  if (c) {
    // El dibujo va aparte del script: cualquiera sirve (el de un enemigo para el jugador...).
    const pic = el("select", {},
      el("option", { value: "" }, `(el de su script${c.sprite ? `: ${spriteLabel(c.sprite)}` : ""})`),
      Object.keys(S.project.sprites || {}).map((n) => el("option", { value: n }, spriteLabel(n))));
    pic.value = o.sprite && S.project.sprites?.[o.sprite] ? o.sprite : "";
    pic.addEventListener("change", () => changeProp(() => { if (pic.value) o.sprite = pic.value; else delete o.sprite; }));
    out.push(el("label", {}, "Dibujo (cómo se ve)", pic));
  }
  out.push(el("label", {}, "Script (qué es y qué hace)", script));
  if (c) {
    out.push(el("div", { class: "behavior" }, el("span", { class: "puzzle" }, "🧩"),
      el("div", {}, el("b", {}, behaviorLabel(c) || "sin comportamiento"),
        el("span", { class: "small" }, "comportamiento, física, poses y stats"),
        el("button", { type: "button", class: "link", onclick: () => openCharacters(charId) }, "✎ Editar script"))));
  } else if (objectDoes(e)) {
    out.push(el("p", { class: "small" }, objectDoes(e)));
  }
  out.push(el("div", { class: "row" },
    el("label", {}, "X", numberInput(o.x, (v) => changeProp(() => { o.x = v; }))),
    el("label", {}, "Y (los pies)", numberInput(o.y, (v) => changeProp(() => { o.y = v; })))));
  const actions = [el("button", { type: "button", onclick: () => centerOn(objectBox(o)) }, "◎ Centrar")];
  if (!isPlayer) actions.push(el("button", { type: "button", onclick: duplicateSelection }, "⧉ Duplicar"));
  if (!isPlayer || (o.slot || 1) > 1) actions.push(el("button", { type: "button", onclick: deleteSelection }, "🗑 Borrar"));
  out.push(el("div", { class: "sel-actions" }, actions));
  return out;
}

function decorProps(d, inLayer) {
  const icon = paletteIcon((g) => { const img = decorImage(d.id); if (ready(img)) fit(g, img); }).canvas;
  const out = [el("div", { class: "sel-head" }, icon, el("div", {},
    el("b", {}, elements().decor?.[d.id]?.label || d.id),
    el("div", { class: "small" }, inLayer ? `Decorado de «${currentLayer()?.name || "la capa"}»` : "Decorado")))];
  const pick = el("select", {}, Object.entries(elements().decor || {}).map(([id, x]) => el("option", { value: id }, x.label || id)));
  pick.value = d.id;
  pick.addEventListener("change", () => changeProp(() => { d.id = pick.value; }));
  out.push(el("label", {}, "Dibujo", pick));
  out.push(el("div", { class: "row" },
    el("label", {}, "X", numberInput(d.x, (v) => changeProp(() => { d.x = v; }))),
    el("label", {}, "Y", numberInput(d.y, (v) => changeProp(() => { d.y = v; })))));
  if (!inLayer) {
    const front = el("input", { type: "checkbox", checked: !!d.front });
    front.addEventListener("change", () => changeProp(() => { if (front.checked) d.front = true; else delete d.front; }));
    out.push(el("label", { class: "check" }, front, "Delante de los personajes"));
  }
  out.push(el("div", { class: "sel-actions" },
    el("button", { type: "button", onclick: duplicateSelection }, "⧉ Duplicar"),
    el("button", { type: "button", onclick: deleteSelection }, "🗑 Borrar")));
  return out;
}

$("ins-fold").addEventListener("click", () => {
  const f = $("scene-box").classList.toggle("folded");
  $("ins-fold").textContent = f ? "▸" : "▾";
});

// --- Color de fondo (barra flotante y pestaña Niveles) -------------------

function swatches(root, onPick) {
  root.replaceChildren(...Object.entries(COLORS).map(([name, css]) => el("button", {
    type: "button", title: name.toLowerCase().replace("_", " "), style: { background: css },
    class: (S.level?.background || "BLUE") === name ? "on" : "", onclick: () => onPick(name),
  })));
}

function setBackground(name) {
  changeProp(() => { S.level.background = name; });
  paintBackground();
}

function paintBackground() {
  $("bg-swatch").style.background = COLORS[S.level.background] || COLORS.BLUE;
  $("lv-bg").classList.add("swatches");
  swatches($("lv-bg"), setBackground);
  if (!$("bg-pop").hidden) swatches($("bg-pop").firstChild, setBackground);
}

$("bg-btn").addEventListener("click", (ev) => {
  ev.stopPropagation();
  const pop = $("bg-pop");
  pop.hidden = !pop.hidden;
  if (!pop.hidden) {
    const grid = el("div", { class: "swatches" });
    pop.replaceChildren(el("div", { class: "small" }, "Color de fondo del nivel"), grid);
    swatches(grid, (name) => { setBackground(name); pop.hidden = true; });
  }
});
document.addEventListener("click", (ev) => { if (!ev.target.closest("#bg-pop")) $("bg-pop").hidden = true; });

// --- Minimapa -------------------------------------------------------------

let miniTimer = null;
function scheduleMinimap() {
  if (!miniTimer) miniTimer = setTimeout(() => { miniTimer = null; drawMinimap(); }, 150);
}

function miniScale() {
  const T = ts();
  return Math.min(170 / (S.level.width * T), 110 / (S.level.height * T));
}

function drawMinimap() {
  if (!S.level) return;
  const mc = $("minimap"), g = mc.getContext("2d");
  const T = ts(), k = miniScale();
  const w = Math.max(24, Math.round(S.level.width * T * k)), h = Math.max(12, Math.round(S.level.height * T * k));
  if (mc.width !== w || mc.height !== h) { mc.width = w; mc.height = h; }
  g.imageSmoothingEnabled = false;
  g.fillStyle = COLORS[S.level.background] || COLORS.BLUE;
  g.fillRect(0, 0, w, h);
  const size = Math.max(1, Math.ceil(T * k));
  if (!S.hideTiles) {
    for (const t of S.tiles.values()) {
      const img = tileImage(t);
      if (ready(img)) g.drawImage(img, t.x * T * k, t.y * T * k, size, size);
    }
  }
  for (const o of S.level.objects) {
    if (S.hidden.has(o)) continue;
    g.fillStyle = o.type === "player" ? "#4cc38a" : objectCharacter(o) ? "#ff6b6b" : "#ffec27";
    g.fillRect(o.x * k - 1.5, o.y * k - 3, 3, 3);
  }
  const r = canvas.getBoundingClientRect();
  g.strokeStyle = "#fff";
  g.lineWidth = 1;
  g.strokeRect(S.view.x * k + 0.5, S.view.y * k + 0.5, r.width / S.view.zoom * k, r.height / S.view.zoom * k);
}

function minimapGo(ev) {
  if (!S.level) return;
  const b = $("minimap").getBoundingClientRect(), k = miniScale();
  centerOn({ x: (ev.clientX - b.left) / k, y: (ev.clientY - b.top) / k, w: 0, h: 0 });
}
$("minimap").addEventListener("pointerdown", (ev) => { $("minimap").setPointerCapture(ev.pointerId); minimapGo(ev); });
$("minimap").addEventListener("pointermove", (ev) => { if (ev.buttons) minimapGo(ev); });

// --- Panel de la izquierda: pestañas, Personajes y Niveles ---------------

for (const b of document.querySelectorAll("[data-side]")) {
  b.addEventListener("click", () => {
    for (const x of document.querySelectorAll("[data-side]")) x.classList.toggle("active", x === b);
    for (const p of document.querySelectorAll(".side-pane")) p.hidden = p.dataset.pane !== b.dataset.side;
  });
}
function showSidebar(show) {
  document.body.classList.toggle("side-hidden", !show);
  $("side-show").hidden = show;
  localStorage.setItem("sidebar", show ? "1" : "0");
}
$("side-hide").addEventListener("click", () => showSidebar(false));
$("side-show").addEventListener("click", () => showSidebar(true));
showSidebar(localStorage.getItem("sidebar") !== "0");

/** Los personajes del juego (sus "scripts"): para editarlos o ponerlos en el nivel. */
function renderChars() {
  const all = Object.entries(S.project.characters);
  const count = (id) => S.level?.objects.filter((o) => (o.type === "player" ? o.character : o.type) === id).length || 0;
  const rowFor = ([id, c]) => {
    const fits = (c.views || ["side"]).includes(viewMode());
    const n = count(id);
    return el("div", { class: "char-row", title: fits ? "" : "No sirve en este tipo de nivel" },
      objectIcon(c.type === "player" ? { type: "player", character: id } : { type: id }),
      el("div", { class: "who" },
        el("b", {}, c.name || id),
        el("span", { class: "small" }, `${behaviorLabel(c)}${n ? ` · ${n} en este nivel` : ""}${fits ? "" : " · no es de esta vista"}`),
        el("button", { type: "button", class: "link", onclick: () => openCharacters(id) }, "✎ Editar script")));
  };
  if (S.sheet && !ready(S.sheet)) S.sheet.addEventListener("load", renderChars, { once: true });
  const players = all.filter(([, c]) => c.type === "player"), enemies = all.filter(([, c]) => c.type !== "player");
  // Los dibujos, aparte: cualquiera sirve con cualquier script.
  const spriteRow = (name) => {
    const users = all.filter(([, c]) => c.sprite === name).map(([id, c]) => c.name || id);
    const placed = S.level?.objects.filter((o) => o.sprite === name).length || 0;
    const icon = paletteIcon((g) => {
      const f = spriteFrame({ sprite: name, anims: {} }, name);
      if (f) { const r = opaqueBox(S.sheet, f.sx, f.sy, f.cell); fit(g, S.sheet, r.x, r.y, r.w, r.h); }
    }).canvas;
    return el("div", { class: "char-row" }, icon,
      el("div", { class: "who" },
        el("b", {}, spriteLabel(name)),
        el("span", { class: "small" }, [users.length ? `de ${users.join(", ")}` : "sin script", placed ? `${placed} con él en este nivel` : ""].filter(Boolean).join(" · ")),
        el("button", { type: "button", class: "link", onclick: () => openSprite(name) }, "✎ Editar dibujo")));
  };
  const sprites = Object.keys(S.project.sprites || {});
  $("char-list").replaceChildren(
    el("h2", {}, "Scripts · Jugador"), ...players.map(rowFor),
    el("h2", {}, "Scripts · Enemigos"), ...(enemies.length ? enemies.map(rowFor) : [el("p", { class: "small" }, "Ninguno todavía.")]),
    el("h2", {}, "Dibujos"), ...(sprites.length ? sprites.map(spriteRow) : [el("p", { class: "small" }, "Ninguno todavía.")]),
    el("button", { type: "button", class: "link", onclick: () => openSprite() }, "＋ Nuevo dibujo"));
}
$("char-new").addEventListener("click", () => openCharacters());

function fillLevelSelect() {
  $("level").innerHTML = S.project.levels.map((l, i) => `<option value="${l}">${i + 1}. ${l}</option>`).join("");
  if (S.levelName) $("level").value = S.levelName;
}

/** Los niveles como acordeón: el abierto enseña sus propiedades. */
function renderLevels() {
  const card = $("level-card");
  const items = S.project.levels.map((name, i) => {
    const open = name === S.levelName;
    const head = el("button", {
      type: "button", class: "lvl-head",
      onclick: () => { if (!open) switchLevel(name); },
    }, el("span", {}, `${i + 1}. ${open ? S.level.name || name : name}`), open ? "▴" : "▾");
    const box = el("div", { class: `lvl${open ? " open" : ""}` }, head);
    if (open) { card.hidden = false; box.append(card); }
    return box;
  });
  $("level-list").replaceChildren(...items);
}

async function switchLevel(name) {
  if (!name || name === S.levelName || !confirmDiscard()) { fillLevelSelect(); return; }
  await openLevel(name).catch((e) => status(e.message, true));
}

function stepLevel(d) {
  const list = S.project.levels, i = list.indexOf(S.levelName);
  switchLevel(list[i + d]);
}
$("level-prev").addEventListener("click", () => stepLevel(-1));
$("level-next").addEventListener("click", () => stepLevel(1));

$("level-dup").addEventListener("click", async () => {
  if (S.dirty && !(await save())) return;
  let n = 2;
  while (S.project.levels.includes(`${S.levelName}_${n}`)) n++;
  const v = await ask("Duplicar el nivel",
    [{ label: "Nombre del archivo", value: `${S.levelName}_${n}` }, { label: "Título", value: `${S.level.name || S.levelName} (copia)` }],
    ([name]) => nameError(name) || (S.project.levels.includes(name) ? "Ya hay un nivel con ese nombre." : ""));
  if (!v) return;
  try {
    const copy = JSON.parse(snapshot());
    copy.name = v[1] || v[0];
    await api("PUT", `/api/projects/${S.project.name}/levels/${v[0]}`, copy);
    S.project.levels.push(v[0]);
    fillLevelSelect();
    await openLevel(v[0]);
    status(`Nivel ${v[0]} creado (copia de otro)`);
  } catch (e) { status(e.message, true); }
});

$("level-del").addEventListener("click", async () => {
  if (S.project.levels.length <= 1) { status("Es el único nivel del juego: no se puede borrar.", true); return; }
  if (!confirm(`¿Borrar el nivel «${S.levelName}» para siempre? (Si otro nivel iba a este, pasará a terminar el juego.)`)) return;
  try {
    const name = S.levelName;
    await api("DELETE", `/api/projects/${S.project.name}/levels/${name}`);
    const i = S.project.levels.indexOf(name);
    S.project.levels.splice(i, 1);
    S.dirty = false;
    fillLevelSelect();
    await openLevel(S.project.levels[Math.max(0, i - 1)]);
    status(`Nivel ${name} borrado`);
  } catch (e) { status(e.message, true); }
});

// --- Arranque -------------------------------------------------------------

const moduleContext = {
  project: () => S.project,
  reload: reloadProject,
  url: (path) => `/files/${S.project.name}/${path}`,
  stamp: () => S.stamp,
  level: () => S.level,
};
initRecursos(moduleContext);
Logic.initLogica({
  S, ts, sx, sy, render, drawTile, changeProp, status,
  zoom: () => S.view.zoom,
  elements,
  enemies: () => Object.entries(S.project.characters).filter(([, c]) => c.type !== "player"),
  enemyName: (id) => S.project.characters[id]?.name,
  sounds: () => S.project.sounds,
  refresh: () => refreshPanels(),
  music: () => S.project.music.map((f) => f.split(".")[0]),
});
initPersonajes(moduleContext);
initJuego(moduleContext);

setTool(S.tool);
new ResizeObserver(resize).observe($("stage"));
refreshBackup();
refreshProjects().catch((e) => status(`No hay conexión con el servidor: ${e.message}`, true));
