// Panel de Recursos: los dibujos del catálogo (baldosas, plataformas, bloques,
// suelos y decorados), la música y los sonidos del proyecto.
//
// Un dibujo nuevo (o subido) se guarda en assets/tiles/<id>.png y se apunta en
// assets/elements.json; después se empaquetan los dibujos (pack-sprites) para
// que el juego los tenga. Ver docs/tecnica/niveles.md, sección 2.

import {
  $, api, ask, canvasToPng, deleteFile, el, fileToCanvas, loadImg, pickFile, putFile, slug, status, uniqueId,
} from "./comun.js";
import { editImage } from "./pixel.js";
import { editSound, wav } from "./sfx.js";

// Grupos del catálogo con dibujo propio, en el orden del panel.
const GROUPS = [
  ["terrains", "Terrenos", "Suelo sólido. Dos dibujos: el de arriba (con la hierba) y el de dentro. Las pendientes salen solas."],
  ["platforms", "Plataformas", "Se atraviesan desde abajo y se pisan desde arriba."],
  ["blocks", "Bloques", "Sólidos por todos los lados (cajas, ladrillos)."],
  ["floors", "Suelos (vista desde arriba)", "Se pisan sin chocar, en los niveles vistos desde arriba."],
  ["decor", "Decorados", "Dibujos sin choque, de cualquier tamaño: árboles, nubes, carteles..."],
];
const TILE_GROUPS = ["terrains", "platforms", "blocks", "floors"];
const DECOR_SIZES = [[32, 32], [64, 32], [32, 64], [64, 64], [96, 64], [128, 128], [256, 160]];

// Qué es cada sonido del juego (los nombres los usa el kit: core/kit).
export const SOUND_LABELS = {
  jump: "saltar", shoot: "disparar", enemy_shoot: "disparo enemigo", hit: "golpear a un enemigo",
  hurt: "recibir un golpe", explode: "explosión", coin: "moneda", pickup: "coger algo", door: "puerta",
  bomb: "bomba", buy: "comprar", eat: "comer", error: "error", mark: "marcar", phase: "cambio de fase (jefe)",
  radio: "radio", rest: "descansar", save: "guardar partida", select: "menú: elegir", shop: "tienda",
  spawn: "aparecer", trap: "trampa",
};

let ctx = null; // {project(), reload(), url(path)}

export function initRecursos(context) {
  ctx = context;
  $("resources").addEventListener("click", open);
}

const P = () => ctx.project();
const els = () => P().elements;

/** Todas las rutas de imagen (relativas a assets/) que usa el catálogo. */
function usedPaths() {
  const out = new Set();
  for (const g of [...TILE_GROUPS, "decor"]) {
    for (const e of Object.values(els()[g] || {})) for (const k of ["image", "top", "fill"]) if (e[k]) out.add(e[k]);
  }
  return out;
}

/** Ids ya usados en cualquier grupo (las baldosas de un nivel solo guardan el id). */
function usedIds() {
  const out = new Set();
  for (const g of [...TILE_GROUPS, "decor", "objects"]) for (const id of Object.keys(els()[g] || {})) out.add(id);
  return out;
}

function freePath(base) {
  const paths = usedPaths();
  let id = base, i = 2;
  while (paths.has(`tiles/${id}.png`)) id = `${base}_${i++}`;
  return `tiles/${id}.png`;
}

async function saveElements() {
  await putFile(P().name, "assets/elements.json", els());
}

/** Empaqueta los dibujos y recarga el proyecto en el editor. */
async function packAndReload(what) {
  status(`${what}: preparando los dibujos para el juego…`);
  const { warnings } = await api("POST", `/api/projects/${P().name}/pack`);
  await ctx.reload();
  status(warnings?.length ? `${what} (aviso: ${warnings[0]})` : what, !!warnings?.length);
}

async function imageOf(path) {
  return path && !path.includes(":") ? loadImg(ctx.url(`assets/${path}`)).catch(() => null) : null;
}

// --- Diálogo -----------------------------------------------------------------

let tab = "images";

function open() {
  render();
  $("res-dialog").showModal();
}

