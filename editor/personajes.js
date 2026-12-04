// 🧍 Personajes: el jugador y los enemigos. Dos cosas por separado:
//  - los SCRIPTS (lo mismo que tools/character-editor.py): comportamiento,
//    stats, física y controles (src/data/characters/<id>.json y
//    src/data/physics/<id>.json, con el catálogo assets/behaviors.json);
//  - los DIBUJOS animados (assets/anims/<sprite>.json y sus PNG), que se
//    dibujan aquí fotograma a fotograma. Sus animaciones tienen nombres comunes
//    (COMMON_ANIMS, = core/anim.lua): cualquier dibujo sirve con cualquier
//    script. Un script tiene un dibujo por defecto; cada objeto del nivel puede
//    llevar otro.
// Ver docs/tecnica/sprites-y-animacion.md y herramientas.md (6 y 6b).

import {
  $, COLORS, COMMON_ANIMS, api, ask, canvasToPng, colorOf, commonAnim, deleteFile, el, fileToCanvas, loadImg,
  oldAnimNames, pickFile, putFile, resolveAnim, slug, startAnim, status, uniqueId,
} from "./comun.js";
import { editImage } from "./pixel.js";

const VIEWS = { side: "lateral (plataformas)", top: "desde arriba", autoscroll: "naves (la pantalla avanza)" };
const FRAME_SIZES = [[16, 16], [24, 24], [32, 32], [32, 40], [32, 48], [48, 48], [64, 64], [96, 96], [128, 128]];

let ctx = null;
let current = null; // el script que se edita: {id, c, phys, isNew}
let art = null;     // el dibujo que se edita: {name, back} (back: a dónde vuelve)
let previewTimer = null;

export function initPersonajes(context) {
  ctx = context;
  $("characters").addEventListener("click", () => { showList(); $("chars-dialog").showModal(); });
  $("chars-dialog").addEventListener("close", stopPreview);
}

/** Abre el diálogo de personajes: con un id, directamente en ese personaje. */
export function openCharacters(id) {
  if (id && P().characters[id]) edit(id);
  else showList();
  $("chars-dialog").showModal();
}

/** Abre el diálogo en un dibujo; sin nombre, para hacer uno nuevo. */
export function openSprite(name) {
  $("chars-dialog").showModal();
  if (name && P().sprites[name]) editSprite(name, showList);
  else { showList(); newSprite(); }
}

/** Nombre para mostrar de un dibujo. */
export const spriteLabel = (name) => P().sprites[name]?.name || name;

const P = () => ctx.project();
const behaviors = () => P().behaviors || {};

/** Un personaje nuevo con los valores por defecto de su comportamiento (= new_character del editor de Python). */
function newCharacter(name, behaviorId) {
  const b = behaviors()[behaviorId] || {};
  const type = b.type || "enemy";
  const c = {
    name, type, behavior: behaviorId,
    views: (b.views || ["side"]).filter((v) => v in VIEWS),
    color: type === "player" ? "pink" : "orange",
    size: type === "player" ? { w: 24, h: 36 } : { w: 32, h: 32 },
    anims: {},
    stats: Object.fromEntries(Object.entries(b.stats || {}).map(([k, f]) => [k, f.default])),
    shadow: { style: "alpha", size: "auto", opacity: 0.4, shrink_in_air: true },
  };
  if (!c.views.length) c.views = ["side"];
  if (type === "player") {
    c.size.crouch_h = 24;
    c.controls = Object.fromEntries(Object.keys(b.controls || {}).map((k) => [k, true]));
    const d = b.lives?.default ?? 3;
    c.lives = { easy: d + 2, normal: d, hard: Math.max(1, d - 1) };
  }
  return c;
}

/** Adapta el personaje a otro comportamiento sin perder lo que encaje (= fit_to_behavior). */
function fitToBehavior(c, behaviorId) {
  const b = behaviors()[behaviorId] || {};
  c.behavior = behaviorId;
  c.type = b.type || "enemy";
  const views = (b.views || ["side"]).filter((v) => v in VIEWS);
  c.views = (c.views || []).filter((v) => views.includes(v));
  if (!c.views.length) c.views = views.length ? views : ["side"];
  const old = c.stats || {};
  c.stats = Object.fromEntries(Object.entries(b.stats || {}).map(([k, f]) => [k, old[k] ?? f.default]));
  if (c.type === "player") {
    c.size.crouch_h ??= c.size.h;
    const ctl = c.controls || {};
    c.controls = Object.fromEntries(Object.keys(b.controls || {}).map((k) => [k, ctl[k] ?? true]));
    const d = b.lives?.default ?? 3;
    c.lives ||= { easy: d + 2, normal: d, hard: Math.max(1, d - 1) };
  } else {
    delete c.size.crouch_h;
    delete c.controls;
    delete c.lives;
  }
}

