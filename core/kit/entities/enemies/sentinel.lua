-- IA "sentinel" (centinela, estilo Metal Gear), para la vista desde arriba.
-- Ver docs/tecnica/sigilo.md.
--
--   patrol       recorre su ruta (opts.route del nivel: puntos en baldosas),
--                esperando `wait` s en cada punto y mirando a su alrededor.
--                Sin ruta, se queda quieto mirando hacia opts.dir ("up",
--                "down", "left", "right"; por defecto, a la izquierda)
--   investigate  ha oído un ruido (un disparo): va a mirar y vuelve
--   alarma       la alarma es del NIVEL (ctx.alarm, core/stealth.lua):
--                  alert    todos van a por ti (a donde te vieron por
--                           última vez, o a ti si te ven), más deprisa
--                  evasion  te buscan donde te vieron y miran alrededor
--
-- Ve con un cono (sight = distancia, fov = apertura en grados) hacia donde
-- mira; las paredes cortan la vista y no ve al que está escondido
-- (p.hidden, lo pone la escena con Stealth.hidden).
-- Stats: sight, fov, hearing (1 = oye los disparos, 0 = sordo), pathfind
-- (1 = si una pared le tapa el camino, la rodea: core/pathfind.lua).
-- Física "top": speed (patrulla), alert_speed (en alerta).

local class = require("core.class")
local Config = require("core.config")
local Text = require("core.text")
local Camera = require("core.camera")
local Anim = require("core.anim")
local Stealth = require("core.stealth")
local Tilemap = require("core.tilemap")
local Pathfind = require("core.pathfind")
local Enemy = require("core.kit.entities.enemies.base")

-- "!" y "?" encima de la cabeza: grandes y centrados.
local BIG = { size = "big", align = "center" }

local Sentinel = class.new(Enemy)

Sentinel.stats = {
  hp = 3,
  points = 500,
  damage = 1,
  sight = 260,
  fov = 70,
  hearing = 1,
  pathfind = 1,   -- 1 = rodea las paredes (core/pathfind.lua); 0 = va en línea recta
}

Sentinel.physics = {
  top = { speed = 60, alert_speed = 150 },
}

local LOOK_SPEED = 1.6   -- rad/s al mirar alrededor
local REACH = 6          -- px: "he llegado al punto"
local REPATH = 0.5       -- s: cada cuánto recalcula el camino
local MIN_REPATH = 0.2   -- s: como poco entre dos búsquedas, aunque el objetivo se mueva

function Sentinel.init(e, opts)
  Sentinel.super.init(e, opts)
  local ts = opts.tile_size or 32
  -- Ruta en píxeles (centro de la caja en cada punto). Sin ruta: se queda
  -- en su sitio mirando a su alrededor.
  e.route = {}
  for _, pnt in ipairs(opts.route or {}) do
    table.insert(e.route, { x = (pnt[1] + 0.5) * ts, y = (pnt[2] + 0.5) * ts })
  end
  if #e.route == 0 then
    table.insert(e.route, { x = e.x + e.w / 2, y = e.y + e.h / 2 })
  end
  e.route_i = 1
  e.wait = opts.wait or 1
  e.wait_t = 0
  local DIRS = { up = { x = 0, y = -1 }, down = { x = 0, y = 1 }, left = { x = -1, y = 0 }, right = { x = 1, y = 0 } }
  e.dir = DIRS[opts.dir or ""] or { x = e.facing, y = 0 }
  e.home_dir = { x = e.dir.x, y = e.dir.y }
  e.state = "patrol"
  e.goal = nil
  e.look_t = 0
  e.sees = false
end

function Sentinel.pose(e)
  if e.state == "alert" then return "alert" end
  return (e.vx ~= 0 or e.vy ~= 0) and "walk" or "idle"
end

local function center(e)
  return e.x + e.w / 2, e.y + e.h / 2
end

-- Los pies: en la vista desde arriba es lo que choca (Tilemap.move_top),
-- así que el camino se busca y se sigue desde ahí.
local function feet(e)
  return e.x + e.w / 2, e.y + e.h - e.w / 2
end

-- Hacia dónde ir para llegar a (tx, ty): recto si no hay pared en medio;
-- si la hay, el siguiente punto de un camino que la rodea (core/pathfind.lua,
-- guardado en e.path y recalculado cada REPATH s o si el objetivo se mueve,
-- pero no más de una vez cada MIN_REPATH s). Si no hay camino, tampoco se
-- vuelve a buscar hasta pasado REPATH: antes se buscaba en cada fotograma y,
-- con varios centinelas, el juego iba a tirones.
local function next_point(e, tm, tx, ty, dt)
  local fx, fy = feet(e)
  if not tm or (e.pathfind or 1) == 0 or Tilemap.ray(tm, fx, fy, tx, ty) then
    e.path = nil
    return tx, ty
  end
  e.path_t = (e.path_t or 0) - dt
  local moved = not e.path_goal or math.abs(e.path_goal.x - tx) > tm.ts or math.abs(e.path_goal.y - ty) > tm.ts
  if e.path_t <= 0 or (moved and e.path_t <= REPATH - MIN_REPATH) then
    e.path = Pathfind.find(tm, fx, fy, tx, ty, e.w + 2)
    e.path_t, e.path_goal = REPATH, { x = tx, y = ty }
  end
  if not e.path or #e.path == 0 then return tx, ty end
  local wp = e.path[1]
  if #e.path > 1 and math.abs(wp.x - fx) <= REACH and math.abs(wp.y - fy) <= REACH then
    table.remove(e.path, 1)
    wp = e.path[1]
  end
  return wp.x, wp.y
end

