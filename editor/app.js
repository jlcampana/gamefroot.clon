// Editor de niveles de gamefroot.clon.
//
// Lee y escribe los niveles en el formato del kit de Lua (core/kit), el mismo
// que el editor de niveles de Python (tools/level-editor.py):
//   tiles   [{x, y, t, s?}]        en baldosas; t = id del elemento; s = pendiente
//   objects [{type, x, y, ...}]    x = centro, y = pies, en píxeles del mundo
// Ver docs/tecnica/niveles.md.

// --- Constantes -----------------------------------------------------------

// La paleta de Usagi por defecto (la de PICO-8), por nombre de gfx.COLOR_*.
const COLORS = {
  BLACK: "#000000", DARK_BLUE: "#1d2b53", DARK_PURPLE: "#7e2553", DARK_GREEN: "#008751",
  BROWN: "#ab5236", DARK_GRAY: "#5f574f", LIGHT_GRAY: "#c2c3c7", WHITE: "#fff1e8",
  RED: "#ff004d", ORANGE: "#ffa300", YELLOW: "#ffec27", GREEN: "#00e436",
  BLUE: "#29adff", INDIGO: "#83769c", PINK: "#ff77a8", PEACH: "#ffccaa",
};

// Formas de pendiente: altura del suelo en el borde izquierdo y en el derecho
// (fracción de baldosa). = SLOPES de tools/spritelib.py y core/tilemap.lua.
const SLOPES = {
  slope_r: [0, 1], slope_l: [1, 0],
  slope_r_low: [0, 0.5], slope_r_high: [0.5, 1],
  slope_l_high: [1, 0.5], slope_l_low: [0.5, 0],
};

const ZOOMS = [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4];
const NAME_RE = /^[a-z][a-z0-9_]{0,39}$/;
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
  tool: "paint",
  brush: null,         // {kind: "tile", id} | {kind: "object", type, character?}
  hover: null,         // {wx, wy} en píxeles del mundo
  drag: null,
  space: false,
};

const $ = (id) => document.getElementById(id);
const canvas = $("canvas");
const ctx = canvas.getContext("2d");

// --- Servidor -------------------------------------------------------------