// --- Lista -------------------------------------------------------------------

function preview(c, size = 64, sprite = c.sprite) {
  const cv = el("canvas", { width: size, height: size, class: "char-thumb" });
  drawPreview(cv, c, null, sprite);
  return cv;
}

/** El primer fotograma de su pose de reposo, o la caja de su color. */
async function drawPreview(cv, c, pose, sprite = c.sprite) {
  const g = cv.getContext("2d");
  g.imageSmoothingEnabled = false;
  g.clearRect(0, 0, cv.width, cv.height);
  const def = sprite && P().sprites[sprite];
  const names = def ? Object.keys(def.animations).filter((n) => def.animations[n].frames?.length) : [];
  const name = def && startAnim(names, sprite === c.sprite ? c.anims : {}, pose || "idle");
  const ref = name && def.animations[name]?.frames?.[0];
  if (ref) {
    const img = await frameImage(def, ref.file).catch(() => null);
    if (img) {
      const k = Math.min(cv.width / img.width, cv.height / img.height);
      const kk = k >= 1 ? Math.floor(k) : k;
      g.drawImage(img, (cv.width - img.width * kk) / 2, cv.height - img.height * kk, img.width * kk, img.height * kk);
      return;
    }
  }
  const k = Math.min(cv.width / c.size.w, cv.height / c.size.h, 1);
  g.fillStyle = colorOf(c.color);
  g.fillRect((cv.width - c.size.w * k) / 2, cv.height - c.size.h * k, c.size.w * k, c.size.h * k);
}

const frameCache = new Map();
function frameUrl(def, file) {
  return ctx.url(`${def.source}/${file}`) + `?v=${ctx.stamp()}`;
}
function frameImage(def, file) {
  const url = frameUrl(def, file);
  if (!frameCache.has(url)) frameCache.set(url, loadImg(url));
  return frameCache.get(url);
}

function showList() {
  stopPreview();
  current = null;
  art = null;
  const chars = Object.entries(P().characters);
  const card = ([id, c]) => el("button", { type: "button", class: "char-card", onclick: () => edit(id) },
    preview(c),
    el("b", {}, c.name || id),
    el("span", { class: "small" }, `${c.type === "player" ? "Jugador" : "Enemigo"} · ${(behaviors()[c.behavior]?.label || c.behavior || "").split(" (")[0]}`));
  const players = chars.filter(([, c]) => c.type === "player");
  const enemies = chars.filter(([, c]) => c.type !== "player");
  const spriteCard = (name) => {
    const users = spriteUsers(name);
    return el("button", { type: "button", class: "char-card", onclick: () => editSprite(name, showList) },
      preview({ size: spriteBox(name) || { w: 32, h: 32 }, color: "pink" }, 64, name),
      el("b", {}, spriteLabel(name)),
      el("span", { class: "small" }, users.length ? `de ${users.join(", ")}` : "sin script"));
  };
  $("chars-body").replaceChildren(
    el("p", { class: "small" }, "Cada personaje es un SCRIPT (qué hace: comportamiento, números, movimiento) con un DIBUJO. " +
      "Los dibujos van aparte: cualquiera sirve con cualquier script, y en el nivel cada uno puede llevar otro."),
    el("h3", {}, "Scripts · Jugador"),
    el("div", { class: "char-grid" }, players.map(card),
      el("button", { type: "button", class: "char-card char-new", onclick: () => create("player") }, "＋ Nuevo jugador")),
    el("h3", {}, "Scripts · Enemigos"),
    el("div", { class: "char-grid" }, enemies.map(card),
      el("button", { type: "button", class: "char-card char-new", onclick: () => create("enemy") }, "＋ Nuevo enemigo")),
    el("h3", {}, "Dibujos"),
    el("div", { class: "char-grid" }, Object.keys(P().sprites).map(spriteCard),
      el("button", { type: "button", class: "char-card char-new", onclick: () => newSprite() }, "＋ Nuevo dibujo")),
  );
}

/** Los scripts que tienen ese dibujo por defecto (sus nombres). */
function spriteUsers(name, except) {
  return Object.entries(P().characters).filter(([cid, x]) => x.sprite === name && cid !== except).map(([cid, x]) => x.name || cid);
}

/** La caja de colisión del dibujo ({w, h, crouch_h?}) o null (= Anim.size). */
function spriteBox(name) {
  const b = name && P().sprites[name]?.box;
  return b?.w && b?.h ? b : null;
}

