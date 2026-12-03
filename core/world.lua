-- Mundos de salas: niveles del editor conectados por salidas. Lo usan un
-- Zelda (cada sala, una o varias pantallas de la vista desde arriba), un
-- metroidvania o un juego lineal dividido en zonas. Ver docs/tecnica/mundos.md.
--
-- data/worlds/<mundo>.json (y data/worlds/index.json, lo mantiene el
-- editor de mundos):
--   { "name": "La mazmorra", "transition": "slide",      fade | slide | cut
--     "start": { "room": "entrada", "entry": "inicio" },
--     "zones": { "sotano": { "name": "El sótano", "color": "DARK_BLUE" } },
--     "rooms": { "entrada": { "level": "entrada", "map": [0, 0, 2, 1], "zone": "sotano",
--                             "exits": [ {"edge": "right", "to": "pasillo"} ] },
--                "pasillo": { "level": "pasillo", "map": [2, 0, 3, 1] } } }
--   map = posición y tamaño de la sala en la rejilla del mapa del mundo.
--
-- Las salidas por un BORDE van en el mundo (rooms.<id>.exits, las pone el
-- editor de mundos); las salidas por una ZONA del nivel (una puerta, una
-- cueva) y las ENTRADAS con nombre van en el nivel (editor de niveles):
--   "entries": [ { "id": "inicio", "x": 64, "y": 320 } ]           x centro, y pies
--   "exits":   [ { "zone": [30, 6, 2, 3], "to": "torre", "entry": "abajo" } ]
--
-- Al salir por un borde sin "entry", se llega por el borde contrario de la
-- sala nueva a la misma altura (o la misma x, en vertical), como en Zelda.
--
-- Estado (solo datos, en State.world): { name, room, visited = {[room] = true},
-- transition = {...} }.

local World = {}

World.TRANSITION_TIME = 0.35   -- s de cada mitad de un fundido / de un desplazamiento

local cache = {}

function World.load(name)
  if not cache[name] then
    local data = usagi.read_json("worlds/" .. name .. ".json")
    data.id = name
    data.rooms = data.rooms or {}
    data.zones = data.zones or {}
    cache[name] = data
  end
  return cache[name]
end

-- Lista de mundos (data/worlds/index.json).
function World.list()
  local ok, data = pcall(usagi.read_json, "worlds/index.json")
  return ok and data.worlds or {}
end

function World.new_state(world)
  return { name = world.id, room = world.start.room, visited = { [world.start.room] = true }, transition = nil }
end

-- Salidas de una sala: las de borde (del mundo) y las de zona (del nivel).
function World.exits(world, room_id, level_data)
  local out = {}
  for _, e in ipairs((world.rooms[room_id] or {}).exits or {}) do table.insert(out, e) end
  for _, e in ipairs(level_data.exits or {}) do table.insert(out, e) end
  return out
end

-- ¿Sale el cuerpo `b` por alguna salida? Por un borde: tocándolo y yendo
-- hacia fuera (intent.move_x / move_y) o, abajo, cayéndose del mundo. Por
-- una zona: entrando en ella. Devuelve la salida o nil.
function World.exit_hit(exits, b, intent, world_w, world_h, ts)
  for _, e in ipairs(exits) do
    if e.edge == "left" and b.x <= 0.5 and (intent.move_x or 0) < 0 then return e end
    if e.edge == "right" and b.x + b.w >= world_w - 0.5 and (intent.move_x or 0) > 0 then return e end
    if e.edge == "top" and b.y <= 0.5 and (intent.move_y or 0) < 0 then return e end
    if e.edge == "bottom" and (b.y + b.h >= world_h - 0.5 and (intent.move_y or 0) > 0 or b.y > world_h) then
      return e
    end
    if e.zone then
      local z = e.zone
      if util.rect_overlap(b, { x = z[1] * ts, y = z[2] * ts, w = z[3] * ts, h = z[4] * ts }) then return e end
    end
  end
  return nil
end

local OPPOSITE = { left = "right", right = "left", top = "bottom", bottom = "top" }

-- Dónde aparece (pies: x centro, y abajo) en la sala nueva. `from` = el
-- cuerpo en la sala vieja (para conservar la altura en salidas por borde).
-- level_data = el nivel de la sala nueva; world_w/h = su tamaño en px.
function World.arrival(exit, from, level_data, world_w, world_h)
  if exit.entry then
    for _, en in ipairs(level_data.entries or {}) do
      if en.id == exit.entry then return en.x, en.y end
    end
  end
  local side = OPPOSITE[exit.edge or ""]
  local cx, feet = from.x + from.w / 2, from.y + from.h
  local margin = from.w / 2 + 4
  if side == "left" then return margin, math.min(feet, world_h) end
  if side == "right" then return world_w - margin, math.min(feet, world_h) end
  if side == "top" then return math.min(cx, world_w - margin), from.h + 4 end
  if side == "bottom" then return math.min(cx, world_w - margin), world_h - 4 end
  -- Sin entrada ni borde: la primera entrada del nivel, o su inicio.
  local first = (level_data.entries or {})[1]
  if first then return first.x, first.y end
  return nil
end