async function render() {
  const body = $("res-body");
  for (const b of document.querySelectorAll("[data-res-tab]")) b.classList.toggle("active", b.dataset.resTab === tab);
  body.replaceChildren(el("p", { class: "small" }, "Cargando…"));
  try {
    const content = tab === "images" ? renderImages() : tab === "music" ? renderMusic() : renderSounds();
    body.replaceChildren(...(await content));
  } catch (e) {
    body.replaceChildren(el("p", { class: "error" }, e.message));
  }
}

for (const b of document.querySelectorAll("[data-res-tab]")) {
  b.addEventListener("click", () => { tab = b.dataset.resTab; render(); });
}

function thumb(path) {
  const img = el("img", { class: "res-thumb", alt: "" });
  if (path && !path.includes(":")) img.src = ctx.url(`assets/${path}`);
  return img;
}

function renderImages() {
  const out = [];
  for (const [group, title, help] of GROUPS) {
    const items = Object.entries(els()[group] || {});
    const grid = el("div", { class: "res-grid" });
    for (const [id, e] of items) grid.append(card(group, id, e));
    grid.append(el("div", { class: "res-card res-new" },
      el("button", { type: "button", onclick: () => create(group, "draw") }, "✏️ Dibujar uno nuevo"),
      el("button", { type: "button", onclick: () => create(group, "upload") }, "⤒ Subir una imagen")));
    out.push(el("h3", {}, title), el("p", { class: "small" }, help), grid);
  }
  return out;
}

function card(group, id, e) {
  const locked = [e.image, e.top, e.fill].some((p) => p?.includes(":"));
  const pics = group === "terrains"
    ? el("div", { class: "res-pics" },
      el("figure", {}, thumb(e.top), el("figcaption", {}, "arriba")),
      el("figure", {}, thumb(e.fill), el("figcaption", {}, "dentro")))
    : el("div", { class: "res-pics" }, thumb(e.image));
  const actions = locked
    ? [el("span", { class: "small" }, "(de un pack: no se edita aquí)")]
    : group === "terrains"
      ? [
        el("button", { type: "button", title: "Dibujar la parte de arriba", onclick: () => edit(group, id, "top") }, "✏️ arriba"),
        el("button", { type: "button", title: "Dibujar la parte de dentro", onclick: () => edit(group, id, "fill") }, "✏️ dentro"),
      ]
      : [el("button", { type: "button", title: "Dibujar", onclick: () => edit(group, id, "image") }, "✏️ Dibujar")];
  return el("div", { class: "res-card" },
    pics,
    el("b", { title: id }, e.label || id),
    el("div", { class: "res-actions" },
      ...actions,
      el("button", { type: "button", title: "Cambiar el nombre", onclick: () => rename(group, id) }, "Aa"),
      !locked && el("button", { type: "button", title: "Quitar del juego", onclick: () => remove(group, id) }, "🗑")));
}

/** Tamaño de los dibujos de un grupo: las baldosas, el de la cuadrícula. */
function tileSize() {
  return els().tile_size || 32;
}

async function edit(group, id, key) {
  const e = els()[group][id];
  const path = e[key];
  const img = await imageOf(path);
  const size = img ? [img.naturalWidth, img.naturalHeight] : [tileSize(), tileSize()];
  const other = group === "terrains" ? await imageOf(e[key === "top" ? "fill" : "top"]) : null;
  const canvas = await editImage({
    title: `${e.label || id}${group === "terrains" ? (key === "top" ? " · arriba" : " · dentro") : ""}`,
    width: size[0], height: size[1], image: img,
    extra: group === "terrains" ? terrainHint(other, key) : null,
  });
  if (!canvas) return;
  try {
    await putFile(P().name, `assets/${path}`, await canvasToPng(canvas));
    await packAndReload(`Dibujo guardado: ${e.label || id}`);
    render();
  } catch (err) { status(err.message, true); }
}

/** Para los terrenos, el otro dibujo como referencia (deben encajar). */
function terrainHint(other, key) {
  const box = el("p", { class: "small res-hint" },
    key === "top" ? "La parte de arriba se pone donde no hay terreno encima. Debajo irá la de dentro:"
      : "La parte de dentro se repite debajo de la de arriba:");
  if (other) {
    const c = el("canvas", { width: other.naturalWidth, height: other.naturalHeight, class: "res-thumb" });
    c.getContext("2d").drawImage(other, 0, 0);
    box.append(" ", c);
  }
  return box;
}

