-- IA "turret" (torreta; matamarcianos, pero vale en cualquier vista): fija
-- al fondo (se desplaza con él), gira hacia el jugador y dispara con su
-- patrón (stats shot_*: Enemy.shoot) mientras se ve en pantalla. En un
-- autoscroll, cuando el fondo se la lleva fuera de la pantalla, desaparece.

local class = require("core.class")
local Camera = require("core.camera")
local Enemy = require("core.kit.entities.enemies.base")

local Turret = class.new(Enemy)

Turret.stats = {
  hp = 4,
  points = 300,
  shot_rate = 1.4,
  shot_pattern = "aimed",
}

Turret.physics = {
  side = { speed = 0 },
  top = { speed = 0 },
  autoscroll = { speed = 0 },
}

function Turret.init(e, opts)
  Turret.super.init(e, opts)
  e.aim_x, e.aim_y = 0, 1
  e.seen = false
end

function Turret.pose(_e)
  return "idle"
end

function Turret.update(e, ctx, dt)
  e.hit_timer = math.max(e.hit_timer - dt, 0)
  local p = ctx.player
  if p then
    local d = util.vec_normalize({ x = p.x + p.w / 2 - (e.x + e.w / 2), y = p.y + p.h / 2 - (e.y + e.h / 2) })
    if d.x ~= 0 or d.y ~= 0 then e.aim_x, e.aim_y = d.x, d.y end
    if d.x ~= 0 then e.facing = d.x > 0 and 1 or -1 end
  end
  if ctx.cam and ctx.cam.mode == "autoscroll" then
    if Camera.is_visible(ctx.cam, e) then
      e.seen = true
    elseif e.seen then
      e.alive = false
      e.escaped = true
      return
    end
  end
  Enemy.shoot(e, ctx, dt)
end

-- Con sprite, el del personaje; sin él, una caja con el cañón apuntando.
function Turret.draw(e, cam)
  Turret.super.draw(e, cam)
  local cx, cy = Camera.sx(cam, e.x + e.w / 2), Camera.sy(cam, e.y + e.h / 2)
  local len = math.min(e.w, e.h) * 0.7
  gfx.line_ex(cx, cy, cx + e.aim_x * len, cy + e.aim_y * len, 4, gfx.COLOR_DARK_GRAY)
end

return Turret
