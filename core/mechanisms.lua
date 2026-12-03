-- Mecanismos de los niveles: piezas con nombre y estado que los disparadores
-- (core/triggers.lua) cambian: puertas, pinchos, grupos de baldosas, botones
-- y puntos donde aparecen personajes. Ver docs/tecnica/disparadores.md.
--
-- Definiciones (en el JSON del nivel, "mechanisms"; coordenadas en baldosas):
--   { "id": "puerta_1", "type": "door", "tiles": [[40,8],[40,9]],
--     "state": "closed", "open": "slide_up" }          o "fade"
--   { "id": "puente_1", "type": "group", "state": "visible",
--     "tiles": [{"x": 10, "y": 9, "t": "wood"}, ...] }  baldosas como las del nivel
--   { "id": "pinchos_1", "type": "spikes", "x": 30, "y": 9, "length": 3,
--     "state": "hidden", "cycle": {"out": 1, "hidden": 2} }  (cycle: opcional)
--   { "id": "boton_1", "type": "button", "x": 20, "y": 9, "press": "both" }
--                                                      "step" | "shot" | "both"
--   { "id": "salida_1", "type": "spawner", "x": 50, "y": 9, "character": "caminante" }
--   { "id": "plataforma_1", "type": "platform", "x": 10, "y": 6, "w": 3,
--     "path": [[10, 6], [18, 6]], "speed": 60, "wait": 0.5,
--     "loop": "pingpong", "start": "always" }
--         loop: "pingpong" (ida y vuelta), "loop" (vuelve al primero),
--               "once" (se para en el último)
--         start: "always", "step" (al pisarla), "trigger" (con "start")
--         push: true = empuja a quien se le ponga delante y lo aplasta contra
--               una pared (sin él, solo se pisa desde arriba)
--   { "id": "bloque_1", "type": "falling", "x": 20, "y": 7, "w": 2,
--     "shake": 0.5, "respawn": 3 }   tiembla al pisarlo, cae y reaparece
--                                     (respawn = 0: no vuelve)
--
-- Las plataformas y los bloques que caen son SÓLIDOS QUE SE MUEVEN: no son
-- celdas del mapa sino cajas que la física recibe en level.solids
-- (Mechanisms.solids): se pisan desde arriba y llevan encima a quien esté
-- (core/physics.lua, Physics.carry). Una plataforma con "push" y un bloque
-- mientras cae, además, empujan y aplastan (Physics.push).
--
-- Estado (solo datos, en State): st[id] = { state, t (s en ese estado),
-- anim (0..1 de la animación en curso) }.
--
-- Operaciones (las acciones de los disparadores):
--   door    open, close, toggle         (cerrada = celdas sólidas)
--   group   show, hide, toggle          (visible = sus baldosas en el mapa)
--   spikes  extend, retract, toggle     (fuera = hacen daño)
--   button  press, release              (normalmente lo pulsa un jugador)
--   platform start, stop, toggle
--   falling drop                        (normalmente al pisarlo)
--
-- Las celdas de una puerta llevan `mech = id`: chocan como cualquier celda
-- sólida, pero no las dibuja el mapa sino Mechanisms.draw (para animarlas).

local Camera = require("core.camera")
local Tilemap = require("core.tilemap")

local Mechanisms = {}

Mechanisms.DOOR_TIME = 0.4     -- s que tarda una puerta en abrirse
Mechanisms.SPIKES_TIME = 0.12  -- s que tardan los pinchos en salir o entrar
Mechanisms.SPIKE_HEIGHT = 0.6  -- alto de los pinchos, en fracción de baldosa

local function door_cells(def, tm, closed)
  for _, c in ipairs(def.tiles or {}) do
    if closed then
      Tilemap.set(tm, c[1], c[2], { kind = "solid", mech = def.id })
    else
      Tilemap.clear(tm, c[1], c[2])
    end
  end
end

local function group_cells(def, tm, visible)
  for _, t in ipairs(def.tiles or {}) do
    if visible then
      Tilemap.set(tm, t.x, t.y, t)
    else
      Tilemap.clear(tm, t.x, t.y)
    end
  end
