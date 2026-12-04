// Lo que comparten los módulos del editor: servidor, diálogos y utilidades.

export const $ = (id) => document.getElementById(id);

// La paleta de Usagi por defecto (la de PICO-8), por nombre de gfx.COLOR_*.
export const COLORS = {
  BLACK: "#000000", DARK_BLUE: "#1d2b53", DARK_PURPLE: "#7e2553", DARK_GREEN: "#008751",
  BROWN: "#ab5236", DARK_GRAY: "#5f574f", LIGHT_GRAY: "#c2c3c7", WHITE: "#fff1e8",
  RED: "#ff004d", ORANGE: "#ffa300", YELLOW: "#ffec27", GREEN: "#00e436",
  BLUE: "#29adff", INDIGO: "#83769c", PINK: "#ff77a8", PEACH: "#ffccaa",
};

/** El color de un personaje u objeto ("dark_purple", "PINK"...) en CSS. */
export function colorOf(name, fallback = "PINK") {
  return COLORS[String(name || fallback).toUpperCase()] || COLORS[fallback];
}

export const NAME_RE = /^[a-z][a-z0-9_]{0,39}$/;

export const nameError = (n) =>
  NAME_RE.test(n) ? "" : "El nombre: minúsculas, números y _, empezando por una letra (p. ej. mi_juego).";

/** Petición JSON al servidor; lanza Error con el mensaje del servidor. */
export async function api(method, url, body) {
  const res = await fetch(url, {
    method,
    headers: body !== undefined ? { "Content-Type": "application/json" } : {},
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || `${res.status} ${res.statusText}`);
  return data;
}

/** Escribe un archivo del proyecto (ver server/src/files.rs): JSON o binario. */
export async function putFile(project, path, content) {
  const isBlob = content instanceof Blob || content instanceof ArrayBuffer;
  const res = await fetch(`/api/projects/${project}/file/${path}`, {
    method: "PUT",
    headers: { "Content-Type": isBlob ? "application/octet-stream" : "application/json" },
    body: isBlob ? content : JSON.stringify(content, null, 2),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || `${res.status} ${res.statusText}`);
  return data;
}

export function deleteFile(project, path) {
  return api("DELETE", `/api/projects/${project}/file/${path}`);
}

export function status(text, error = false) {
  const el = $("status");
  el.textContent = text;
  el.title = text;
  el.classList.toggle("error", error);
}

/** Un identificador a partir de un nombre: "Lava roja" -> "lava_roja". */
export function slug(text, fallback = "nuevo") {
  let s = String(text).toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
    .replace(/ñ/g, "n").replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
  if (!/^[a-z]/.test(s)) s = `${fallback}_${s}`.replace(/_+$/, "");
  return s.slice(0, 32);
}

/** `base`, o `base_2`, `base_3`... el primero que no esté en `taken`. */
export function uniqueId(base, taken) {
  const has = (id) => (taken instanceof Set ? taken.has(id) : id in taken);
  if (!has(base)) return base;
  for (let i = 2; ; i++) if (!has(`${base}_${i}`)) return `${base}_${i}`;
}

/** Crea un elemento: el("button", {class: "x", onclick}, "texto", otroNodo). */
export function el(tag, props = {}, ...children) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v === undefined || v === null || v === false) continue;
    if (k === "class") e.className = v;
    else if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
    else if (k === "style" && typeof v === "object") Object.assign(e.style, v);
    else if (k in e && typeof v !== "string") e[k] = v;
    else e.setAttribute(k, v === true ? "" : v);
  }
  for (const c of children.flat()) if (c !== null && c !== undefined && c !== false) e.append(c);
  return e;
}

/** Pide unos campos en el diálogo genérico; `check(valores)` devuelve un error o "".
 *  Cada campo: {label, value?, placeholder?, options?: [[valor, texto]]}.
 *  Resuelve con los valores o null si se cancela. */
export function ask(title, fields, check = () => "") {
  const dlg = $("dialog");
  $("dlg-title").textContent = title;
  $("dlg-error").textContent = "";
  $("dlg-fields").innerHTML = "";
  const inputs = fields.map((f) => {
    const input = f.options
      ? el("select", {}, f.options.map(([v, t]) => el("option", { value: v }, t)))
      : el("input", { value: f.value || "", placeholder: f.placeholder || "" });
    if (f.options && f.value !== undefined) input.value = f.value;
    $("dlg-fields").append(el("label", {}, f.label, input));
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
    dlg.returnValue = "";
    dlg.addEventListener("close", onClose);
    dlg.showModal();
    inputs[0]?.focus();
  });
}

