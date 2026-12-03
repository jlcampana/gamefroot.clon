-- Proyectiles. Datos planos en una lista (State.<escena>.bullets).

local Camera = require("core.camera")
local Config = require("core.config")

local Bullet = {}

local SPEED = 440
local LIFETIME = 1.2

-- dir_x, dir_y: dirección (se normaliza). from: "player" | "enemy".
-- speed y damage: los del personaje que dispara (por defecto 440 y 1).
-- owner: slot del jugador que la dispara (para los puntos y el fuego amigo).
-- life: s que dura (por defecto 1.2; en un autoscroll, más, y se borra al
-- salir de la pantalla); r: radio (por defecto 4, por la escala del juego:
-- Config.px).
function Bullet.new(x, y, dir_x, dir_y, from, speed, damage, owner, life, r)
  local d = util.vec_normalize({ x = dir_x, y = dir_y })
  speed = speed or SPEED
  return {
    x = x, y = y, r = r or Config.px(4),
    vx = d.x * speed, vy = d.y * speed,
    life = life or LIFETIME,
    from = from or "player",
    damage = damage or 1,
    owner = owner,
    alive = true,
  }
end

function Bullet.update(b, dt)
  b.x = b.x + b.vx * dt
  b.y = b.y + b.vy * dt
  b.life = b.life - dt
  if b.life <= 0 then
    b.alive = false
  end
end

function Bullet.draw(b, cam)
  local color = b.from == "player" and gfx.COLOR_YELLOW or gfx.COLOR_ORANGE
  gfx.circ_fill(Camera.sx(cam, b.x), Camera.sy(cam, b.y), b.r, color)
end

return Bullet
