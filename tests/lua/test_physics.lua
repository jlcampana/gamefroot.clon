-- core/physics.lua con plataformas de rectángulos (escenas sin mapa).

local Physics = require("core.physics")

local DT = 1 / 60

local function level(platforms)
  return { world_w = 1000, world_h = 400, platforms = platforms }
end

test("physics: cae y aterriza justo encima del suelo", function()
  local lv = level({ { x = 0, y = 300, w = 1000, h = 20 } })
  local b = { x = 100, y = 100, w = 20, h = 40, vx = 0, vy = 0, on_ground = false }
  local landed_at
  for i = 1, 200 do
    if Physics.step(b, lv, DT) then landed_at = i end
  end
  expect(landed_at, "no llegó a aterrizar")
  expect(b.on_ground, "no está en el suelo")
  near(b.y + b.h, 300, 0.001, "pies sobre el suelo")
end)

test("physics: la plataforma se atraviesa desde abajo", function()
  local lv = level({ { x = 0, y = 380, w = 1000, h = 20 }, { x = 50, y = 250, w = 200, h = 10 } })
  local b = { x = 100, y = 340, w = 20, h = 40, vx = 0, vy = -700, on_ground = false }
  local min_y = b.y
  for _ = 1, 120 do
    Physics.step(b, lv, DT)
    min_y = math.min(min_y, b.y)
  end
  expect(min_y + b.h < 250, "no subió por encima de la plataforma")
  near(b.y + b.h, 250, 0.001, "acaba de pie sobre la plataforma")
end)

test("physics: velocidad terminal", function()
  local lv = level({})
  local b = { x = 0, y = -5000, w = 10, h = 10, vx = 0, vy = 0, on_ground = false }
  for _ = 1, 600 do Physics.step(b, lv, DT, { gravity = 1200, max_fall = 600 }) end
  near(b.vy, 600, 0.001, "vy limitada a max_fall")
end)