/** Carga una imagen (promesa). */
export function loadImg(src) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error(`no se pudo cargar la imagen ${src}`));
    img.src = src;
  });
}

/** Un canvas a PNG (Blob). */
export function canvasToPng(canvas) {
  return new Promise((resolve) => canvas.toBlob(resolve, "image/png"));
}

/** Convierte un archivo de imagen (png, jpg, gif...) en un canvas, escalado sin
 *  suavizar a `fit` ({w, h}: exacto) o reducido para que quepa en `max` px. */
export async function fileToCanvas(file, { fit, max = 1024 } = {}) {
  const url = URL.createObjectURL(file);
  try {
    const img = await loadImg(url);
    let w = img.naturalWidth, h = img.naturalHeight;
    if (fit) ({ w, h } = fit);
    else if (Math.max(w, h) > max) {
      const k = max / Math.max(w, h);
      w = Math.max(1, Math.round(w * k)); h = Math.max(1, Math.round(h * k));
    }
    const c = el("canvas", { width: w, height: h });
    const g = c.getContext("2d");
    g.imageSmoothingEnabled = false;
    g.drawImage(img, 0, 0, w, h);
    return c;
  } finally {
    URL.revokeObjectURL(url);
  }
}

/** Abre el selector de archivos; resuelve con el archivo elegido o null. */
export function pickFile(accept) {
  return new Promise((resolve) => {
    const input = el("input", { type: "file", accept });
    input.addEventListener("change", () => resolve(input.files[0] || null));
    input.addEventListener("cancel", () => resolve(null));
    input.click();
  });
}

// --- Animaciones: nombres comunes y sustitutos ---------------------------------
// (= core/anim.lua: Anim.COMMON, Anim.resolve, Anim.start; = tools/spritelib.py).
// Cualquier dibujo sirve con cualquier comportamiento: cada pose del
// comportamiento ("walk", "chase"...) usa la animación de su nombre común
// ("move") y, si el dibujo no la tiene, una parecida.

export const COMMON_ANIMS = {
  idle: "quieto", move: "andar / correr / volar", jump: "subiendo", fall: "cayendo", land: "aterrizar",
  attack: "atacar / disparar", hurt: "golpeado", crouch: "agachado", alert: "alerta", stun: "aturdido",
  left: "inclinarse a la izquierda (naves)", right: "inclinarse a la derecha (naves)",
};

const POSE_OF = { run: "move", walk: "move", fly: "move", chase: "move", patrol: "move", charge: "attack", shoot: "attack", recover: "stun" };
const ANIM_FALLBACK = { move: "idle", jump: "fall", fall: "jump", alert: "idle", stun: "hurt" };

/** El nombre común de una pose ("walk" → "move"). */
export const commonAnim = (pose) => POSE_OF[pose] || pose;

/** Los nombres de antes que valen por un nombre común ("move" → run, walk...). */
export const oldAnimNames = (common) => Object.keys(POSE_OF).filter((p) => POSE_OF[p] === common).sort();

function animCandidates(pose) {
  const out = [pose];
  const visited = new Set();
  for (let name = POSE_OF[pose] || pose; name && !visited.has(name); name = ANIM_FALLBACK[name]) {
    visited.add(name);
    for (const n of [name, ...oldAnimNames(name)]) if (!out.includes(n)) out.push(n);
  }
  return out;
}

/** La animación de un dibujo para una pose (has(nombre) dice si la tiene), con
 *  dirección ("move_up") si la hay; null si no tiene ninguna parecida. */
export function resolveAnim(has, map, pose, dir) {
  map ||= {};
  for (const n of animCandidates(pose)) {
    if (dir) {
      const name = map[`${n}_${dir}`] || `${n}_${dir}`;
      if (has(name)) return name;
    }
    const name = map[n] || n;
    if (has(name)) return name;
  }
  return null;
}

/** Para empezar: la de la pose, la de "idle" o la primera (por nombre). */
export function startAnim(names, map, pose) {
  const has = (n) => names.includes(n);
  return resolveAnim(has, map, pose) || resolveAnim(has, map, "idle") || [...names].sort()[0] || null;
}