async function create(group, how) {
  const title = GROUPS.find((g) => g[0] === group)[1];
  const isTile = TILE_GROUPS.includes(group);
  const fields = [{ label: "Nombre", placeholder: group === "decor" ? "Seta gigante" : "Lava" }];
  if (group === "decor" && how === "draw") {
    fields.push({ label: "Tamaño (píxeles)", value: "64x64", options: DECOR_SIZES.map(([w, h]) => [`${w}x${h}`, `${w} × ${h}`]) });
  }
  const v = await ask(`Nuevo: ${title.toLowerCase()}`, fields, ([n]) => (n ? "" : "Ponle un nombre."));
  if (!v) return;
  const label = v[0];
  let width = tileSize(), height = tileSize();
  if (v[1]) [width, height] = v[1].split("x").map(Number);

  let image = null;
  if (how === "upload") {
    const file = await pickFile("image/png,image/gif,image/jpeg,image/webp");
    if (!file) return;
    try {
      image = await fileToCanvas(file, isTile ? { fit: { w: tileSize(), h: tileSize() } } : { max: 512 });
    } catch (err) { status(err.message, true); return; }
    ({ width, height } = image);
  }

  const id = uniqueId(slug(label, "dibujo"), usedIds());
  const canvas = await editImage({
    title: `${label}${group === "terrains" ? " · arriba" : ""}`, width, height, image,
    extra: isTile && how === "upload" ? el("p", { class: "small" }, `Ajustada a ${width}×${height}, el tamaño de las casillas. Retócala si quieres.`) : null,
  });
  if (!canvas) return;
  try {
    const entry = { label };
    if (group === "terrains") {
      // El de dentro empieza igual que el de arriba; se puede dibujar después.
      entry.top = freePath(`${id}_top`);
      const png = await canvasToPng(canvas);
      await putFile(P().name, `assets/${entry.top}`, png);
      entry.fill = freePath(`${id}_fill`);
      await putFile(P().name, `assets/${entry.fill}`, png);
    } else {
      entry.image = freePath(id);
      await putFile(P().name, `assets/${entry.image}`, await canvasToPng(canvas));
    }
    els()[group] ||= {};
    els()[group][id] = entry;
    await saveElements();
    await packAndReload(`Nuevo: ${label}`);
    render();
    if (group === "terrains") status(`Nuevo terreno: ${label}. Dibuja también su parte de dentro (✏️ dentro).`);
  } catch (err) { status(err.message, true); }
}

async function rename(group, id) {
  const e = els()[group][id];
  const v = await ask("Cambiar el nombre", [{ label: "Nombre", value: e.label || id }], ([n]) => (n ? "" : "Ponle un nombre."));
  if (!v) return;
  e.label = v[0];
  try {
    await saveElements();
    await ctx.reload();
    render();
  } catch (err) { status(err.message, true); }
}

async function remove(group, id) {
  const e = els()[group][id];
  const users = Object.entries(els().objects || {}).filter(([, o]) => o.decor === id).map(([k, o]) => o.label || k);
  if (users.length) {
    status(`No se puede quitar ${e.label || id}: es el dibujo de ${users.join(", ")}.`, true);
    return;
  }
  if (!confirm(`¿Quitar «${e.label || id}» del juego? Si algún nivel lo usa, ahí desaparecerá.`)) return;
  try {
    delete els()[group][id];
    await saveElements();
    // Las imágenes, si ya no las usa nadie más.
    const still = usedPaths();
    for (const k of ["image", "top", "fill"]) {
      if (e[k] && !still.has(e[k]) && !e[k].includes(":")) await deleteFile(P().name, `assets/${e[k]}`);
    }
    await packAndReload(`Quitado: ${e.label || id}`);
    render();
  } catch (err) { status(err.message, true); }
}

// --- Música --------------------------------------------------------------------

const PLAYABLE = ["ogg", "wav", "mp3"];

/** Dónde suena cada pista: {nombre: ["el título", "nivel: x"...]}. */
async function musicUses() {
  const uses = {};
  const add = (name, where) => { if (name) (uses[name] ||= []).push(where); };
  add(P().game?.info?.music, "la pantalla de título");
  for (const l of P().levels) {
    try {
      const lv = await api("GET", `/api/projects/${P().name}/levels/${l}`);
      add(lv.music, `nivel ${lv.name || l}`);
    } catch { /* nivel que no se puede leer: se ignora */ }
  }
  return uses;
}