async function create(type) {
  const options = Object.entries(behaviors())
    .filter(([, b]) => (b.type || "enemy") === type && (b.views || ["side"]).some((v) => v in VIEWS))
    .map(([id, b]) => [id, b.label || id]);
  if (!options.length) { status("Este proyecto no tiene comportamientos para eso (assets/behaviors.json).", true); return; }
  const v = await ask(type === "player" ? "Nuevo jugador" : "Nuevo enemigo",
    [{ label: "Nombre", placeholder: type === "player" ? "Rana ninja" : "Murciélago" },
      { label: "¿Qué hace?", options, value: options[0][0] }],
    ([n]) => (n ? "" : "Ponle un nombre."));
  if (!v) return;
  const id = uniqueId(slug(v[0], "personaje"), new Set([...Object.keys(P().characters), ...Object.keys(P().sprites)]));
  current = { id, c: newCharacter(v[0], v[1]), phys: {}, isNew: true };
  try {
    await saveCharacter();
    edit(id);
    status(`Nuevo personaje: ${v[0]}. Dibújalo en la parte de la derecha.`);
  } catch (e) { status(e.message, true); }
}

// --- Edición -----------------------------------------------------------------

function edit(id) {
  stopPreview();
  art = null;
  current = {
    id,
    c: structuredClone(P().characters[id]),
    phys: structuredClone(P().physics[id] || {}),
  };
  current.c.size ||= { w: 32, h: 32 };
  current.c.stats ||= {};
  renderEdit();
}

function renderEdit() {
  const { id, c } = current;
  const b = behaviors()[c.behavior] || {};
  const left = el("div", { class: "char-form" });
  const right = el("div", { class: "char-art" });

  // General
  const name = el("input", { value: c.name || "", oninput: (ev) => { c.name = ev.target.value; } });
  const behavior = el("select", {
    onchange: (ev) => { fitToBehavior(c, ev.target.value); renderEdit(); },
  }, Object.entries(behaviors())
    .filter(([, x]) => (x.type || "enemy") === c.type && (x.views || ["side"]).some((v) => v in VIEWS))
    .map(([bid, x]) => el("option", { value: bid }, x.label || bid)));
  behavior.value = c.behavior;
  const color = el("select", { onchange: (ev) => { c.color = ev.target.value; } },
    Object.keys(COLORS).map((k) => el("option", { value: k.toLowerCase() }, k.toLowerCase().replace("_", " "))));
  color.value = (c.color || "pink").toLowerCase();
  const num = (obj, key, min, max) => el("input", {
    type: "number", min, max, value: obj[key],
    onchange: (ev) => { obj[key] = Math.max(min, Math.min(max, Math.round(Number(ev.target.value) || min))); ev.target.value = obj[key]; },
  });
  const views = el("div", { class: "row" }, (b.views || ["side"]).filter((v) => v in VIEWS).map((v) =>
    el("label", { class: "check" },
      el("input", {
        type: "checkbox", checked: c.views.includes(v),
        onchange: (ev) => {
          c.views = ev.target.checked ? [...new Set([...c.views, v])] : c.views.filter((x) => x !== v);
          if (!c.views.length) { c.views = [v]; ev.target.checked = true; }
          renderEdit();
        },
      }), VIEWS[v])));

  left.append(
    el("h3", {}, "General"),
    el("label", {}, "Nombre", name),
    el("label", {}, "Qué hace", behavior),
    el("label", {}, "Dónde sale", views),
    el("div", { class: "row" },
      el("label", {}, "Ancho (choque)", num(c.size, "w", 4, 512)),
      el("label", {}, "Alto (choque)", num(c.size, "h", 4, 512)),
      c.type === "player" && c.controls?.crouch !== undefined ? el("label", {}, "Alto agachado", num(c.size, "crouch_h", 4, 512)) : null),
    ...(spriteBox(c.sprite) ? [el("p", { class: "small" }, `Su dibujo tiene su propia caja (${spriteBox(c.sprite).w} × ${spriteBox(c.sprite).h}): ` +
      "manda la del dibujo. Esta vale con dibujos sin caja.")] : []),
    el("label", {}, "Color (si no tiene dibujo)", color),
  );

  if (c.type === "player") {
    c.lives ||= { easy: 5, normal: 3, hard: 2 };
    left.append(
      el("h3", {}, "Vidas"),
      el("div", { class: "row" },
        el("label", {}, "Fácil", num(c.lives, "easy", 1, 99)),
        el("label", {}, "Normal", num(c.lives, "normal", 1, 99)),
        el("label", {}, "Difícil", num(c.lives, "hard", 1, 99))));
    if (b.controls) {
      left.append(el("h3", {}, "Qué puede hacer"),
        el("div", { class: "char-checks" }, Object.entries(b.controls).map(([k, label]) =>
          el("label", { class: "check" },
            el("input", { type: "checkbox", checked: c.controls?.[k] !== false, onchange: (ev) => { (c.controls ||= {})[k] = ev.target.checked; } }),
            label))));
    }
  }

  const stats = Object.entries(b.stats || {});
  if (stats.length) {
    left.append(el("h3", {}, "Números"), ...stats.map(([k, f]) => field(c.stats, k, f)));
  }
  for (const view of c.views) {
    const spec = b.physics?.[view];
    if (!spec) continue;
    current.phys[view] ||= {};
    left.append(el("h3", {}, `Movimiento (${VIEWS[view]})`), ...Object.entries(spec).map(([k, f]) => field(current.phys[view], k, f)));
  }

  left.append(el("div", { class: "char-buttons" },
    el("button", { type: "button", onclick: () => removeCharacter() }, "🗑 Borrar personaje"),
    el("button", { type: "button", class: "primary", onclick: () => saveAndBack() }, "Guardar")));

  renderArt(right);
  $("chars-body").replaceChildren(
    el("div", { class: "char-top" },
      el("button", { type: "button", onclick: () => showList() }, "← Todos los personajes"),
      el("b", {}, `${c.name || id}`), el("span", { class: "small" }, `(${id})`)),
    el("div", { class: "char-edit" }, left, right));
}

