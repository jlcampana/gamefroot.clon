-- Jugar un mundo de salas (core/world.lua) en la escena de juego: dónde se
-- llega al entrar en una sala, las salidas y la transición entre salas.
-- Ver docs/tecnica/mundos.md.
--
-- State.world (solo si se juega un mundo; si no, nil):
--   { name, room, visited, transition, arrive = { exit, from = {x, y, w, h} } o
--     { pos = {x, y} }, memory (core/world.lua), abilities }
--
-- Modo metroidvania (docs/tecnica/metroidvania.md): la memoria de cada sala, las
-- habilidades que se consiguen, los puntos de guardado y volver al último
-- al perder todas las vidas.

local World = require("core.world")
local Group = require("core.group")
local Mechanisms = require("core.mechanisms")
local Characters = require("core.characters")

local WorldPlay = {}

function WorldPlay.active()
  return State.world ~= nil
end

function WorldPlay.world()
  return World.load(State.world.name)
end

-- Empezar un mundo desde el título.
function WorldPlay.start(name)
  local w = World.load(name)
  State.world = World.new_state(w)
  State.world.arrive = { exit = { entry = w.start.entry } }
  State.level_name = w.rooms[w.start.room].level
end

-- Personaje por defecto en un mundo (si la sala no tiene inicio).
function WorldPlay.character()
  return WorldPlay.active() and WorldPlay.world().character or nil
end

-- Al crear la sala: coloca a los jugadores donde se llega (la entrada con
-- nombre o el borde contrario por el que se salió). Devuelve true si los ha
-- colocado.
function WorldPlay.arrive(lv, players)
  local arrive = State.world and State.world.arrive
  if not arrive then return false end
  State.world.arrive = nil
  local x, y
  if arrive.pos then
    x, y = arrive.pos[1], arrive.pos[2]
  else
    x, y = World.arrival(arrive.exit or {}, arrive.from or { x = 0, y = 0, w = 0, h = 0 }, lv.data,
      lv.world_w, lv.world_h)
  end
  if not x then return false end
  for i, p in ipairs(players) do
    p.x = x - p.w / 2 + (i - 1) * 24
    p.y = y - p.h
  end
  return true
end

-- Salidas de la sala actual.
function WorldPlay.exits(lv)
  return World.exits(WorldPlay.world(), State.world.room, lv.data)
end

-- ¿Sale alguien? Entonces empieza la transición (se van todos juntos).
function WorldPlay.check_exits(g, lv, intents)
  if not WorldPlay.active() or State.world.transition then return false end
  local exits = WorldPlay.exits(lv)
  for _, p in ipairs(Group.active(g.players)) do
    local e = World.exit_hit(exits, p, intents[p.slot] or {}, lv.world_w, lv.world_h, lv.tilemap.ts)
    if e and WorldPlay.world().rooms[e.to] then
      World.start_transition(State.world, WorldPlay.world().transition or "fade", e)
      local tr = State.world.transition
      tr.from = { x = p.x, y = p.y, w = p.w, h = p.h }
      tr.from_level = lv.name
      tr.from_cam = { x = g.camera.x, y = g.camera.y }
      return true
    end
  end
  return false
end

-- Avanza la transición. remember() guarda la memoria de la sala que se
-- deja; reinit() vuelve a crear la escena (con la sala nueva). Devuelve
-- true mientras dure (el juego se para).
function WorldPlay.update(dt, reinit, remember)
  if not WorldPlay.active() or not State.world.transition then return false end
  local tr = State.world.transition
  local ev = World.update_transition(State.world, dt)
  if ev == "switch" and tr then
    remember()
    local w = WorldPlay.world()
    local to = tr.exit.to
    State.world.room = to
    State.world.visited[to] = true
    State.world.arrive = { exit = tr.exit, from = tr.from }
    State.level_name = w.rooms[to].level
    reinit()
  end
  return State.world.transition ~= nil
end

-- Dibujo de la transición. draw_room(level_name, cam) dibuja una sala
-- (fondo, baldosas, objetos) con una cámara. Devuelve true si ya ha
-- dibujado la escena entera (desplazamiento) y no hay que dibujar más.
function WorldPlay.draw_transition(g, draw_room)
  local tr = State.world and State.world.transition
  if not tr then return false end
  if tr.kind == "slide" and tr.phase == "in" then
    local k, dx, dy = World.slide_progress(tr)
    local W, H = usagi.GAME_W, usagi.GAME_H
    -- La vieja se va hacia el lado contrario y la nueva entra.
    draw_room(tr.from_level, { x = tr.from_cam.x + dx * k * W, y = tr.from_cam.y + dy * k * H,
                               mode = "fixed", view = g.camera.view }, -dx * k * W, -dy * k * H)
    draw_room(g.name, { x = g.camera.x - dx * (1 - k) * W, y = g.camera.y - dy * (1 - k) * H,
                        mode = "fixed", view = g.camera.view }, dx * (1 - k) * W, dy * (1 - k) * H)
    return true
  end
  return false
end

-- --- Memoria de las salas (metroidvania) --------------------------------------

-- Índices (en el nivel) de los enemigos que no reaparecen y ya han muerto:
-- los que se crearon (g.spawned[i] = personaje) y ya no están vivos.
local function dead_now(g)
  local alive = {}
  for _, e in ipairs(g.enemies) do
    if e.obj_index then alive[e.obj_index] = true end
  end
  local dead = {}
  for i, kind in pairs(g.spawned or {}) do
    local c = Characters.get(kind)
    if not alive[i] and c and c.respawn == false then dead[i] = true end
  end
  return dead