end

-- Definiciones por id.
function Mechanisms.index(defs)
  local by_id = {}
  for _, d in ipairs(defs or {}) do by_id[d.id] = d end
  return by_id
end

local INITIAL = { door = "closed", group = "visible", spikes = "hidden", button = "up", spawner = "idle",
                  falling = "idle" }

-- Grosor de una plataforma que se mueve: 10 px con baldosas de 32 (y en
-- proporción con otras: 30 con las de 96 de un juego de 1080p).
Mechanisms.PLATFORM_H = 10 / 32

local function platform_h(ts)
  return math.max(2, util.round(ts * Mechanisms.PLATFORM_H))
end
Mechanisms.FALL_GRAVITY = 900   -- px/s² de un bloque que cae
Mechanisms.FALL_TIME = 3        -- s cayendo antes de desaparecer

-- Estado inicial, y pone en el mapa las celdas de puertas cerradas y grupos
-- visibles.
function Mechanisms.init(defs, tm)
  local st = {}
  for _, d in ipairs(defs or {}) do
    local state = d.state or INITIAL[d.type] or "idle"
    if d.type == "platform" then
      state = d.state or ((d.start or "always") == "always" and "moving" or "stopped")
    end
    st[d.id] = { state = state, t = 0, anim = 1 }
    if d.type == "platform" or d.type == "falling" then
      local ts = tm.ts
      local p0 = d.path and d.path[1] or { d.x, d.y }
      local s = st[d.id]
      s.x, s.y = p0[1] * ts, p0[2] * ts
      s.prev_x, s.prev_y = s.x, s.y
      s.target, s.dir, s.wait = 2, 1, 0
      s.vy = 0
    end
    if d.type == "door" then
      door_cells(d, tm, state == "closed")
    elseif d.type == "group" then
      group_cells(d, tm, state == "visible")
    end
  end
  return st
end

-- Vuelve a poner en un mapa NUEVO las celdas según el estado actual. Con la
-- recarga en vivo (al guardar el nivel con el juego abierto) el mapa se lee
-- otra vez del JSON, pero el estado de los mecanismos sigue en State.
function Mechanisms.sync(defs, st, tm)
  for _, d in ipairs(defs or {}) do
    local s = st[d.id]
    if s and d.type == "door" then
      door_cells(d, tm, not (s.state == "open" and s.cleared))
    elseif s and d.type == "group" then
      group_cells(d, tm, s.state == "visible")
    end
  end
end

local OPS = {
  door = { open = "open", close = "closed" },
  group = { show = "visible", hide = "hidden" },
  spikes = { extend = "out", retract = "hidden" },
  button = { press = "down", release = "up" },
  platform = { start = "moving", stop = "stopped" },
  falling = { drop = "shaking" },
}
local TOGGLE = {
  door = { closed = "open", open = "closed" },
  group = { visible = "hidden", hidden = "visible" },
  spikes = { hidden = "out", out = "hidden" },
  button = { up = "down", down = "up" },
  platform = { moving = "stopped", stopped = "moving" },
}

-- Aplica una operación ("open", "toggle"...). Devuelve true si cambia algo.
function Mechanisms.apply(def, s, tm, op)
  local to = op == "toggle" and (TOGGLE[def.type] or {})[s.state] or (OPS[def.type] or {})[op]
  if not to or to == s.state then return false end
  s.state, s.t, s.anim = to, 0, 0
  if def.type == "door" and to == "closed" then
    door_cells(def, tm, true)    -- se cierra al momento (choca ya)
  elseif def.type == "group" then
    group_cells(def, tm, to == "visible")
  end
  return true
end

-- Caja en píxeles del mundo (para la cámara de "reveal", el modo debug...).
function Mechanisms.bounds(def, ts)
  if def.tiles and def.tiles[1] then
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, c in ipairs(def.tiles) do
      local x, y = c.x or c[1], c.y or c[2]
      x0, y0 = math.min(x0, x), math.min(y0, y)
      x1, y1 = math.max(x1, x), math.max(y1, y)
    end
    return { x = x0 * ts, y = y0 * ts, w = (x1 - x0 + 1) * ts, h = (y1 - y0 + 1) * ts }
  end
  return { x = (def.x or 0) * ts, y = (def.y or 0) * ts, w = (def.length or def.w or 1) * ts, h = ts }