/** Un número del catálogo (stat o física): deslizador + valor, o lista de opciones. */
function field(obj, key, f) {
  if (f.choices) {
    const sel = el("select", { onchange: (ev) => { obj[key] = ev.target.value; } },
      Object.entries(f.choices).map(([v, t]) => el("option", { value: v }, t)));
    sel.value = obj[key] ?? f.default ?? "";
    return el("label", { title: f.help || "" }, f.label || key, sel);
  }
  const value = obj[key] ?? f.default ?? f.min ?? 0;
  const out = el("span", { class: "char-value" }, `${value} ${f.unit || ""}`);
  const range = el("input", {
    type: "range", min: f.min ?? 0, max: f.max ?? 100, step: f.step ?? 1, value,
    oninput: (ev) => { obj[key] = Number(ev.target.value); out.textContent = `${obj[key]} ${f.unit || ""}`; },
  });
  return el("label", { class: "char-field", title: f.help || "" },
    el("span", {}, f.label || key, f.help ? el("span", { class: "small" }, ` · ${f.help}`) : null), el("div", { class: "row" }, range, out));
}

async function saveCharacter() {
  const { id, c, phys } = current;
  if (!c.name?.trim()) throw new Error("El personaje necesita un nombre.");
  await putFile(P().name, `src/data/characters/${id}.json`, c);
  const clean = Object.fromEntries(Object.entries(phys).filter(([v, x]) => c.views.includes(v) && Object.keys(x).length));
  if (Object.keys(clean).length) await putFile(P().name, `src/data/physics/${id}.json`, clean);
  await ctx.reload();
}

async function saveAndBack() {
  try {
    await saveCharacter();
    status(`Personaje guardado: ${current.c.name}`);
    showList();
  } catch (e) { status(e.message, true); }
}

async function removeCharacter() {
  const { id, c } = current;
  const players = Object.values(P().characters).filter((x) => x.type === "player");
  if (c.type === "player" && players.length <= 1) {
    status("El juego necesita al menos un jugador: crea otro antes de borrar este.", true);
    return;
  }
  if (!confirm(`¿Borrar a «${c.name}»? Los niveles donde aparezca lo perderán.`)) return;
  try {
    await deleteFile(P().name, `src/data/characters/${id}.json`);
    await ctx.reload();
    status(`Personaje borrado: ${c.name}`);
    showList();
  } catch (e) { status(e.message, true); }
}

// --- El dibujo del script ---------------------------------------------------------

/** Las poses de su comportamiento, con "idle" primero si la tiene. */
function poses() {
  const b = behaviors()[current.c.behavior] || {};
  const all = Object.entries(b.poses || { idle: "quieto" });
  // En vista lateral no hacen falta las de arriba/abajo ni las de nave.
  return all.filter(([p]) => current.c.views.includes("top") || !/_(up|down)$/.test(p))
    .filter(([p]) => !["left", "right"].includes(p) || current.c.views.includes("autoscroll"));
}

/** Qué animación del dibujo usa una pose (como el juego: Anim.resolve) o null. */
function animForPose(sprite, map, pose) {
  const def = P().sprites[sprite];
  if (!def) return null;
  const has = (n) => !!def.animations[n]?.frames?.length;
  const m = pose.match(/^(.*)_(up|down)$/);
  return m ? resolveAnim(has, map, m[1], m[2]) : resolveAnim(has, map, pose);
}

