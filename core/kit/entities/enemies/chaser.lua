-- IA "chaser" (perseguidor): va a por el jugador cuando lo ve, volando en
-- línea recta (sin gravedad), tanto en la vista desde arriba como en la
-- lateral. En los niveles con mapa, las paredes lo paran (Tilemap.move_top:
-- en "top" por los pies; en "side", con la caja entera porque vuela).
-- Stats: sight (radio de visión en píxeles); opts del nivel: sight (lo
-- sobrescribe para ese enemigo).

local class = require("core.class")
local Camera = require("core.camera")
local Enemy = require("core.kit.entities.enemies.base")
local Tilemap = require("core.tilemap")

local Chaser = class.new(Enemy)

Chaser.stats = {
  hp = 3,
  points = 300,
  sight = 280,
}

Chaser.physics = {
  side = { speed = 90 },
  top = { speed = 90 },
}

function Chaser.init(e, opts)
  Chaser.super.init(e, opts)
  e.sight = opts.sight or e.sight
  e.chasing = false
end

function Chaser.pose(e)
  return e.chasing and "chase" or "idle"
end

function Chaser.update(e, ctx, dt)
  local p = ctx.player
  local me = { x = e.x + e.w / 2, y = e.y + e.h / 2 }
  local target = { x = p.x + p.w / 2, y = p.y + p.h / 2 }

  e.chasing = util.vec_dist_sq(me, target) < e.sight * e.sight
  if e.chasing then
    local dir = util.vec_normalize({ x = target.x - me.x, y = target.y - me.y })
    e.vx, e.vy = dir.x * e.speed, dir.y * e.speed
    if e.vx ~= 0 then
      e.facing = e.vx > 0 and 1 or -1
    end
  else
    e.vx, e.vy = 0, 0
  end

  local tm = ctx.level.tilemap
  if tm then
    Tilemap.move_top(e, tm, dt, ctx.mode == "top" and e.w or e.h)
    e.hit_timer = math.max(e.hit_timer - dt, 0)
  else
    Chaser.super.update(e, ctx, dt)
    e.x = util.clamp(e.x, 0, ctx.level.world_w - e.w)
    e.y = util.clamp(e.y, 0, ctx.level.world_h - e.h)
  end
end

function Chaser.draw(e, cam)
  Chaser.super.draw(e, cam)
  -- Barra de vida encima.
  local x, y = Camera.sx(cam, e.x), Camera.sy(cam, e.y)
  gfx.rect_fill(x, y - 6, util.round(e.w * e.hp / e.max_hp), 3, gfx.COLOR_GREEN)
end

return Chaser
