// Editor de píxeles: para dibujar baldosas, decorados y los fotogramas de los
// personajes desde el navegador.
//
//   const ed = pixelEditor(contenedor, { width: 32, height: 32, image });
//   ed.canvas            el dibujo (tamaño real)
//   ed.setImage(img)     cambia el dibujo (deshacer incluido)
//   ed.setOnion(img)     fotograma "fantasma" debajo (el anterior de la animación)
//   ed.onchange = fn     se llama tras cada trazo
//
// Herramientas: lápiz, goma, cubo, cuentagotas, línea y rectángulo; espejo;
// voltear, mover y limpiar; deshacer y rehacer (Ctrl+Z / Ctrl+Y).

import { COLORS, el } from "./comun.js";

const TOOLS = [
  ["pencil", "✏️", "Lápiz (L)", "l"],
  ["eraser", "🧽", "Goma (G)", "g"],
  ["fill", "🪣", "Rellenar (R)", "r"],
  ["picker", "💧", "Cuentagotas (C): coge un color del dibujo", "c"],
  ["line", "📏", "Línea (I)", "i"],
  ["rect", "⬛", "Rectángulo (T)", "t"],
];

const UNDO_MAX = 60;

function hexToRgba(hex) {
  const n = parseInt(hex.slice(1), 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255, 255];
}

function rgbaToHex([r, g, b]) {
  return "#" + [r, g, b].map((v) => v.toString(16).padStart(2, "0")).join("");
}

/** Abre un diálogo con el editor de píxeles. Resuelve con el canvas dibujado
 *  (al pulsar Guardar) o null. `extra`: nodos que se ponen bajo el título. */
export function editImage({ title, width, height, image = null, onion = null, extra = null, saveLabel = "Guardar" }) {
  const box = el("div", { class: "px-box" });
  const err = el("p", { class: "error" });
  const dlg = el("dialog", { class: "big px-dialog" },
    el("form", { method: "dialog" },
      el("h2", {}, title),
      extra,
      box,
      err,
      el("menu", {},
        el("button", { value: "cancel", formnovalidate: true }, "Cancelar"),
        el("button", { value: "ok", class: "primary" }, saveLabel))));
  document.body.append(dlg);
  dlg.showModal();
  const ed = pixelEditor(box, { width, height, image });
  if (onion) ed.setOnion(onion);
  return new Promise((resolve) => {
    dlg.addEventListener("close", () => {
      const ok = dlg.returnValue === "ok";
      const canvas = ed.canvas;
      ed.destroy();
      dlg.remove();
      resolve(ok ? canvas : null);
    });
    // Escape no cierra sin querer un dibujo a medias: pregunta.
    dlg.addEventListener("cancel", (ev) => {
      if (!confirm("¿Cerrar sin guardar el dibujo?")) ev.preventDefault();
    });
  });
}