/** A la derecha del script: su dibujo por defecto y qué animación usa cada pose. */
function renderArt(root) {
  stopPreview();
  const c = current.c;
  const def = c.sprite ? P().sprites[c.sprite] : null;
  const names = Object.keys(P().sprites);
  const pick = el("select", { onchange: (ev) => useSprite(ev.target.value || null) },
    el("option", { value: "" }, "(ninguno: una caja de color)"),
    names.map((n) => el("option", { value: n }, spriteLabel(n))));
  pick.value = def ? c.sprite : "";
  root.replaceChildren(el("h3", {}, "Dibujo"),
    el("label", {}, "Su dibujo (por defecto; en el nivel, cada uno puede llevar otro)", pick));
  const add = (...nodes) => root.append(...nodes.filter(Boolean));
  if (!def) {
    add(
      el("p", { class: "small" }, c.sprite ? `Su dibujo (${c.sprite}) no está en este proyecto.` : "Todavía no tiene dibujo: en el juego es una caja de color."),
      el("p", {}, el("button", { type: "button", class: "primary", onclick: () => newSprite(current.id) }, "✏️ Dibujar uno nuevo")));
    return;
  }
  const map = c.anims || {};
  const stage = el("canvas", { width: 160, height: 160, class: "char-preview" });
  const poseSel = el("select", { onchange: () => startPreview(stage, def, animForPose(c.sprite, map, poseSel.value), spriteBox(c.sprite) || c.size) },
    poses().map(([p, label]) => el("option", { value: p }, label)));
  const users = spriteUsers(c.sprite, current.id);
  add(
    el("div", { class: "char-preview-box" }, stage, el("label", {}, "Ver animación", poseSel)),
    el("p", {}, el("button", { type: "button", class: "primary", onclick: () => editSprite(c.sprite, () => edit(current.id)) }, "✎ Editar este dibujo")),
    users.length ? el("p", { class: "small" }, `Este dibujo también lo usan: ${users.join(", ")}. Si lo cambias, cambia para todos.`) : null,
    el("h3", {}, "Qué animación usa en cada momento"),
    el("table", { class: "pose-table" }, poses().map(([pose, label]) => {
      const used = animForPose(c.sprite, map, pose);
      return el("tr", {}, el("td", {}, label),
        el("td", { class: used ? "" : "small" }, used ? `${used}${commonAnim(used) === used ? "" : ` (= ${commonAnim(used)})`}` : "— sigue la de antes"));
    })),
    el("p", { class: "small" }, "Si al dibujo le falta una, usa otra parecida (andar → quieto; saltar → caer…). Basta con «quieto»."));
  startPreview(stage, def, animForPose(c.sprite, map, poseSel.value), spriteBox(c.sprite) || c.size);
}

async function useSprite(name) {
  if (name) current.c.sprite = name; else delete current.c.sprite;
  // El mapa pose -> animación era del dibujo de antes.
  if (name) current.c.anims = {};
  try {
    await saveCharacter();
    renderEdit();
  } catch (e) { status(e.message, true); }
}

// --- Editar un dibujo ----------------------------------------------------------------

function spriteDef() {
  return art ? P().sprites[art.name] : null;
}

/** Las filas de animaciones: las comunes (con el nombre de antes si lo usa) y las demás que tenga. */
function animRows(def) {
  const has = (n) => def.animations[n] !== undefined;
  const rows = [];
  const taken = new Set();
  const row = (common, label) => {
    const [base, dir] = common.split("_");
    const olds = dir ? oldAnimNames(base).map((o) => `${o}_${dir}`) : oldAnimNames(common);
    const actual = [common, ...olds].find(has) || common;
    taken.add(actual);
    rows.push({ name: actual, common, label });
  };
  for (const [n, label] of Object.entries(COMMON_ANIMS)) row(n, label);
  for (const base of ["idle", "move"]) {
    for (const dir of ["up", "down"]) row(`${base}_${dir}`, `${COMMON_ANIMS[base]}, ${dir === "up" ? "de espaldas" : "de frente"} (desde arriba)`);
  }
  for (const n of Object.keys(def.animations)) if (!taken.has(n)) rows.push({ name: n, common: commonAnim(n), label: n });
  return rows;
}

function editSprite(name, back) {
  stopPreview();
  art = { name, back: back || showList };
  current = null;
  renderSprite();
}