-- Anda hacia (tx, ty) a `speed`, rodeando las paredes. Devuelve true al llegar.
local function walk_to(e, ctx, tx, ty, speed, dt)
  local cx, cy = center(e)
  if math.abs(tx - cx) <= REACH and math.abs(ty - cy) <= REACH then
    e.vx, e.vy, e.path = 0, 0, nil
    return true
  end
  local tm = ctx.level.tilemap
  local wx, wy = next_point(e, tm, tx, ty, dt)
  -- Se mueven los pies hacia el punto (o el centro, sin camino).
  local ox, oy = cx, cy
  if e.path then ox, oy = feet(e) end
  local dx, dy = wx - ox, wy - oy
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 0.001 then
    e.vx, e.vy = 0, 0
    return false
  end
  e.vx, e.vy = dx / d * speed, dy / d * speed
  e.dir = { x = dx / d, y = dy / d }
  if e.vx ~= 0 then e.facing = e.vx > 0 and 1 or -1 end
  if tm then
    Tilemap.move_top(e, tm, dt, e.w)
  else
    e.x, e.y = e.x + e.vx * dt, e.y + e.vy * dt
  end
  return false
end

-- Mira a su alrededor (gira el cono despacio).
local function look_around(e, dt)
  e.vx, e.vy = 0, 0
  local a = math.atan(e.dir.y, e.dir.x) + LOOK_SPEED * dt
  e.dir = { x = math.cos(a), y = math.sin(a) }
end

function Sentinel.update(e, ctx, dt)
  e.hit_timer = math.max(e.hit_timer - dt, 0)
  local p = ctx.player
  local alarm = ctx.alarm or Stealth.new_alarm()
  local cx, cy = center(e)

  -- Percibir: ver (cono + paredes + escondido) y oír.
  e.sees = p ~= nil and Stealth.can_see(ctx.level.tilemap, { x = cx, y = cy }, e.dir, e.sight, e.fov, p, p.hidden)
  if e.sees then
    Stealth.raise(alarm, p.x + p.w / 2, p.y + p.h / 2)
  end
  if alarm.phase == "normal" and (e.hearing or 1) > 0 then
    for _, n in ipairs(ctx.noises or {}) do
      if Stealth.hears(cx, cy, n.x, n.y, n.r) then
        e.state, e.goal, e.look_t = "investigate", { x = n.x, y = n.y }, 3
      end
    end
  end

  -- Decidir y actuar.
  if alarm.phase == "alert" then
    e.state = "alert"
    local t = e.sees and { x = p.x + p.w / 2, y = p.y + p.h / 2 } or alarm.last_seen
    if t and walk_to(e, ctx, t.x, t.y, e.alert_speed or 150, dt) then look_around(e, dt) end
  elseif alarm.phase == "evasion" then
    e.state = "evasion"
    local t = alarm.last_seen
    if not t or walk_to(e, ctx, t.x, t.y, e.speed * 1.3, dt) then look_around(e, dt) end
  elseif e.state == "investigate" then
    if walk_to(e, ctx, e.goal.x, e.goal.y, e.speed * 1.3, dt) then
      look_around(e, dt)
      e.look_t = e.look_t - dt
      if e.look_t <= 0 then e.state = "patrol" end
    end
  else
    e.state = "patrol"
    local pt = e.route[e.route_i]
    if #e.route == 1 then
      -- Guardia fijo: vuelve a su sitio y mira hacia donde le toca.
      if walk_to(e, ctx, pt.x, pt.y, e.speed, dt) then e.dir = { x = e.home_dir.x, y = e.home_dir.y } end
    elseif e.wait_t > 0 then
      e.wait_t = e.wait_t - dt
      look_around(e, dt)
      if e.wait_t <= 0 then e.route_i = e.route_i % #e.route + 1 end
    elseif walk_to(e, ctx, pt.x, pt.y, e.speed, dt) then
      e.wait_t = #e.route > 1 and e.wait or math.huge
    end
  end
end

-- Para el modo debug: el cono de visión.
function Sentinel.vision(e, _player)
  local cx, cy = center(e)
  return { type = "cone", x = cx, y = cy, dir = e.dir, r = e.sight, fov = e.fov, active = e.sees }
end

function Sentinel.draw(e, cam)
  Sentinel.super.draw(e, cam)
  -- El "!" o el "?" encima de la cabeza: encima del DIBUJO (en la vista desde
  -- arriba la caja solo cubre los pies) y tan arriba como alta sea la letra
  -- (con la fuente y la escala del juego; a 1080p, un número fijo lo dejaba
  -- encima del cuerpo).
  local x = Camera.sx(cam, e.x + e.w / 2)
  local top = Anim.top(e.anim, Camera.sy(cam, e.y), e.h)
  local y = top - Text.line_height(BIG) - Config.px(2)
  if e.state == "alert" then
    Text.draw("!", x, y, gfx.COLOR_RED, BIG)
  elseif e.state == "evasion" or e.state == "investigate" then
    Text.draw("?", x, y, gfx.COLOR_YELLOW, BIG)
  end
end

-- Sin sprite: la caja y un "ojo" hacia donde mira (en 8 direcciones).
function Sentinel.draw_box(e, x, y)
  local color = e.hit_timer > 0 and gfx.COLOR_WHITE or e.color
  gfx.rect_fill(x, y, e.w, e.h, color)
  local ex = x + e.w / 2 + e.dir.x * (e.w / 2 - 6) - 4
  local ey = y + e.h / 2 + e.dir.y * (e.h / 2 - 6) - 4
  gfx.rect_fill(ex, ey, 8, 8, gfx.COLOR_YELLOW)
end

return Sentinel