end

-- Caja de una plataforma o un bloque que cae, en su posición actual (s).
function Mechanisms.solid_box(def, s, ts)
  local h = def.type == "platform" and platform_h(ts) or ts
  -- push: empuja y aplasta (Physics.push). Una plataforma, si lo dice su
  -- definición; un bloque, mientras cae.
  local push = def.push == true or (def.type == "falling" and s.state == "falling")
  return { id = def.id, x = s.x, y = s.y, w = (def.w or 1) * ts, h = h, prev_x = s.prev_x, prev_y = s.prev_y,
           push = push }
end

-- Sólidos que se mueven, para la física (level.solids): plataformas y
-- bloques que caen que no han desaparecido.
function Mechanisms.solids(defs, st, ts)
  local out = {}
  for _, d in ipairs(defs or {}) do
    local s = st[d.id]
    if (d.type == "platform" or (d.type == "falling" and s.state ~= "gone")) then
      table.insert(out, Mechanisms.solid_box(d, s, ts))
    end
  end
  return out
end

-- ¿Alguien está encima? (b.ground_solid = id, lo pone core/physics.lua.)
local function stepped_on(def, ctx)
  for _, list in ipairs({ ctx.players or {}, ctx.enemies or {} }) do
    for _, b in ipairs(list) do
      if b.ground_solid == def.id and not b.out then return true end
    end
  end
  return false
end

-- Avanza una plataforma por su camino.
local function move_platform(d, s, dt, ts)
  local path = d.path or { { d.x, d.y } }
  if s.state ~= "moving" or #path < 2 then return end
  if s.wait > 0 then
    s.wait = s.wait - dt
    return
  end
  local tp = path[s.target]
  local tx, ty = tp[1] * ts, tp[2] * ts
  local dx, dy = tx - s.x, ty - s.y
  local dist = math.sqrt(dx * dx + dy * dy)
  local step = (d.speed or 60) * dt
  if dist <= step then
    s.x, s.y = tx, ty
    s.wait = d.wait or 0
    local loop = d.loop or "pingpong"
    local nxt = s.target + s.dir
    if nxt > #path or nxt < 1 then
      if loop == "loop" then
        nxt = 1
      elseif loop == "once" then
        s.state = "stopped"
        return
      else
        s.dir = -s.dir
        nxt = s.target + s.dir
      end
    end
    s.target = nxt
  else
    s.x, s.y = s.x + dx / dist * step, s.y + dy / dist * step
  end
end

-- Un bloque que cae: quieto -> tiembla -> cae -> desaparece -> (vuelve).
local function update_falling(d, s, dt, ts, ctx)
  if s.state == "idle" and stepped_on(d, ctx) then
    s.state, s.t = "shaking", 0
  elseif s.state == "shaking" and s.t >= (d.shake or 0.5) then
    s.state, s.t, s.vy = "falling", 0, 0
  elseif s.state == "falling" then
    s.vy = s.vy + Mechanisms.FALL_GRAVITY * dt
    s.y = s.y + s.vy * dt
    if s.t >= Mechanisms.FALL_TIME then
      s.state, s.t = "gone", 0
    end
  elseif s.state == "gone" and (d.respawn or 3) > 0 and s.t >= (d.respawn or 3) then
    s.state, s.t = "idle", 0
    s.x, s.y = d.x * ts, d.y * ts
    s.prev_x, s.prev_y = s.x, s.y
  end
end

-- Caja que pisa un botón (la parte de abajo de su baldosa).
local function button_box(def, ts)
  return { x = def.x * ts + ts * 0.15, y = def.y * ts + ts * 0.7, w = ts * 0.7, h = ts * 0.3 }
end