function renderSprite() {
  stopPreview();
  const def = spriteDef();
  if (!def) { showList(); return; }
  const box = def.box ? { ...def.box } : null;
  const nameIn = el("input", { value: def.name || "", placeholder: art.name });
  nameIn.addEventListener("change", () => saveDef({ ...structuredClone(def), name: nameIn.value.trim() || undefined }, "Nombre del dibujo cambiado"));
  const own = el("input", { type: "checkbox", checked: !!box });
  const dim = (key, label) => {
    const i = el("input", { type: "number", min: 4, max: 512, value: box?.[key] ?? def.preview_box?.[key] ?? 32, disabled: !box });
    i.addEventListener("change", () => {
      const d = structuredClone(def);
      d.box = { ...(d.box || {}), [key]: Math.max(4, Math.min(512, Math.round(Number(i.value) || 32))) };
      saveDef(d, "Caja del dibujo cambiada");
    });
    return el("label", {}, label, i);
  };
  own.addEventListener("change", () => {
    const d = structuredClone(def);
    if (own.checked) d.box = { w: def.preview_box?.w || 32, h: def.preview_box?.h || 32 };
    else delete d.box;
    saveDef(d, own.checked ? "El dibujo tiene su propia caja" : "El dibujo usa la caja de cada script");
  });
  const rows = animRows(def);
  const withFrames = rows.filter((r) => def.animations[r.name]?.frames?.length);
  const stage = el("canvas", { width: 160, height: 160, class: "char-preview" });
  const animSel = el("select", { onchange: () => startPreview(stage, def, animSel.value, box || def.preview_box) },
    withFrames.map((r) => el("option", { value: r.name }, r.label)));
  const users = spriteUsers(art.name);
  const basic = ["idle", "move", "jump", "fall", "attack", "hurt"];
  const isBasic = (r) => basic.includes(r.common) && !/_(up|down)$/.test(r.name) || !COMMON_ANIMS[r.common] && !/_(up|down)$/.test(r.common);
  const more = rows.filter((r) => !isBasic(r));
  $("chars-body").replaceChildren(
    el("div", { class: "char-top" },
      el("button", { type: "button", onclick: () => art.back() }, "← Volver"),
      el("b", {}, `Dibujo: ${spriteLabel(art.name)}`), el("span", { class: "small" }, `(${art.name})`)),
    el("div", { class: "char-edit" },
      el("div", { class: "char-form" },
        el("label", {}, "Nombre", nameIn),
        el("h3", {}, "Caja de choque"),
        el("label", { class: "check" }, own, "Este dibujo tiene su propia caja (la usa cualquier script que lo lleve)"),
        el("div", { class: "row" }, dim("w", "Ancho"), dim("h", "Alto"), dim("crouch_h", "Agachado")),
        el("p", { class: "small" }, box ? "Un dibujo grande necesita una caja grande, lo mueva quien lo mueva."
          : "Sin caja propia, usa la de cada script."),
        el("div", { class: "char-preview-box" }, stage, el("label", {}, "Ver animación", animSel)),
        el("p", { class: "small" }, users.length ? `Lo usan por defecto: ${users.join(", ")}.` : "Ningún script lo usa por defecto (se puede poner en el nivel).")),
      el("div", { class: "char-art" },
        el("h3", {}, "Animaciones"),
        el("p", { class: "small" }, "Pulsa un fotograma para dibujarlo; ＋ añade otro (empieza como el anterior). " +
          "Solo hace falta «quieto»: si falta otra, se usa una parecida."),
        rows.filter(isBasic).map((r) => poseRow(def, r)),
        el("details", { open: more.some((r) => def.animations[r.name]) },
          el("summary", {}, "Más animaciones (aterrizar, agachado, alerta, naves, desde arriba…)"),
          more.map((r) => poseRow(def, r))))));
  startPreview(stage, def, animSel.value, box || def.preview_box);
}

function poseRow(def, { name, common, label }) {
  const anim = def.animations[name];
  const frames = anim?.frames || [];
  const strip = el("div", { class: "frames" });
  frames.forEach((f, i) => {
    const cv = el("canvas", { width: 48, height: 48, class: "frame", title: `Fotograma ${i + 1}: pulsa para dibujarlo` });
    frameImage(def, f.file).then((img) => {
      const g = cv.getContext("2d");
      g.imageSmoothingEnabled = false;
      const k = Math.min(48 / img.width, 48 / img.height);
      g.drawImage(img, (48 - img.width * k) / 2, 48 - img.height * k, img.width * k, img.height * k);
    }).catch(() => {});
    strip.append(el("div", { class: "frame-box" },
      cv,
      el("button", { type: "button", class: "frame-del", title: "Quitar este fotograma", onclick: () => removeFrame(name, i) }, "×")));
    cv.addEventListener("click", () => editFrame(name, i, label));
  });
  strip.append(
    el("button", { type: "button", class: "frame-add", title: "Añadir un fotograma", onclick: () => addFrame(name, label) }, "＋"),
    el("button", { type: "button", class: "frame-add", title: "Subir una imagen como fotograma", onclick: () => addFrame(name, label, true) }, "⤒"));
  const fps = el("input", {
    type: "number", min: 1, max: 30, value: anim?.fps ?? 8, title: "Fotogramas por segundo",
    onchange: async (ev) => {
      if (!anim) return;
      const d = structuredClone(def);
      d.animations[name].fps = Math.max(1, Math.min(30, Number(ev.target.value) || 8));
      await saveDef(d, "Velocidad de la animación cambiada");
    },
  });
  const has = (n) => !!def.animations[n]?.frames?.length;
  const m = name.match(/^(.*)_(up|down)$/);
  const instead = anim ? null : (m ? resolveAnim(has, {}, m[1]) : resolveAnim(has, {}, name));
  const note = name !== common && COMMON_ANIMS[common] ? ` (${name}: vale por «${common}»)` : ` (${name})`;
  return el("div", { class: "pose" },
    el("div", { class: "pose-head" }, el("b", {}, label), el("span", { class: "small" }, note),
      anim ? el("label", { class: "small pose-fps" }, "velocidad", fps)
        : el("span", { class: "small" }, instead ? ` — sin dibujo: usa «${instead}»` : " — sin dibujo: sigue la de antes")),
    strip);
}