async function renderMusic() {
  const uses = await musicUses();
  const list = el("div", { class: "res-list" });
  for (const file of P().music) {
    const [name, ext] = file.split(".");
    const audio = PLAYABLE.includes(ext)
      ? el("audio", { controls: true, preload: "none", src: ctx.url(`assets/music/${file}`) })
      : el("span", { class: "small" }, "(música de tracker: se oye al probar el juego)");
    list.append(el("div", { class: "res-row" },
      el("b", {}, name), el("span", { class: "small" }, `.${ext}`), audio,
      el("span", { class: "small" }, uses[name] ? `Suena en: ${uses[name].join(", ")}` : "No suena en ningún sitio todavía"),
      el("button", { type: "button", title: "Quitar esta música", onclick: () => removeMusic(file, uses[name]) }, "🗑")));
  }
  if (!P().music.length) list.append(el("p", { class: "small" }, "Todavía no hay música."));
  return [
    el("p", { class: "small" },
      "La música de cada nivel se elige en el panel del nivel (a la derecha) y la del título, en ⚙ Juego. ",
      "Sirven .ogg, .wav y .mp3, y también música de tracker (.xm, .mod, .s3m, .it)."),
    list,
    el("p", {}, el("button", { type: "button", class: "primary", onclick: uploadMusic }, "⤒ Subir música")),
  ];
}

/** Sube una música nueva. Devuelve el nombre de la pista, o null si no se sube.
 * También la usan los desplegables de música (nivel y ⚙ Juego). */
export async function uploadMusic() {
  const file = await pickFile(".ogg,.wav,.mp3,.xm,.mod,.s3m,.it,audio/*");
  if (!file) return null;
  const ext = file.name.split(".").pop().toLowerCase();
  const base = slug(file.name.replace(/\.[^.]+$/, ""), "musica");
  const v = await ask("Subir música", [{ label: "Nombre de la pista", value: base }],
    ([n]) => (/^[a-z][a-z0-9_]{0,39}$/.test(n) ? "" : "Minúsculas, números y _, empezando por una letra."));
  if (!v) return null;
  const exists = P().music.some((m) => m.split(".")[0] === v[0]);
  if (exists && !confirm(`Ya hay una música «${v[0]}». ¿Cambiarla por la nueva?`)) return null;
  try {
    status(`Subiendo ${file.name}…`);
    await putFile(P().name, `assets/music/${v[0]}.${ext}`, file);
    await ctx.reload();
    status(`Música subida: ${v[0]}`);
    if ($("res-dialog").open) render();
    return v[0];
  } catch (err) { status(err.message, true); return null; }
}

async function removeMusic(file, uses) {
  const msg = uses ? `«${file}» suena en: ${uses.join(", ")}. Ahí se quedará en silencio. ¿Quitarla?` : `¿Quitar «${file}»?`;
  if (!confirm(msg)) return;
  try {
    await deleteFile(P().name, `assets/music/${file}`);
    await ctx.reload();
    status(`Música quitada: ${file}`);
    render();
  } catch (err) { status(err.message, true); }
}

// --- Sonidos -----------------------------------------------------------------

async function renderSounds() {
  const list = el("div", { class: "res-list" });
  for (const name of P().sounds) {
    const audio = el("audio", { controls: true, preload: "none", src: ctx.url(`src/sfx/${name}.wav`) + `?v=${ctx.stamp()}` });
    list.append(el("div", { class: "res-row" },
      el("b", {}, name), el("span", { class: "small" }, SOUND_LABELS[name] || ""), audio,
      el("button", { type: "button", title: "Inventar un sonido con el sintetizador", onclick: () => synthSound(name) }, "🎛 Inventar"),
      el("button", { type: "button", title: "Grabar con el micrófono", onclick: () => recordSound(name) }, "🎙 Grabar"),
      el("button", { type: "button", title: "Subir un archivo de sonido", onclick: () => uploadSound(name) }, "⤒ Subir")));
  }
  return [
    el("p", { class: "small" }, "Los sonidos del juego. Puedes cambiar cualquiera por uno tuyo: grábalo con el micrófono o sube un archivo."),
    list,
  ];
}