-- Empieza una transición a la sala `to`. kind: fade | slide | cut.
function World.start_transition(st, kind, exit)
  st.transition = { kind = kind or "fade", t = 0, phase = "out", exit = exit, from_room = st.room }
end

-- Avanza la transición. Devuelve "switch" el fotograma en que hay que
-- cambiar de sala (a mitad del fundido, o al empezar un desplazamiento),
-- "done" al terminar, o nil.
function World.update_transition(st, dt)
  local tr = st.transition
  if not tr then return nil end
  tr.t = tr.t + dt
  if tr.phase == "out" then
    if tr.kind ~= "fade" or tr.t >= World.TRANSITION_TIME then
      tr.phase, tr.t = "in", 0
      return "switch"
    end
  elseif tr.phase == "in" then
    if tr.kind == "cut" or tr.t >= World.TRANSITION_TIME then
      st.transition = nil
      return "done"
    end
  end
  return nil
end

-- Opacidad del negro del fundido (0..1).
function World.fade_alpha(tr)
  if not tr or tr.kind ~= "fade" then return 0 end
  local k = math.min(1, tr.t / World.TRANSITION_TIME)
  return tr.phase == "out" and k or 1 - k
end

-- Desplazamiento: progreso 0..1 y dirección (dx, dy: hacia dónde se va).
function World.slide_progress(tr)
  local dirs = { left = { -1, 0 }, right = { 1, 0 }, top = { 0, -1 }, bottom = { 0, 1 } }
  local d = dirs[tr.exit and tr.exit.edge or ""] or { 1, 0 }
  return math.min(1, tr.t / World.TRANSITION_TIME), d[1], d[2]
end

-- --- Memoria del mundo (modo metroidvania) -----------------------------------
--
-- State.world.memory[room] = {
--   mech  = { [id] = estado },     mecanismos con "persistent": true
--   ops   = { {id, op} },          operaciones hechas DESDE OTRA SALA (un
--                                  botón aquí que abre una puerta allí):
--                                  se aplican al entrar
--   taken = { [i] = true },        objetos recogidos (índice en el nivel)
--   dead  = { [i] = true },        enemigos que no reaparecen (índice)
-- }
-- State.world.abilities = { [nombre] = true }  (doble salto, disparar, llaves...)

function World.memory(st, room)
  st.memory = st.memory or {}
  st.memory[room] = st.memory[room] or { mech = {}, ops = {}, taken = {}, dead = {} }
  return st.memory[room]
end

-- Recordar una sala al salir de ella. mech_defs y mech_st: los mecanismos
-- del nivel y su estado; taken: objetos recogidos; dead: índices de los
-- enemigos muertos que no reaparecen.
function World.remember(st, room, mech_defs, mech_st, taken, dead)
  local m = World.memory(st, room)
  for _, d in ipairs(mech_defs or {}) do
    if d.persistent and mech_st[d.id] then m.mech[d.id] = mech_st[d.id].state end
  end
  m.ops = {}
  for i in pairs(taken or {}) do m.taken[i] = true end
  for i in pairs(dead or {}) do m.dead[i] = true end
end

-- Una operación sobre un mecanismo de OTRA sala ("sala:id" en la acción).
function World.remote_op(st, room, id, op)
  table.insert(World.memory(st, room).ops, { id = id, op = op })
end

-- ¿Puede usar esa habilidad? Si el mundo la bloquea ("locked": [...]),
-- solo cuando se ha conseguido.
function World.ability(world, st, name)
  for _, l in ipairs(world.locked or {}) do
    if l == name then return (st.abilities or {})[name] == true end
  end
  return true
end

function World.give(st, name)
  st.abilities = st.abilities or {}
  st.abilities[name] = true
end

-- Copia del estado del mundo para guardar la partida (usagi.save: solo
-- claves string o listas densas: los índices de taken/dead se guardan
-- como texto).
function World.snapshot(st)
  local mem = {}
  for room, m in pairs(st.memory or {}) do
    local taken, dead = {}, {}
    for i in pairs(m.taken) do taken[tostring(i)] = true end
    for i in pairs(m.dead) do dead[tostring(i)] = true end
    local mech = {}
    for k, v in pairs(m.mech) do mech[k] = v end
    mem[room] = { mech = mech, taken = taken, dead = dead }
  end
  local visited, abilities = {}, {}
  for k in pairs(st.visited or {}) do visited[k] = true end
  for k in pairs(st.abilities or {}) do abilities[k] = true end
  return { name = st.name, room = st.room, memory = mem, visited = visited, abilities = abilities }
end

-- Estado del mundo desde una partida guardada.
function World.restore(snap)
  local st = { name = snap.name, room = snap.room, visited = {}, abilities = {}, memory = {} }
  for k in pairs(snap.visited or {}) do st.visited[k] = true end
  for k in pairs(snap.abilities or {}) do st.abilities[k] = true end
  for room, m in pairs(snap.memory or {}) do
    local mm = World.memory(st, room)
    for k, v in pairs(m.mech or {}) do mm.mech[k] = v end
    for k in pairs(m.taken or {}) do mm.taken[tonumber(k)] = true end
    for k in pairs(m.dead or {}) do mm.dead[tonumber(k)] = true end
  end
  return st
end

-- Solo para las pruebas.
function World._reset()
  cache = {}
end

return World