/** Tamaño de los fotogramas del sprite (el del primero que haya). */
async function frameSize(def) {
  for (const a of Object.values(def.animations)) {
    if (a.frames?.length) {
      const img = await frameImage(def, a.frames[0].file).catch(() => null);
      if (img) return [img.naturalWidth, img.naturalHeight];
    }
  }
  return [32, 32];
}

function usedFiles(def) {
  return new Set(Object.values(def.animations).flatMap((a) => (a.frames || []).map((f) => f.file)));
}

function freeFile(def, anim) {
  const used = usedFiles(def);
  let i = 1;
  while (used.has(`${anim}_${i}.png`)) i++;
  return `${anim}_${i}.png`;
}

/** Un dibujo nuevo (para el script `forChar`, si se da: pasa a ser el suyo). */
async function newSprite(forChar) {
  const c = forChar ? current.c : null;
  const cell = P().sprite_size || 128;
  const sizes = FRAME_SIZES.filter(([w, h]) => w <= cell && h <= cell);
  const want = c?.size || { w: 32, h: 32 };
  const guess = sizes.find(([w, h]) => w >= want.w && h >= want.h) || sizes[sizes.length - 1];
  const fields = [{
    label: "Ancho × alto de cada fotograma (en píxeles)", value: `${guess[0]}x${guess[1]}`,
    options: sizes.map(([w, h]) => [`${w}x${h}`, `${w} × ${h}`]),
  }];
  if (!c) fields.unshift({ label: "Nombre del dibujo", placeholder: "Murciélago" });
  const v = await ask("Dibujo nuevo", fields, (vals) => (!c && !vals[0]?.trim() ? "Ponle un nombre." : ""));
  if (!v) return;
  const label = c ? c.name : v[0].trim();
  const [w, h] = v[v.length - 1].split("x").map(Number);
  const name = uniqueId(slug(c ? forChar : label, "dibujo"), new Set(Object.keys(P().sprites)));
  const def = {
    name: label,
    source: `assets/pj_${name}`,
    scale: 1,
    anchor: { anim: "idle", frame: 0 },
    preview_box: { w: Math.min(want.w, w), h: Math.min(want.h, h) },
    animations: {},
  };
  const canvas = await editImage({ title: `${label} · ${COMMON_ANIMS.idle} · fotograma 1`, width: w, height: h });
  if (!canvas) return;
  try {
    def.animations.idle = { fps: 8, loop: true, frames: [{ file: "idle_1.png" }] };
    await putFile(P().name, `${def.source}/idle_1.png`, await canvasToPng(canvas));
    await putFile(P().name, `assets/anims/${name}.json`, def);
    if (c) {
      c.sprite = name;
      c.anims = {};
      await saveCharacter();
    }
    await pack(`Dibujo ${label} creado`);
    editSprite(name, c ? () => edit(forChar) : showList);
  } catch (e) { status(e.message, true); }
}

async function editFrame(anim, i, label) {
  const def = spriteDef();
  const frames = def.animations[anim].frames;
  const img = await frameImage(def, frames[i].file).catch(() => null);
  const [w, h] = img ? [img.naturalWidth, img.naturalHeight] : await frameSize(def);
  const prev = i > 0 ? await frameImage(def, frames[i - 1].file).catch(() => null) : null;
  const canvas = await editImage({
    title: `${spriteLabel(art.name)} · ${label} · fotograma ${i + 1}`, width: w, height: h, image: img, onion: prev,
    extra: prev ? el("p", { class: "small" }, "En gris, el fotograma anterior, para que encajen.") : null,
  });
  if (!canvas) return;
  // Si el mismo archivo se usa en otro sitio, el dibujo nuevo va a uno propio.
  const shared = Object.entries(def.animations)
    .some(([p, a]) => a.frames.some((f, j) => f.file === frames[i].file && !(p === anim && j === i)));
  try {
    if (shared) frames[i] = { file: freeFile(def, anim) };
    await putFile(P().name, `${def.source}/${frames[i].file}`, await canvasToPng(canvas));
    if (shared) await putFile(P().name, `assets/anims/${art.name}.json`, def);
    await pack("Fotograma guardado");
    renderSprite();
  } catch (e) { status(e.message, true); }
}