-- Avanza animaciones, ciclos y sólidos que se mueven, y mira si alguien
-- pulsa un botón. ctx = { players = {...}, enemies = {...}, bullets = {...} }.
-- Se llama ANTES de mover a los personajes (los sólidos se mueven primero
-- y después Physics.carry lleva a los que están encima). Devuelve la lista de botones
-- que se han pulsado en este fotograma (ids).
function Mechanisms.update(defs, st, tm, dt, ctx)
  local pressed = {}
  for _, d in ipairs(defs or {}) do
    local s = st[d.id]
    s.t = s.t + dt
    if s.x then s.prev_x, s.prev_y = s.x, s.y end
    if d.type == "platform" then
      if s.state == "stopped" and (d.start or "always") == "step" and stepped_on(d, ctx) then
        s.state, s.t = "moving", 0
      end
      move_platform(d, s, dt, tm.ts)
    elseif d.type == "falling" then
      update_falling(d, s, dt, tm.ts, ctx)
    elseif d.type == "door" then
      s.anim = math.min(1, s.anim + dt / Mechanisms.DOOR_TIME)
      -- Al terminar de abrirse, deja de chocar.
      if s.state == "open" and s.anim >= 1 and not s.cleared then
        door_cells(d, tm, false)
        s.cleared = true
      elseif s.state == "closed" then
        s.cleared = false
      end
    elseif d.type == "spikes" then
      s.anim = math.min(1, s.anim + dt / Mechanisms.SPIKES_TIME)
      local cycle = d.cycle
      if cycle and s.t >= (cycle[s.state] or math.huge) then
        Mechanisms.apply(d, s, tm, "toggle")
      end
    elseif d.type == "button" and s.state == "up" then
      local box = button_box(d, tm.ts)
      local press = d.press or "both"
      local hit = false
      if press ~= "shot" then
        for _, p in ipairs(ctx.players or {}) do
          if not p.out and util.rect_overlap(box, { x = p.x, y = p.y + p.h - 4, w = p.w, h = 4 }) then
            hit = true
          end
        end
      end
      if press ~= "step" then
        for _, b in ipairs(ctx.bullets or {}) do
          if b.alive and b.from == "player" and util.circ_rect_overlap(b, box) then
            hit = true
            b.alive = false
          end
        end
      end
      if hit then
        Mechanisms.apply(d, s, tm, "press")
        table.insert(pressed, d.id)
      end
    else
      s.anim = 1
    end
  end
  return pressed
end

-- Cajas que hacen daño (pinchos fuera, aunque estén saliendo a medias).
function Mechanisms.hazards(defs, st, ts)
  local out = {}
  for _, d in ipairs(defs or {}) do
    local s = st[d.id]
    if d.type == "spikes" and s.state == "out" and s.anim >= 0.5 then
      local h = ts * Mechanisms.SPIKE_HEIGHT * s.anim
      table.insert(out, { x = d.x * ts + 2, y = (d.y + 1) * ts - h, w = (d.length or 1) * ts - 4, h = h, id = d.id })
    end
  end
  return out
end

-- --- Dibujo (primitivas: no ocupan sitio en sprites.png) --------------------

-- Los grosores del dibujo van en "u": 1 px con baldosas de 32, 3 con las de 96.
local function unit(ts)
  return math.max(1, util.round(ts / 32))
end

local function draw_door(d, s, cam, ts)
  local u = unit(ts)
  local b = Mechanisms.bounds(d, ts)
  -- Abierta: 1; cerrada: 0. La animación va de un estado al otro.
  local open = s.state == "open" and s.anim or (1 - s.anim)
  if open >= 1 then return end
  local x, y = Camera.sx(cam, b.x), Camera.sy(cam, b.y)
  if (d.open or "slide_up") == "fade" then
    local a = 1 - open
    gfx.rect_fill(x, y, b.w, b.h, gfx.COLOR_BROWN, a)
    gfx.rect(x, y, b.w, b.h, gfx.COLOR_DARK_GRAY, a)
    return
  end
  -- Se mete hacia arriba: se ve la parte de abajo, cada vez más corta.
  local h = math.max(1, util.round(b.h * (1 - open)))
  gfx.rect_fill(x, y, b.w, h, gfx.COLOR_BROWN)
  for px = x + 6 * u, x + b.w - 4 * u, 8 * u do
    gfx.rect_fill(px, y, u, h, gfx.COLOR_DARK_PURPLE)
  end
  gfx.rect_fill(x, y + h - 4 * u, b.w, 4 * u, gfx.COLOR_DARK_GRAY)
  gfx.rect(x, y, b.w, h, gfx.COLOR_BLACK)
