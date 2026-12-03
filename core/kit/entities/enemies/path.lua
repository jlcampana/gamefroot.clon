-- IA "path" (trayectoria; matamarcianos): vuela por una trayectoria en
-- coordenadas de PANTALLA (core/paths.lua), así que cruza la pantalla igual
-- aunque el fondo avance. Al acabar la trayectoria (`after`):
--   leave  sigue recto en la última dirección y, al salir de la pantalla,
--          desaparece (sin dar puntos)
--   dive   se lanza en línea recta hacia donde está el jugador
--   stay   se queda en el último punto (un jefe pequeño)
-- Dispara con su patrón (stats shot_*: Enemy.shoot).
--
-- Opciones (de la oleada, core/waves.lua): path (nombre o puntos), lane,
-- after. Puesto a mano en el nivel (sin oleada), espera quieto hasta que
-- aparece en pantalla y empieza la trayectoria desde ahí.

local class = require("core.class")
local Camera = require("core.camera")
local Enemy = require("core.kit.entities.enemies.base")
local Paths = require("core.paths")

local PathEnemy = class.new(Enemy)

PathEnemy.stats = {
  hp = 1,
  points = 100,
  after = "leave",
}

PathEnemy.physics = {
  autoscroll = { speed = 160 },
}

function PathEnemy.init(e, opts)
  PathEnemy.super.init(e, opts)
  e.path = opts.path or "straight"
  e.lane = opts.lane or 0.5
  e.after = opts.after or e.after
  e.dist = 0
  e.pts = nil       -- puntos en pantalla (se calculan al empezar)
  e.seen = false    -- ya ha estado en pantalla
  e.from_wave = opts.from_wave == true
end

function PathEnemy.pose(e)
  return e.dir_x and e.dir_x < -0.3 and "left" or (e.dir_x and e.dir_x > 0.3 and "right" or "idle")
end

-- Empieza la trayectoria: la de la oleada tal cual; la de un enemigo puesto
-- a mano, movida para que empiece donde está.
local function begin(e, cam)
  local sw, sh = usagi.GAME_W, usagi.GAME_H
  e.pts = Paths.points(e.path, cam.scroll_dir, sw, sh, e.lane)
  if not e.from_wave then
    local sx, sy = e.x + e.w / 2 - cam.x, e.y + e.h / 2 - cam.y
    local ox, oy = sx - e.pts[1].x, sy - e.pts[1].y
    for _, pt in ipairs(e.pts) do pt.x, pt.y = pt.x + ox, pt.y + oy end
  end
end

function PathEnemy.update(e, ctx, dt)
  local cam = ctx.cam
  e.hit_timer = math.max(e.hit_timer - dt, 0)
  if not cam then return end
  if not e.pts then
    if not e.from_wave and not Camera.is_visible(cam, e) then return end
    begin(e, cam)
  end

  local cx, cy
  if e.free then
    -- Fuera de la trayectoria: recto en (free_x, free_y), en pantalla.
    e.sx, e.sy = e.sx + e.free_x * e.speed * dt, e.sy + e.free_y * e.speed * dt
    cx, cy = e.sx, e.sy
  else
    e.dist = e.dist + e.speed * dt
    local x, y, dx, dy, done = Paths.at(e.pts, e.dist)
    cx, cy, e.dir_x = x, y, dx
    e.sx, e.sy = x, y
    if done then
      if e.after == "dive" and ctx.player then
        local p = ctx.player
        local d = util.vec_normalize({ x = p.x + p.w / 2 - (cam.x + x), y = p.y + p.h / 2 - (cam.y + y) })
        e.free, e.free_x, e.free_y = true, d.x, d.y
      elseif e.after ~= "stay" then
        e.free, e.free_x, e.free_y = true, dx, dy
      end
    end
  end
  e.x, e.y = cam.x + cx - e.w / 2, cam.y + cy - e.h / 2
  if e.dir_x and e.dir_x ~= 0 then e.facing = e.dir_x > 0 and 1 or -1 end

  -- Se va: estuvo en pantalla y ya no.
  local visible = Camera.is_visible(cam, e)
  if visible then
    e.seen = true
  elseif e.seen then
    e.alive = false
    e.escaped = true
  end
  Enemy.shoot(e, ctx, dt)
end

return PathEnemy
