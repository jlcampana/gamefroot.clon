-- Disparadores: "cuando pase X, haz Y". Evalúa las condiciones en cada
-- fotograma y ejecuta las acciones con su retardo. Ver docs/tecnica/disparadores.md.
--
-- Definiciones (en el JSON del nivel, "triggers"; zonas en baldosas):
--   { "id": "t1", "when": "player_enters", "zone": [28, 6, 2, 4],
--     "once": true, "enabled": true,
--     "do": [ {"action": "extend", "target": "pinchos_1", "delay": 0.3},
--             {"action": "sfx", "name": "trap"} ] }
--
-- Condiciones ("when"):
--   start          al empezar el nivel
--   player_enters  un jugador entra en la zona (cuenta al entrar, no
--                  mientras está dentro)
--   button         se pulsa el botón "button" (un mecanismo)
--   enemies_dead   no queda ningún enemigo vivo (en la zona, si tiene; si
--                  no, en todo el nivel). Solo cuenta si había alguno.
--   timer          pasan "seconds" segundos desde que el disparador está activo
--   alarm          la alarma de sigilo entra en la fase "phase" (por defecto
--                  "alert"): para refuerzos, música... (core/stealth.lua)
--   scroll         en un autoscroll, la cámara ha recorrido "distance" px
--                  (el jefe, cambiar la música, frenar...)
--
-- Opciones: "once" (por defecto true: salta una sola vez), "enabled" (por
-- defecto true; si es false, otro disparador lo activa con "enable") y
-- "requires": "key_card1" (solo si se tiene esa habilidad o ese objeto:
-- world.has(nombre)).
--
-- Acciones: cada una lleva "action" y, opcional, "delay" (segundos desde
-- que salta el disparador). Este módulo hace "enable" y "disable" (target =
-- otro disparador); las demás las ejecuta quien lo usa, con la función
-- run(action) que le pasa a Triggers.update (la escena: mecanismos, spawn,
-- sfx, reveal...).
--
-- Estado (solo datos, en State): { time, fired = {id = true},
-- enabled = {id = bool}, since = {id = s}, inside = {id = bool},
-- seen = {id = bool}, queue = { {at, action}, ... } }.

local Triggers = {}

function Triggers.init(defs)
  local st = { time = 0, fired = {}, enabled = {}, since = {}, inside = {}, seen = {}, queue = {}, started = false }
  for _, d in ipairs(defs or {}) do
    st.enabled[d.id] = d.enabled ~= false
    st.since[d.id] = 0
  end
  return st
end

-- Zona en píxeles: [x, y, w, h] en baldosas -> { x, y, w, h }.
function Triggers.zone_rect(d, ts)
  local z = d.zone
  if not z then return nil end
  return { x = z[1] * ts, y = z[2] * ts, w = z[3] * ts, h = z[4] * ts }
end

local function center_in(e, r)
  local cx, cy = e.x + e.w / 2, e.y + e.h / 2
  return cx >= r.x and cx < r.x + r.w and cy >= r.y and cy < r.y + r.h
end

-- ¿Se cumple la condición ahora? world = { players, enemies, pressed = {id = true}, ts,
-- alarm (fase de la alarma), has(nombre), travel (px recorridos por la cámara) }.
local function condition(d, st, world)
  local when = d.when or "player_enters"
  if when == "start" then
    return true
  elseif when == "player_enters" then
    local zone = Triggers.zone_rect(d, world.ts)
    local inside = false
    if zone then
      for _, p in ipairs(world.players or {}) do
        if not p.out and util.rect_overlap(p, zone) then inside = true end
      end
    end
    local entered = inside and not st.inside[d.id]
    st.inside[d.id] = inside
    return entered
  elseif when == "button" then
    return world.pressed[d.button] == true
  elseif when == "enemies_dead" then
    local zone = Triggers.zone_rect(d, world.ts)
    local alive = 0
    for _, e in ipairs(world.enemies or {}) do
      if e.alive and (not zone or center_in(e, zone)) then alive = alive + 1 end
    end
    if alive > 0 then st.seen[d.id] = true end
    return st.seen[d.id] == true and alive == 0
  elseif when == "timer" then
    return st.since[d.id] >= (d.seconds or 0)
  elseif when == "scroll" then
    return (world.travel or 0) >= (d.distance or 0)
  elseif when == "alarm" then
    local now = world.alarm == (d.phase or "alert")
    local entered = now and not st.inside[d.id]
    st.inside[d.id] = now
    return entered
  end
  return false
end

local function fire(d, st)
  st.fired[d.id] = true
  for _, a in ipairs(d["do"] or {}) do
    table.insert(st.queue, { at = st.time + (a.delay or 0), action = a })
  end
  -- Orden estable: por tiempo y, a igual tiempo, por orden de llegada.
  for i, q in ipairs(st.queue) do q.n = q.n or i end
  table.sort(st.queue, function(a, b)
    if a.at ~= b.at then return a.at < b.at end
    return a.n < b.n
  end)
  for _, q in ipairs(st.queue) do q.n = nil end
end

-- Avanza un fotograma. run(action) ejecuta cada acción que no sea
-- enable/disable. Devuelve la lista de ids que han saltado (para el debug
-- y las pruebas).
function Triggers.update(defs, st, dt, world, run)
  st.time = st.time + dt
  local fired_now = {}
  for _, d in ipairs(defs or {}) do
    if st.enabled[d.id] then
      st.since[d.id] = st.since[d.id] + dt
      local can = not (d.once ~= false and st.fired[d.id])
      local allowed = not d.requires or (world.has and world.has(d.requires))
      if (d.when ~= "start" or not st.started) and condition(d, st, world) and can and allowed then
        fire(d, st)
        table.insert(fired_now, d.id)
        if (d.when or "") == "timer" then st.since[d.id] = 0 end
      end
    end
  end
  st.started = true

  -- Acciones cuyo momento ha llegado, en orden.
  while st.queue[1] and st.queue[1].at <= st.time do
    local a = table.remove(st.queue, 1).action
    if a.action == "enable" or a.action == "disable" then
      st.enabled[a.target] = a.action == "enable"
      st.since[a.target] = 0
    else
      run(a)
    end
  end
  return fired_now
end

return Triggers