export function pixelEditor(root, { width, height, image = null } = {}) {
  const W = width, H = height;
  const canvas = el("canvas", { width: W, height: H });
  const g = canvas.getContext("2d", { willReadFrequently: true });
  if (image) g.drawImage(image, 0, 0);

  const view = el("canvas", { class: "px-view" });
  const vg = view.getContext("2d");
  const state = {
    tool: "pencil", color: [0, 0, 0, 255], mirror: false, grid: true,
    zoom: 1, onion: null, undo: [], redo: [], stroke: null, hover: null,
  };
  const api = { canvas, onchange: null };

  // --- Barra de herramientas y paleta ---
  const toolButtons = TOOLS.map(([id, icon, title]) =>
    el("button", { type: "button", title, "data-px-tool": id, onclick: () => setTool(id) }, icon));
  const mirrorBtn = el("button", { type: "button", title: "Espejo: lo que pintas se repite al otro lado (M)", onclick: () => toggleMirror() }, "⇋");
  const gridBtn = el("button", { type: "button", title: "Rejilla", class: "active", onclick: () => { state.grid = !state.grid; gridBtn.classList.toggle("active", state.grid); draw(); } }, "▦");
  const actions = [
    ["↶", "Deshacer (Ctrl+Z)", () => undo()],
    ["↷", "Rehacer (Ctrl+Y)", () => redo()],
    ["⇆", "Voltear en horizontal", () => transform((x, y) => [W - 1 - x, y])],
    ["⇅", "Voltear en vertical", () => transform((x, y) => [x, H - 1 - y])],
    ["←", "Mover todo un píxel a la izquierda", () => shift(-1, 0)],
    ["→", "Mover todo un píxel a la derecha", () => shift(1, 0)],
    ["↑", "Mover todo un píxel arriba", () => shift(0, -1)],
    ["↓", "Mover todo un píxel abajo", () => shift(0, 1)],
    ["🗑", "Borrar todo el dibujo", () => { begin(); g.clearRect(0, 0, W, H); commit(); }],
  ].map(([t, title, fn]) => el("button", { type: "button", title, onclick: fn }, t));

  const swatch = el("span", { class: "px-current", title: "Color actual" });
  const custom = el("input", { type: "color", title: "Otro color", oninput: (ev) => setColor(hexToRgba(ev.target.value)) });
  const swatches = [
    ...Object.entries(COLORS).map(([name, hex]) =>
      el("button", { type: "button", class: "px-swatch", title: name.toLowerCase().replace("_", " "), style: { background: hex }, onclick: () => setColor(hexToRgba(hex)) })),
    el("button", { type: "button", class: "px-swatch px-clear", title: "Transparente (como la goma)", onclick: () => setTool("eraser") }),
  ];
  const recentBox = el("div", { class: "px-recent" });
  const recent = [];
  const info = el("span", { class: "small px-info" });

  root.classList.add("px-editor");
  root.append(
    el("div", { class: "px-tools" }, toolButtons, mirrorBtn, gridBtn),
    el("div", { class: "px-stage" }, view),
    el("div", { class: "px-side" },
      el("div", { class: "px-colors" }, swatch, custom),
      el("div", { class: "px-swatches" }, swatches),
      el("div", { class: "small" }, "Usados:"), recentBox,
      el("div", { class: "px-actions" }, actions),
      info),
  );

  function setTool(id) {
    state.tool = id;
    for (const b of toolButtons) b.classList.toggle("active", b.dataset.pxTool === id);
  }
  function toggleMirror() {
    state.mirror = !state.mirror;
    mirrorBtn.classList.toggle("active", state.mirror);
    draw();
  }
  function setColor(rgba) {
    state.color = rgba;
    swatch.style.background = rgbaToHex(rgba);
    custom.value = rgbaToHex(rgba);
    if (state.tool === "eraser" || state.tool === "picker") setTool("pencil");
  }
  function remember(rgba) {
    const hex = rgbaToHex(rgba);
    const i = recent.indexOf(hex);
    if (i === 0) return;
    if (i > 0) recent.splice(i, 1);
    recent.unshift(hex);
    recent.length = Math.min(recent.length, 12);
    recentBox.replaceChildren(...recent.map((h) =>
      el("button", { type: "button", class: "px-swatch", title: h, style: { background: h }, onclick: () => setColor(hexToRgba(h)) })));
  }
  setTool("pencil");
  setColor([0, 0, 0, 255]);

  // --- Píxeles ---
  function snapshot() { return g.getImageData(0, 0, W, H); }
  function begin() {
    state.undo.push(snapshot());
    if (state.undo.length > UNDO_MAX) state.undo.shift();
    state.redo = [];
  }
  function commit() { draw(); api.onchange?.(); }
  function undo() {
    if (!state.undo.length) return;
    state.redo.push(snapshot());
    g.putImageData(state.undo.pop(), 0, 0);
    commit();
  }
  function redo() {
    if (!state.redo.length) return;
    state.undo.push(snapshot());
    g.putImageData(state.redo.pop(), 0, 0);
    commit();
  }
  function transform(map) {
    begin();
    const src = snapshot(), dst = g.createImageData(W, H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const [nx, ny] = map(x, y);
      const i = (y * W + x) * 4, j = (ny * W + nx) * 4;
      for (let k = 0; k < 4; k++) dst.data[j + k] = src.data[i + k];
    }
    g.putImageData(dst, 0, 0);
    commit();
  }
  function shift(dx, dy) {
    transform((x, y) => [(x + dx + W) % W, (y + dy + H) % H]);
  }

  /** Pinta (o borra) un píxel, y su reflejo con el espejo. */
  function plot(img, x, y, rgba) {
    const put = (px) => {
      if (px < 0 || y < 0 || px >= W || y >= H) return;
      const i = (y * W + px) * 4;
      img.data[i] = rgba[0]; img.data[i + 1] = rgba[1]; img.data[i + 2] = rgba[2]; img.data[i + 3] = rgba[3];
    };
    put(x);
    if (state.mirror) put(W - 1 - x);
  }
  function lineCells(x0, y0, x1, y1) {
    const out = [];
    const dx = Math.abs(x1 - x0), dy = -Math.abs(y1 - y0);
    const sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1;
    let err = dx + dy;
    for (;;) {
      out.push([x0, y0]);
      if (x0 === x1 && y0 === y1) break;
      const e2 = 2 * err;
      if (e2 >= dy) { err += dy; x0 += sx; }
      if (e2 <= dx) { err += dx; y0 += sy; }
    }
    return out;
  }
  function rectCells(x0, y0, x1, y1) {
    const out = [];
    const [ax, bx] = [Math.min(x0, x1), Math.max(x0, x1)], [ay, by] = [Math.min(y0, y1), Math.max(y0, y1)];
    for (let x = ax; x <= bx; x++) out.push([x, ay], [x, by]);
    for (let y = ay; y <= by; y++) out.push([ax, y], [bx, y]);
    return out;
  }
  function floodFill(img, x, y, rgba) {
    const at = (px, py) => (py * W + px) * 4;
    const target = img.data.slice(at(x, y), at(x, y) + 4);
    const same = (i) => target[3] === 0 ? img.data[i + 3] === 0
      : img.data[i] === target[0] && img.data[i + 1] === target[1] && img.data[i + 2] === target[2] && img.data[i + 3] === target[3];
    if (target[3] === rgba[3] && (rgba[3] === 0 || (target[0] === rgba[0] && target[1] === rgba[1] && target[2] === rgba[2]))) return;
    const stack = [[x, y]];
    const seen = new Uint8Array(W * H);
    while (stack.length) {
      const [px, py] = stack.pop();
      if (px < 0 || py < 0 || px >= W || py >= H || seen[py * W + px]) continue;
      seen[py * W + px] = 1;
      const i = at(px, py);
      if (!same(i)) continue;
      img.data[i] = rgba[0]; img.data[i + 1] = rgba[1]; img.data[i + 2] = rgba[2]; img.data[i + 3] = rgba[3];
      stack.push([px + 1, py], [px - 1, py], [px, py + 1], [px, py - 1]);
    }
  }

  // --- Vista ---
  function layout() {
    const r = view.parentElement?.getBoundingClientRect();
    const availW = Math.max(160, (r?.width || 420) - 8), availH = Math.max(160, (r?.height || 420) - 8);
    state.zoom = Math.max(1, Math.floor(Math.min(availW / W, availH / H)));
    view.width = W * state.zoom;
    view.height = H * state.zoom;
    draw();
  }
  function draw() {
    const z = state.zoom;
    vg.imageSmoothingEnabled = false;
    // Cuadros grises: lo transparente.
    const c = Math.max(4, z * 2);
    for (let y = 0; y < view.height; y += c) for (let x = 0; x < view.width; x += c) {
      vg.fillStyle = ((x / c + y / c) & 1) ? "#3a3d46" : "#2c2f37";
      vg.fillRect(x, y, c, c);
    }
    if (state.onion) {
      vg.globalAlpha = 0.3;
      vg.drawImage(state.onion, 0, 0, W * z, H * z);
      vg.globalAlpha = 1;
    }
    vg.drawImage(canvas, 0, 0, W * z, H * z);
    // Vista previa de la línea o el rectángulo que se está haciendo.
    const s = state.stroke;
    if (s?.shape && state.hover) {
      const cells = (s.shape === "line" ? lineCells : rectCells)(s.x0, s.y0, state.hover.x, state.hover.y);
      vg.fillStyle = state.tool === "eraser" ? "#ff6b6b" : rgbaToHex(state.color);
      for (const [x, y] of cells) {
        vg.fillRect(x * z, y * z, z, z);
        if (state.mirror) vg.fillRect((W - 1 - x) * z, y * z, z, z);
      }
    }
    if (state.grid && z >= 6) {
      vg.strokeStyle = "rgba(255,255,255,0.12)";
      vg.lineWidth = 1;
      vg.beginPath();
      for (let x = 0; x <= W; x++) { vg.moveTo(x * z + 0.5, 0); vg.lineTo(x * z + 0.5, H * z); }
      for (let y = 0; y <= H; y++) { vg.moveTo(0, y * z + 0.5); vg.lineTo(W * z, y * z + 0.5); }
      vg.stroke();
    }
    if (state.mirror) {
      vg.strokeStyle = "rgba(76,195,138,0.7)";
      vg.beginPath(); vg.moveTo(W * z / 2 + 0.5, 0); vg.lineTo(W * z / 2 + 0.5, H * z); vg.stroke();
    }
    if (state.hover && !s) {
      vg.strokeStyle = "#fff";
      vg.strokeRect(state.hover.x * z + 0.5, state.hover.y * z + 0.5, z - 1, z - 1);
    }
  }

  function cellOf(ev) {
    const r = view.getBoundingClientRect();
    return {
      x: Math.floor((ev.clientX - r.left) / r.width * W),
      y: Math.floor((ev.clientY - r.top) / r.height * H),
    };
  }

  view.addEventListener("contextmenu", (ev) => ev.preventDefault());
  view.addEventListener("pointerdown", (ev) => {
    view.setPointerCapture(ev.pointerId);
    const { x, y } = cellOf(ev);
    const erase = ev.button === 2 || state.tool === "eraser";
    const rgba = erase ? [0, 0, 0, 0] : state.color;
    if (state.tool === "picker") {
      const d = g.getImageData(x, y, 1, 1).data;
      if (d[3] > 0) setColor([d[0], d[1], d[2], 255]);
      else setTool("eraser");
      return;
    }
    begin();
    if (!erase) remember(state.color);
    if (state.tool === "fill") {
      const img = snapshot();
      floodFill(img, x, y, rgba);
      g.putImageData(img, 0, 0);
      commit();
      return;
    }
    if (state.tool === "line" || state.tool === "rect") {
      state.stroke = { shape: state.tool, x0: x, y0: y, rgba };
      draw();
      return;
    }
    const img = snapshot();
    plot(img, x, y, rgba);
    g.putImageData(img, 0, 0);
    state.stroke = { last: { x, y }, rgba, img };
    draw();
  });
  view.addEventListener("pointermove", (ev) => {
    const c = cellOf(ev);
    state.hover = c;
    info.textContent = c.x >= 0 && c.y >= 0 && c.x < W && c.y < H ? `${c.x}, ${c.y} · ${W}×${H}` : `${W}×${H}`;
    const s = state.stroke;
    if (s?.img) {
      for (const [x, y] of lineCells(s.last.x, s.last.y, c.x, c.y)) plot(s.img, x, y, s.rgba);
      g.putImageData(s.img, 0, 0);
      s.last = c;
    }
    draw();
  });
  const end = () => {
    const s = state.stroke;
    state.stroke = null;
    if (!s) return;
    if (s.shape && state.hover) {
      const img = snapshot();
      const cells = (s.shape === "line" ? lineCells : rectCells)(s.x0, s.y0, state.hover.x, state.hover.y);
      for (const [x, y] of cells) plot(img, x, y, s.rgba);
      g.putImageData(img, 0, 0);
    }
    commit();
  };
  view.addEventListener("pointerup", end);
  view.addEventListener("pointercancel", end);
  view.addEventListener("pointerleave", () => { state.hover = null; draw(); });

  const keys = (ev) => {
    if (!root.isConnected || ev.target.closest("input, select, textarea")) return;
    if (!root.closest("dialog")?.open) return;
    const k = ev.key.toLowerCase();
    if ((ev.ctrlKey || ev.metaKey) && k === "z") { ev.preventDefault(); ev.stopPropagation(); ev.shiftKey ? redo() : undo(); return; }
    if ((ev.ctrlKey || ev.metaKey) && k === "y") { ev.preventDefault(); ev.stopPropagation(); redo(); return; }
    if (ev.ctrlKey || ev.metaKey || ev.altKey) return;
    const t = TOOLS.find((t) => t[3] === k);
    if (t) setTool(t[0]);
    if (k === "m") toggleMirror();
  };
  document.addEventListener("keydown", keys, true);
  const ro = new ResizeObserver(layout);
  ro.observe(root.querySelector(".px-stage"));

  api.setImage = (img, { keepUndo = true } = {}) => {
    if (keepUndo) begin(); else { state.undo = []; state.redo = []; }
    g.clearRect(0, 0, W, H);
    if (img) g.drawImage(img, 0, 0);
    draw();
  };
  api.setOnion = (img) => { state.onion = img; draw(); };
  api.isEmpty = () => !snapshot().data.some((v, i) => i % 4 === 3 && v > 0);
  api.destroy = () => { document.removeEventListener("keydown", keys, true); ro.disconnect(); root.replaceChildren(); root.classList.remove("px-editor"); };
  api.layout = layout;
  layout();
  return api;
}