end

-- Al salir de una sala.
function WorldPlay.remember(g, lv)
  if not WorldPlay.active() then return end
  World.remember(State.world, State.world.room, lv.mech_defs, g.mech, g.taken, dead_now(g))
end

-- ¿No hay que crear el enemigo i de esta sala? (Murió y no reaparece.)
function WorldPlay.is_dead(i)
  if not WorldPlay.active() then return false end
  return World.memory(State.world, State.world.room).dead[i] == true
end

-- Al entrar en una sala: objetos ya cogidos, mecanismos persistentes y lo
-- que se hizo desde otra sala.
function WorldPlay.restore_room(g, lv)
  if not WorldPlay.active() then return end
  local m = World.memory(State.world, State.world.room)
  for i in pairs(m.taken) do g.taken[i] = true end
  for _, d in ipairs(lv.mech_defs) do
    local want = m.mech[d.id]
    if want and g.mech[d.id] then
      local s = g.mech[d.id]
      s.state, s.anim, s.t = want, 1, 0
      s.cleared = d.type == "door" and want == "open" or nil
    end
  end
  Mechanisms.sync(lv.mech_defs, g.mech, lv.tilemap)
  for _, op in ipairs(m.ops) do
    local d = lv.mech_by_id[op.id]
    if d then
      Mechanisms.apply(d, g.mech[d.id], lv.tilemap, op.op)
      if d.persistent then m.mech[d.id] = g.mech[d.id].state end
    end
  end
  m.ops = {}
end

-- Una acción sobre "sala:id": si es de otra sala, se apunta para cuando
-- se entre en ella. Devuelve true si la ha apuntado (no es de esta sala).
function WorldPlay.remote(target, op)
  local room, id = tostring(target):match("^([%w_]+):([%w_]+)$")
  if not room then return false end
  if WorldPlay.active() and room ~= State.world.room then
    World.remote_op(State.world, room, id, op)
    return true
  end
  return false, id
end

-- --- Habilidades ----------------------------------------------------------------

-- Habilidades y objetos conseguidos (mejoras, llaves, tarjetas): en un
-- mundo, del mundo (se guardan con la partida); en un nivel suelto, de la
-- partida en curso (State.stats.abilities).
function WorldPlay.give(name)
  if WorldPlay.active() then
    World.give(State.world, name)
  elseif State.stats then
    State.stats.abilities = State.stats.abilities or {}
    State.stats.abilities[name] = true
  end
end

function WorldPlay.has(name)
  if WorldPlay.active() then return (State.world.abilities or {})[name] == true end
  return State.stats ~= nil and (State.stats.abilities or {})[name] == true
end

-- Las habilidades conseguidas que empiezan por `prefix` (p. ej. "key_": las
-- llaves y tarjetas, para el inventario).
function WorldPlay.owned(prefix)
  local all = WorldPlay.active() and State.world.abilities or (State.stats and State.stats.abilities)
  local out = {}
  for name, has in pairs(all or {}) do
    if has and name:sub(1, #prefix) == prefix then table.insert(out, name) end
  end
  return out
end

-- ¿Puede usar la habilidad? Fuera de un mundo, siempre (lo decide su personaje).
function WorldPlay.can(name)
  if not WorldPlay.active() then return true end
  return World.ability(WorldPlay.world(), State.world, name)
end

-- ¿El mundo la bloquea hasta conseguirla?
function WorldPlay.locked(name)
  if not WorldPlay.active() then return false end
  for _, l in ipairs(WorldPlay.world().locked or {}) do
    if l == name then return true end
  end
  return false
end

-- --- Guardar y continuar ----------------------------------------------------------

-- Guarda la partida en un punto de guardado (x, y = sus pies).
function WorldPlay.save(x, y)
  State.save.worlds = State.save.worlds or {}
  State.save.worlds[State.world.name] = { world = World.snapshot(State.world), x = x, y = y }
  usagi.save(State.save)
end

---@return {world: table, x: number, y: number}|nil
function WorldPlay.saved(name)
  return State.save.worlds and State.save.worlds[name] or nil
end

-- Empezar desde la partida guardada de un mundo.
function WorldPlay.continue(name)
  local sv = assert(WorldPlay.saved(name), "no saved game for world " .. tostring(name))
  local w = World.load(name)
  State.world = World.restore(sv.world)
  State.world.arrive = { pos = { sv.x, sv.y } }
  State.level_name = w.rooms[State.world.room].level
end

-- Al perder todas las vidas en un mundo con partida guardada: se vuelve al
-- último punto de guardado con vidas nuevas. reinit() vuelve a crear la
-- escena. Devuelve false si no hay partida guardada (se acaba el juego).
function WorldPlay.respawn_at_save(reinit)
  if not WorldPlay.active() or not WorldPlay.saved(State.world.name) then return false end
  local members = {}
  for i, p in ipairs(State.stats.players) do members[i] = { source = p.source, character = p.character, sprite = p.sprite } end
  State.members = members
  State.stats = nil
  WorldPlay.continue(State.world.name)
  reinit()
  return true
end

-- El negro del fundido, encima de todo.
function WorldPlay.draw_overlay()
  local tr = State.world and State.world.transition
  local a = World.fade_alpha(tr)
  if a > 0 then
    gfx.rect_fill(0, 0, usagi.GAME_W, usagi.GAME_H, gfx.COLOR_BLACK, a)
  end
end

return WorldPlay