async function addFrame(name, label, upload = false) {
  const def = structuredClone(spriteDef());
  const [w, h] = await frameSize(def);
  const once = ["jump", "fall", "land", "hurt", "attack"].includes(commonAnim(name));
  const anim = def.animations[name] ||= { fps: 8, loop: !once, frames: [] };
  const last = anim.frames.length ? anim.frames[anim.frames.length - 1].file : null;
  let image = last ? await frameImage(def, last).catch(() => null) : null;
  if (upload) {
    const file = await pickFile("image/png,image/gif,image/jpeg,image/webp");
    if (!file) return;
    try { image = await fileToCanvas(file, { fit: { w, h } }); } catch (e) { status(e.message, true); return; }
  }
  const prev = last ? await frameImage(def, last).catch(() => null) : null;
  const canvas = await editImage({
    title: `${spriteLabel(art.name)} · ${label} · fotograma ${anim.frames.length + 1}`, width: w, height: h, image, onion: prev,
  });
  if (!canvas) return;
  try {
    const file = freeFile(def, name);
    anim.frames.push({ file });
    await putFile(P().name, `${def.source}/${file}`, await canvasToPng(canvas));
    await saveDef(def, "Fotograma añadido");
  } catch (e) { status(e.message, true); }
}

async function removeFrame(name, i) {
  const def = structuredClone(spriteDef());
  const anim = def.animations[name];
  const total = Object.values(def.animations).reduce((n, a) => n + a.frames.length, 0);
  if (total <= 1) { status("El dibujo necesita al menos un fotograma.", true); return; }
  if (!confirm(`¿Quitar el fotograma ${i + 1}?`)) return;
  const [gone] = anim.frames.splice(i, 1);
  if (!anim.frames.length) {
    delete def.animations[name];
    // El anclaje (dónde están los pies) se mide en otra animación que tenga dibujo.
    if (def.anchor?.anim === name) def.anchor = { anim: Object.keys(def.animations)[0], frame: 0 };
  }
  try {
    await saveDef(def, "Fotograma quitado");
    if (!usedFiles(def).has(gone.file)) await deleteFile(P().name, `${def.source}/${gone.file}`).catch(() => {});
  } catch (e) { status(e.message, true); }
}

async function saveDef(def, what) {
  try {
    await putFile(P().name, `assets/anims/${art.name}.json`, def);
    await pack(what);
    renderSprite();
  } catch (e) { status(e.message, true); }
}

async function pack(what) {
  status(`${what}: preparando los dibujos para el juego…`);
  frameCache.clear();
  const { warnings } = await api("POST", `/api/projects/${P().name}/pack`);
  await ctx.reload();
  frameCache.clear();
  status(warnings?.length ? `${what} (aviso: ${warnings[0]})` : what, !!warnings?.length);
}

// --- Vista previa animada ----------------------------------------------------------

function stopPreview() {
  clearTimeout(previewTimer);
  previewTimer = null;
}

/** Anima la animación `name` del dibujo (o la primera) con la caja de choque encima. */
async function startPreview(stage, def, name, box) {
  stopPreview();
  if (!def) return;
  const anim = (name && def.animations[name]) || def.animations[Object.keys(def.animations)[0]];
  const imgs = (await Promise.all((anim?.frames || []).map((f) => frameImage(def, f.file).catch(() => null)))).filter(Boolean);
  const g = stage.getContext("2d");
  g.imageSmoothingEnabled = false;
  let i = 0;
  box ||= { w: 32, h: 32 };
  const tick = () => {
    g.fillStyle = "#15171c";
    g.fillRect(0, 0, stage.width, stage.height);
    const img = imgs[i % Math.max(1, imgs.length)];
    const base = Math.max(img?.naturalWidth || box.w, img?.naturalHeight || box.h, box.w, box.h);
    const k = Math.max(1, Math.floor((stage.width - 16) / base));
    const ground = stage.height - 12;
    g.fillStyle = "#2d313b";
    g.fillRect(0, ground, stage.width, 12);
    if (img) g.drawImage(img, (stage.width - img.naturalWidth * k) / 2, ground - img.naturalHeight * k, img.naturalWidth * k, img.naturalHeight * k);
    // La caja de choque, para ver si encaja con el dibujo.
    g.strokeStyle = "rgba(255,107,107,0.8)";
    g.strokeRect((stage.width - box.w * k) / 2 + 0.5, ground - box.h * k + 0.5, box.w * k, box.h * k);
    i++;
    if (imgs.length > 1 && $("chars-dialog").open) previewTimer = setTimeout(tick, 1000 / (anim.fps || 8));
  };
  tick();
}
