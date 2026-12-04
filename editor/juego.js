// ⚙ Juego: lo que vale para todo el juego (src/data/game.json): el título, la
// música de la pantalla de título, por qué nivel se empieza, cuántos jugadores...
// Lo que no se toca aquí se conserva tal cual. Ver core/config.lua (DEFAULTS).

import { $, el, putFile, status } from "./comun.js";
import { spriteLabel } from "./personajes.js";
import { uploadMusic } from "./recursos.js";

let ctx = null;

export function initJuego(context) {
  ctx = context;
  $("game-settings").addEventListener("click", open);
  $("game-save").addEventListener("click", save);
}

const fields = {};

function row(label, input, help) {
  return el("label", {}, label, input, help && el("span", { class: "small" }, help));
}

function check(label, input) {
  return el("label", { class: "check" }, input, label);
}

function open() {
  const p = ctx.project();
  const g = p.game || {};
  const info = g.info || {};
  const players = g.players || {};
  const tracks = p.music.map((f) => f.split(".")[0]);

  fields.title = el("input", { value: info.title || "", maxlength: 60 });
  fields.music = el("select", {},
    el("option", { value: "" }, "(sin música)"),
    tracks.map((t) => el("option", { value: t }, t)),
    el("option", { value: "__upload" }, "⤒ Subir música nueva…"));
  fields.music.value = info.music || "";
  let lastMusic = fields.music.value;
  fields.music.addEventListener("change", async () => {
    if (fields.music.value !== "__upload") { lastMusic = fields.music.value; return; }
    fields.music.value = lastMusic;   // mientras se sube, la de antes
    const name = await uploadMusic();
    if (!name) return;
    if (![...fields.music.options].some((o) => o.value === name)) {
      fields.music.insertBefore(el("option", { value: name }, name), fields.music.lastElementChild);
    }
    fields.music.value = lastMusic = name;
  });
  fields.start = el("select", {},
    el("option", { value: "" }, "(el jugador elige el nivel en el menú)"),
    p.levels.map((l) => el("option", { value: l }, `nivel: ${l}`)));
  fields.start.value = info.start && !info.start.startsWith("world:") ? info.start : "";
  fields.levelSelect = el("input", { type: "checkbox", checked: info.level_select !== false });
  fields.credits = el("textarea", { rows: 2 }, info.credits || "");
  fields.players = el("select", {}, [1, 2, 3, 4].map((n) => el("option", { value: n }, n === 1 ? "1 jugador" : `hasta ${n} jugadores`)));
  fields.players.value = String(players.max || 1);
  fields.sharedLives = el("input", { type: "checkbox", checked: !!players.shared_lives });
  fields.friendlyFire = el("input", { type: "checkbox", checked: !!players.friendly_fire });
  fields.map = el("input", { type: "checkbox", checked: g.map?.enabled !== false });

  // Dibujos para elegir con cuál se juega (players.sprites, core/kit/game/unlocks.lua).
  // Los de los personajes jugadores ya se pueden elegir: no salen aquí.
  const own = new Set(Object.values(p.characters || {}).filter((c) => c.type === "player").map((c) => c.sprite));
  const chosen = new Map((players.sprites || []).map((e) => (typeof e === "string" ? [e, {}] : [e.sprite, e])));
  fields.sprites = Object.keys(p.sprites || {}).filter((n) => !own.has(n)).sort().map((name) => {
    const sel = el("select", {},
      el("option", { value: "" }, "no"),
      el("option", { value: "always" }, "sí, desde el principio"),
      el("option", { value: "clear" }, "sí, al pasarse el juego"));
    const e = chosen.get(name);
    sel.value = !e ? "" : e.unlock === "clear" ? "clear" : "always";
    return { name, sel };
  });
  // Los que no se tocan aquí (dibujos que ya no existen...) se conservan.
  fields.otherSprites = (players.sprites || []).filter((e) => !fields.sprites.some((f) => f.name === (e.sprite || e)));

  $("game-body").replaceChildren(
    row("Título", fields.title, "Sale en grande en la pantalla de título."),
    row("Música del título", fields.music),
    row("Empezar en", fields.start, "Con un nivel, el menú tiene «Nueva partida» y sigue por el «Después» de cada nivel."),
    check("Todos los niveles en el menú del título", fields.levelSelect),
    row("Jugadores", fields.players, "Cada jugador, con su mando."),
    check("Vidas compartidas entre los jugadores", fields.sharedLives),
    check("Fuego amigo (las balas de un jugador hieren a los demás)", fields.friendlyFire),
    check("Mapa del nivel (minimapa)", fields.map),
    el("h3", {}, "Personajes para elegir"),
    el("p", { class: "small" }, fields.sprites.length
      ? "El jugador puede jugar con otro dibujo (con el mismo script). Si hay alguno, antes de empezar sale «Elige personaje»; los que aún no se han ganado salen en silueta."
      : "Todavía no hay más dibujos que los de los jugadores. Haz uno en Personajes › Nuevo dibujo, o usa el de un enemigo."),
    ...fields.sprites.map(({ name, sel }) => row(spriteLabel(name), sel)),
    row("Créditos", fields.credits, "Quién ha hecho el juego, la música..."),
  );
  $("game-error").textContent = "";
  $("game-dialog").showModal();
}

async function save() {
  const p = ctx.project();
  const g = structuredClone(p.game || {});
  const title = fields.title.value.trim();
  if (!title) { $("game-error").textContent = "El juego necesita un título."; return; }
  g.info ||= {};
  g.info.title = title;
  if (fields.music.value) g.info.music = fields.music.value; else delete g.info.music;
  if (fields.start.value) g.info.start = fields.start.value;
  else if (!g.info.start?.startsWith("world:")) delete g.info.start;
  if (fields.levelSelect.checked) delete g.info.level_select; else g.info.level_select = false;
  if (!fields.start.value && !fields.levelSelect.checked && !g.info.start) {
    $("game-error").textContent = "Sin nivel de inicio, los niveles tienen que salir en el menú.";
    return;
  }
  const credits = fields.credits.value.trim();
  if (credits) g.info.credits = credits; else delete g.info.credits;
  g.players = { ...(g.players || {}), max: Number(fields.players.value),
    shared_lives: fields.sharedLives.checked, friendly_fire: fields.friendlyFire.checked };
  const sprites = [...fields.otherSprites, ...fields.sprites.filter((f) => f.sel.value)
    .map((f) => (f.sel.value === "clear" ? { sprite: f.name, unlock: "clear" } : { sprite: f.name }))];
  if (sprites.length) g.players.sprites = sprites; else delete g.players.sprites;
  g.map = { ...(g.map || {}), enabled: fields.map.checked };
  try {
    await putFile(p.name, "src/data/game.json", g);
    await ctx.reload();
    $("game-dialog").close();
    status("Ajustes del juego guardados");
  } catch (e) { $("game-error").textContent = e.message; }
}