end

local function draw_spikes(d, s, cam, ts)
  local u = unit(ts)
  local ext = s.state == "out" and s.anim or (1 - s.anim)
  local base = Camera.sy(cam, (d.y + 1) * ts)
  local x0 = Camera.sx(cam, d.x * ts)
  local n = (d.length or 1) * 2           -- dos pinchos por baldosa
  local w = ts / 2
  -- La base (siempre se ve: es la pista de que ahí hay una trampa).
  gfx.rect_fill(x0, base - 3 * u, (d.length or 1) * ts, 3 * u, gfx.COLOR_DARK_GRAY)
  if ext <= 0 then return end
  local h = ts * Mechanisms.SPIKE_HEIGHT * ext
  for i = 0, n - 1 do
    local x = x0 + i * w
    local b = base - 3 * u
    gfx.tri_fill(x + u, b, x + w / 2, b - h, x + w - u, b, gfx.COLOR_LIGHT_GRAY)
    gfx.line(x + w / 2, b - h, x + w - u, b, gfx.COLOR_DARK_GRAY)
  end
end

local function draw_button(d, s, cam, ts)
  local u = unit(ts)
  local x, y = Camera.sx(cam, d.x * ts), Camera.sy(cam, (d.y + 1) * ts)
  gfx.rect_fill(x + ts * 0.1, y - 4 * u, ts * 0.8, 4 * u, gfx.COLOR_DARK_GRAY)
  local cap = (s.state == "down" and 2 or 7) * u
  gfx.rect_fill(x + ts * 0.25, y - 4 * u - cap, ts * 0.5, cap, s.state == "down" and gfx.COLOR_GREEN or gfx.COLOR_RED)
end

local function draw_platform(d, s, cam, ts)
  local u = unit(ts)
  local h = platform_h(ts)
  local x, y = Camera.sx(cam, s.x), Camera.sy(cam, s.y)
  local w = (d.w or 1) * ts
  gfx.rect_fill(x, y, w, h, gfx.COLOR_BROWN)
  gfx.rect_fill(x, y, w, u, gfx.COLOR_ORANGE)
  for px = x + 8 * u, x + w - 4 * u, 16 * u do
    gfx.rect_fill(px, y + 4 * u, u, u, gfx.COLOR_DARK_PURPLE)
  end
  gfx.rect(x, y, w, h, gfx.COLOR_BLACK)
end

local function draw_falling(d, s, cam, ts)
  if s.state == "gone" then return end
  local u = unit(ts)
  local jitter = s.state == "shaking" and (util.flash(s.t, 30) and u or -u) or 0
  local x, y = Camera.sx(cam, s.x) + jitter, Camera.sy(cam, s.y)
  local w = (d.w or 1) * ts
  gfx.rect_fill(x, y, w, ts, gfx.COLOR_LIGHT_GRAY)
  for bx = x, x + w - 1, ts do
    gfx.rect(bx, y, ts, ts, gfx.COLOR_DARK_GRAY)
    gfx.line(bx + 4 * u, y + 4 * u, bx + ts - 5 * u, y + ts - 5 * u, gfx.COLOR_DARK_GRAY)
  end
end

function Mechanisms.draw(defs, st, cam, ts)
  for _, d in ipairs(defs or {}) do
    local s = st[d.id]
    if d.type == "platform" then
      draw_platform(d, s, cam, ts)
    elseif d.type == "falling" then
      draw_falling(d, s, cam, ts)
    elseif Camera.is_visible(cam, Mechanisms.bounds(d, ts), ts) then
      if d.type == "door" then
        draw_door(d, s, cam, ts)
      elseif d.type == "spikes" then
        draw_spikes(d, s, cam, ts)
      elseif d.type == "button" then
        draw_button(d, s, cam, ts)
      end
    end
  end
end

return Mechanisms