async function api(method, url, body) {
  const res = await fetch(url, {
    method,
    headers: body ? { "Content-Type": "application/json" } : {},
    body: body ? JSON.stringify(body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || `${res.status} ${res.statusText}`);
  return data;
}

function status(text, error = false) {
  const el = $("status");
  el.textContent = text;
  el.classList.toggle("error", error);
}

// --- Imágenes -------------------------------------------------------------

function fileUrl(path) {
  return `/files/${S.project.name}/${path}`;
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
  return viewMode() === "top"
    ? [["terrains", "Muros"], ["blocks", "Bloques"], ["floors", "Suelos"]]
    : [["terrains", "Terrenos"], ["platforms", "Plataformas"], ["blocks", "Bloques"]];
}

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

/** Caja de un objeto en el mundo: {x, y, w, h} (x, y = esquina superior izquierda). */
function objectBox(o) {
  const c = objectCharacter(o);
  let w = 32, h = 32;
  if (c?.size) ({ w, h } = c.size);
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
  setLevel(JSON.parse(json), S.levelName);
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
  if (!inside(x, y) || S.brush?.kind !== "tile") return;
  const old = S.tiles.get(`${x},${y}`);
  if (old && old.t === S.brush.id && !old.s) return;
  S.tiles.set(`${x},${y}`, { x, y, t: S.brush.id });
}

function eraseAt(wx, wy, objectsToo) {
  if (objectsToo) {
    const i = hitObject(wx, wy);
    if (i >= 0) {
      if (S.level.objects[i].type === "player") {
        status("El inicio del jugador no se borra: muévelo o ponlo en otro sitio.", true);
        return;
      }
      S.level.objects.splice(i, 1);
      return;
    }
  }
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
    // Un solo inicio del jugador: se mueve el que hay.
    const old = objs.find((o) => o.type === "player");
    if (old) Object.assign(old, { character: b.character, x: p.x, y: p.y });
    else objs.push({ type: "player", character: b.character, x: p.x, y: p.y });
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

  drawDecor(false);

  // Baldosas visibles.
  const x0 = Math.max(0, Math.floor(S.view.x / T)), y0 = Math.max(0, Math.floor(S.view.y / T));
  const x1 = Math.min(S.level.width, Math.ceil((S.view.x + cw / z) / T));
  const y1 = Math.min(S.level.height, Math.ceil((S.view.y + ch / z) / T));
  for (let y = y0; y < y1; y++) {
    for (let x = x0; x < x1; x++) {
      const t = S.tiles.get(`${x},${y}`);
      if (t) drawTile(t, sx(x * T), sy(y * T), T * z);
    }
  }

  for (const o of S.level.objects) drawObject(o);
  drawDecor(true);

  // Rejilla.
  if (T * z >= 12) {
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

  drawHover();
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
    if (!!d.front !== front) continue;
    const img = assetImage(elements().decor?.[d.id]?.image);
    if (ready(img)) {
      ctx.drawImage(img, sx(d.x), sy(d.y), img.naturalWidth * S.view.zoom, img.naturalHeight * S.view.zoom);
    }
  }
}

/** El primer fotograma de la animación "idle" (o de la primera que haya). */
function spriteFrame(c) {
  const a = c?.sprite && S.project.anims[c.sprite];
  if (!a || !ready(S.sheet)) return null;
  const anim = a.anims.idle || Object.values(a.anims)[0];
  const index = anim?.frames?.[0];
  if (!index) return null;
  const cell = a.cell, cols = Math.floor(S.sheet.naturalWidth / cell);
  return { a, sx: ((index - 1) % cols) * cell, sy: Math.floor((index - 1) / cols) * cell, cell };
}

function drawObject(o, alpha = 1) {
  const z = S.view.zoom;
  const b = objectBox(o);
  const c = objectCharacter(o);
  ctx.globalAlpha = alpha;
  const f = spriteFrame(c);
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
      ctx.fillStyle = COLORS[(c?.color || e?.color || "pink").toUpperCase()] || COLORS.PINK;
      ctx.fillRect(sx(b.x), sy(b.y), b.w * z, b.h * z);
    }
  }
  ctx.strokeStyle = o.type === "player" ? "#4cc38a" : c ? "#ff6b6b" : "#ffec27";
  ctx.lineWidth = 1;
  ctx.strokeRect(sx(b.x) + 0.5, sy(b.y) + 0.5, b.w * z, b.h * z);
  if (z >= 0.75) {
    ctx.font = "11px system-ui";
    ctx.fillStyle = "#fff";
    ctx.fillText(o.type === "player" ? "Inicio" : objectLabel(o), sx(b.x), sy(b.y) - 3);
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
  if (S.tool === "move") {
    const i = hitObject(S.hover.wx, S.hover.wy);
    if (i >= 0) {
      const b = objectBox(S.level.objects[i]);
      ctx.strokeStyle = "#fff";
      ctx.lineWidth = 2;
      ctx.strokeRect(sx(b.x), sy(b.y), b.w * z, b.h * z);
    }
    return;
  }
  if (!inside(x, y)) return;
  if (S.tool === "paint" && S.brush?.kind === "tile") {
    ctx.globalAlpha = 0.6;
    drawTile({ x, y, t: S.brush.id }, sx(x * T), sy(y * T), T * z);
    ctx.globalAlpha = 1;
  }
  ctx.strokeStyle = S.tool === "erase" ? "#ff6b6b" : "#fff";
  ctx.lineWidth = 2;
  ctx.strokeRect(sx(x * T), sy(y * T), T * z, T * z);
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
  if (ev.button === 1 || (ev.button === 0 && S.space)) {
    S.drag = { pan: true, cx: ev.clientX, cy: ev.clientY, vx: S.view.x, vy: S.view.y };
    return;
  }
  const before = snapshot();
  if (ev.button === 2 || (ev.button === 0 && S.tool === "erase")) {
    S.drag = { erase: true, before, objects: true };
    eraseAt(w.wx, w.wy, true);
  } else if (ev.button === 0 && S.tool === "move") {
    const i = hitObject(w.wx, w.wy);
    if (i < 0) return;
    S.drag = { move: S.level.objects[i], before };
  } else if (ev.button === 0 && S.tool === "paint") {
    if (S.brush?.kind === "tile") {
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
  }
  const c = cellAt(w.wx, w.wy);
  $("lv-info").textContent = `Casilla ${c.x}, ${c.y} · ${Math.round(w.wx)}, ${Math.round(w.wy)} px`;
  render();
});

function endDrag() {
  const d = S.drag;
  S.drag = null;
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
  const w = worldAt(ev);
  const i = ZOOMS.indexOf(S.view.zoom);
  const next = ZOOMS[Math.max(0, Math.min(ZOOMS.length - 1, i + (ev.deltaY < 0 ? 1 : -1)))];
  // Que lo que hay bajo el ratón se quede donde está.
  S.view.x = w.wx - (w.wx - S.view.x) * S.view.zoom / next;
  S.view.y = w.wy - (w.wy - S.view.y) * S.view.zoom / next;
  S.view.zoom = next;
  render();
}, { passive: false });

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
  render();
}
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
        setTool("paint");
        for (const b of root.querySelectorAll(".item")) b.classList.toggle("active", b === btn);
      });
      grid.append(btn);
    }
    root.append(h, grid);
  };

  for (const [sec, title] of tileSections()) {
    section(title, Object.entries(elements()[sec] || {}).map(([id, e]) => {
      const img = assetImage(e.image || e.top);
      return { label: e.label || id, brush: { kind: "tile", id }, icon: (g) => ready(img) && fit(g, img) };
    }));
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
      else { g.fillStyle = COLORS[(c.color || "pink").toUpperCase()] || COLORS.PINK; g.fillRect(8, 8, 24, 24); }
    },
  });
  section("Jugador", characters("player").map(charItem("player")));
  section("Enemigos", characters("enemy").map(charItem("enemy")));
  section("Objetos", Object.entries(elements().objects || {}).map(([id, e]) => {
    const img = e.decor && assetImage(elements().decor?.[e.decor]?.image);
    return {
      label: e.label || id, brush: { kind: "object", type: id },
      icon: (g) => {
        if (ready(img)) fit(g, img);
        else { g.fillStyle = COLORS[(e.color || "yellow").toUpperCase()] || COLORS.YELLOW; g.fillRect(8, 8, 24, 24); }
      },
    };
  }));
  // Los dibujos llegan después: se repintan los iconos al cargar cada uno.
  for (const img of S.images.values()) img.addEventListener("load", () => repaint.forEach((p) => p()));
  S.sheet?.addEventListener("load", () => repaint.forEach((p) => p()));

  const first = root.querySelector(".item");
  if (first && !S.brush) first.click();
}