async function synthSound(name) {
  // Sus parámetros, si se hizo con el sintetizador (assets/sfx/<nombre>.json).
  const start = await fetch(ctx.url(`assets/sfx/${name}.json`) + `?v=${Date.now()}`).then((r) => (r.ok ? r.json() : null)).catch(() => null);
  const got = await editSound(`Sonido «${name}»${SOUND_LABELS[name] ? ` (${SOUND_LABELS[name]})` : ""}`, start);
  if (!got) return;
  try {
    await putFile(P().name, `assets/sfx/${name}.json`, got.params);
    await saveSound(name, wav(got.samples));
  } catch (err) { status(err.message, true); }
}

async function uploadSound(name) {
  const file = await pickFile("audio/*,.wav,.ogg,.mp3");
  if (!file) return;
  try {
    const wav = await toWav(await file.arrayBuffer());
    await saveSound(name, wav);
  } catch (err) { status(`No se pudo usar ese sonido: ${err.message}`, true); }
}

async function saveSound(name, wav) {
  await putFile(P().name, `src/sfx/${name}.wav`, wav);
  await ctx.reload();
  status(`Sonido cambiado: ${name}`);
  render();
}

/** Graba con el micrófono (hasta 4 s) y lo guarda como el sonido `name`. */
async function recordSound(name) {
  let stream;
  try {
    stream = await navigator.mediaDevices.getUserMedia({ audio: true });
  } catch {
    status("No hay micrófono, o el navegador no deja usarlo (desde otro ordenador hace falta https o localhost).", true);
    return;
  }
  const rec = new MediaRecorder(stream);
  const chunks = [];
  rec.ondataavailable = (ev) => chunks.push(ev.data);
  const done = new Promise((r) => { rec.onstop = r; });
  rec.start();
  const go = await ask(`🎙 Grabando «${name}»… (Aceptar: terminar y guardar)`, [], () => "");
  if (rec.state !== "inactive") rec.stop();
  await done;
  stream.getTracks().forEach((t) => t.stop());
  if (!go) return;
  try {
    const wav = await toWav(await new Blob(chunks).arrayBuffer(), 4);
    await saveSound(name, wav);
  } catch (err) { status(`No se pudo guardar la grabación: ${err.message}`, true); }
}

/** Cualquier audio que entienda el navegador -> WAV mono de 16 bits a 22050 Hz,
 *  recortando el silencio del principio y del final (y como mucho `maxSecs`). */
async function toWav(buffer, maxSecs = 10) {
  const rate = 22050;
  const decoded = await new AudioContext().decodeAudioData(buffer);
  const frames = Math.min(Math.ceil(decoded.duration * rate), maxSecs * rate);
  const off = new OfflineAudioContext(1, Math.max(1, frames), rate);
  const src = off.createBufferSource();
  src.buffer = decoded;
  src.connect(off.destination);
  src.start();
  let data = (await off.startRendering()).getChannelData(0);
  const loud = (v) => Math.abs(v) > 0.02;
  let a = data.findIndex(loud), b = data.length - 1;
  while (b > a && !loud(data[b])) b--;
  if (a < 0) throw new Error("no se oye nada");
  data = data.subarray(Math.max(0, a - 200), Math.min(data.length, b + 400));
  const out = new DataView(new ArrayBuffer(44 + data.length * 2));
  const str = (o, s) => [...s].forEach((c, i) => out.setUint8(o + i, c.charCodeAt(0)));
  str(0, "RIFF"); out.setUint32(4, 36 + data.length * 2, true); str(8, "WAVE");
  str(12, "fmt "); out.setUint32(16, 16, true); out.setUint16(20, 1, true); out.setUint16(22, 1, true);
  out.setUint32(24, rate, true); out.setUint32(28, rate * 2, true); out.setUint16(32, 2, true); out.setUint16(34, 16, true);
  str(36, "data"); out.setUint32(40, data.length * 2, true);
  for (let i = 0; i < data.length; i++) out.setInt16(44 + i * 2, Math.max(-1, Math.min(1, data[i])) * 0x7fff, true);
  return new Blob([out.buffer], { type: "audio/wav" });
}
