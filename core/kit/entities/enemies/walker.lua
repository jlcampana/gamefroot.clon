-- IA "walker" (caminante): patrulla de un lado a otro por el suelo.
--
-- En los niveles del editor (con mapa de baldosas) tiene gravedad y se da la
-- vuelta al chocar con una pared o al llegar al borde del suelo. En los
-- niveles sin baldosas (escena side) va y viene entre min_x y max_x, a
-- `patrol` píxeles a cada lado de donde aparece. Los voladores (e.flies) no
-- usan la física.
-- opts: ground_y (apoya los pies en esa Y), min_x, max_x.

local class = require("core.class")
local Physics = require("core.physics")
local Enemy = require("core.kit.entities.enemies.base")

local Walker = class.new(Enemy)

Walker.stats = {
  hp = 2,
  points = 150,
  patrol = 120,
}

Walker.physics = {
  side = { speed = 70, gravity = 1200, max_fall = 600 },
}

function Walker.init(e, opts)
  Walker.super.init(e, opts)
  if opts.ground_y then
    e.y = opts.ground_y - e.h
  end
  e.min_x = opts.min_x or e.x - e.patrol
  e.max_x = opts.max_x or e.x + e.patrol
  e.vx = -e.speed
end

function Walker.pose(_e)
  return "walk"
end

function Walker.update(e, ctx, dt)
  if ctx.level and ctx.level.tilemap and not e.flies then
    -- Con terreno: misma física que el jugador.
    local dir = e.vx >= 0 and 1 or -1
    if Enemy.ledge_ahead(e, ctx, dir) then
      dir = -dir
    end
    e.vx = dir * e.speed
    Physics.step(e, ctx.level, dt, { gravity = e.gravity, max_fall = e.max_fall })
    if e.vx == 0 then        -- la física lo ha parado: hay una pared
      e.vx = -dir * e.speed
    end
    e.hit_timer = math.max(e.hit_timer - dt, 0)
  else
    Walker.super.update(e, ctx, dt)
    if e.x < e.min_x then
      e.x = e.min_x
      e.vx = e.speed
    elseif e.x > e.max_x then
      e.x = e.max_x
      e.vx = -e.speed
    end
  end
  e.facing = e.vx >= 0 and 1 or -1
end

return Walker