// --- Propiedades del nivel ------------------------------------------------

function fillProps() {
  const lv = S.level;
  $("lv-name").value = lv.name || "";
  $("lv-width").value = lv.width;
  $("lv-height").value = lv.height;
  const bg = $("lv-background");
  bg.innerHTML = Object.keys(COLORS).map((c) => `<option value="${c}">${c.toLowerCase().replace("_", " ")}</option>`).join("");
  bg.value = lv.background || "BLUE";
  const next = $("lv-next");
  next.innerHTML = '<option value="">(fin: pantalla de resultado)</option>' +
    S.project.levels.filter((l) => l !== S.levelName).map((l) => `<option value="${l}">nivel: ${l}</option>`).join("") +
    '<option value="scene:credits">los créditos (fin del juego)</option>';
  next.value = lv.next || "";
}

function changeProp(fn) {
  const before = snapshot();
  fn();
  if (before !== snapshot()) pushUndo(before);
}

$("lv-name").addEventListener("change", (ev) => changeProp(() => { S.level.name = ev.target.value.trim(); }));
$("lv-background").addEventListener("change", (ev) => changeProp(() => { S.level.background = ev.target.value; }));
$("lv-next").addEventListener("change", (ev) => changeProp(() => {
  if (ev.target.value) S.level.next = ev.target.value; else delete S.level.next;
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
  S.levelName = name;
  S.level.objects ||= [];
  S.tiles = new Map(level.tiles.map((t) => [`${t.x},${t.y}`, t]));
  fillProps();
}

async function openProject(name) {
  S.project = await api("GET", `/api/projects/${name}`);
  S.images.clear();
  opaqueCache.clear();
  S.sheet = loadImage(fileUrl(`src/sprites.png?v=${Date.now()}`));
  S.brush = null;
  localStorage.setItem("project", name);
  const sel = $("level");
  sel.innerHTML = S.project.levels.map((l) => `<option>${l}</option>`).join("");
  const last = localStorage.getItem(`level:${name}`);
  await openLevel(S.project.levels.includes(last) ? last : S.project.levels[0]);
  buildPalette();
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
  S.view.x = -16 / S.view.zoom;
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
$("level").addEventListener("change", async (ev) => {
  if (!confirmDiscard()) { ev.target.value = S.levelName; return; }
  await openLevel(ev.target.value).catch((e) => status(e.message, true));
});
$("undo").addEventListener("click", undo);
$("redo").addEventListener("click", redo);
$("save").addEventListener("click", save);
window.addEventListener("beforeunload", (ev) => { if (S.dirty) ev.preventDefault(); });

// --- Diálogos -------------------------------------------------------------

/** Pide unos campos; `check(valores)` devuelve un error o "" . Resuelve con los valores o null. */
function ask(title, fields, check) {
  const dlg = $("dialog");
  $("dlg-title").textContent = title;
  $("dlg-error").textContent = "";
  $("dlg-fields").innerHTML = "";
  const inputs = fields.map((f) => {
    const label = document.createElement("label");
    label.textContent = f.label;
    const input = Object.assign(document.createElement("input"), { value: f.value || "", placeholder: f.placeholder || "" });
    label.append(input);
    $("dlg-fields").append(label);
    return input;
  });
  return new Promise((resolve) => {
    const onClose = () => {
      dlg.removeEventListener("close", onClose);
      resolve(dlg.returnValue === "ok" ? inputs.map((i) => i.value.trim()) : null);
    };
    dlg.querySelector("form").onsubmit = (ev) => {
      const err = ev.submitter?.value === "ok" ? check(inputs.map((i) => i.value.trim())) : "";
      if (err) { ev.preventDefault(); $("dlg-error").textContent = err; }
    };
    dlg.addEventListener("close", onClose);
    dlg.showModal();
    inputs[0]?.focus();
  });
}

const nameError = (n) => NAME_RE.test(n) ? "" : "El nombre: minúsculas, números y _, empezando por una letra (p. ej. mi_juego).";

async function newProject() {
  if (!confirmDiscard()) return;
  const v = await ask("Proyecto nuevo",
    [{ label: "Nombre de la carpeta", placeholder: "mi_juego" }, { label: "Título del juego", placeholder: "Mi juego" }],
    ([n, t]) => nameError(n) || (t ? "" : "Falta el título."));
  if (!v) return;
  try {
    await api("POST", "/api/projects", { name: v[0], title: v[1] });
    await refreshProjects(v[0]);
    status(`Proyecto ${v[0]} creado`);
  } catch (e) { status(e.message, true); }
}

/** Un nivel nuevo de plataformas: suelo en las dos filas de abajo y el jugador
 *  al principio (= new_level de tools/level-editor.py, vista "side"). */
function blankLevel(title) {
  const T = S.level?.tile_size || elements().tile_size || 32;
  const width = 100, height = 12;
  const ground = Object.keys(elements().terrains || {})[0] || "grass";
  const tiles = [];
  for (let x = 0; x < width; x++) for (const y of [height - 2, height - 1]) tiles.push({ x, y, t: ground });
  const player = characters("player")[0]?.[0];
  return {
    version: 1, name: title, view: { mode: "side" }, tile_size: T, width, height, background: "BLUE",
    tiles, objects: [{ type: "player", character: player, x: T * 2, y: (height - 2) * T }],
    decor: [], parallax: [],
  };
}

async function newLevel() {
  if (!confirmDiscard()) return;
  const n = S.project.levels.length + 1;
  const v = await ask("Nivel nuevo",
    [{ label: "Nombre del archivo", value: `nivel${n}` }, { label: "Título", value: `Nivel ${n}` }],
    ([name]) => nameError(name) || (S.project.levels.includes(name) ? "Ya hay un nivel con ese nombre." : ""));
  if (!v) return;
  try {
    await api("PUT", `/api/projects/${S.project.name}/levels/${v[0]}`, blankLevel(v[1] || v[0]));
    S.project.levels.push(v[0]);
    $("level").innerHTML = S.project.levels.map((l) => `<option>${l}</option>`).join("");
    await openLevel(v[0]);
  } catch (e) { status(e.message, true); }
}

$("new-project").addEventListener("click", newProject);
$("new-level").addEventListener("click", newLevel);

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

// --- Arranque -------------------------------------------------------------

new ResizeObserver(resize).observe($("stage"));
refreshBackup();
refreshProjects().catch((e) => status(`No hay conexión con el servidor: ${e.message}`, true));
