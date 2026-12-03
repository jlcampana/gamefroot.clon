---@diagnostic disable: undefined-field
-- (El deslizamiento en curso es una tabla de datos: el aviso no aplica aquí.)
-- core/camera.lua, modo "screens" (por pantallas, como Zelda).

local Camera = require("core.camera")

local DT = 1 / 60

local function body(x, y)
  return { x = x, y = y, w = 20, h = 40 }
end

test("camera screens: en qué pantalla está un punto", function()
  local c, r = Camera.screen_of(700, 400)
  expect(c == 1 and r == 1, "640x360: (700, 400) está en la pantalla (1, 1)")
  c, r = Camera.screen_of(0, 359)
  expect(c == 0 and r == 0, "(0, 359) en la (0, 0)")
end)

test("camera screens: quieta en la pantalla y se desliza al cruzar el borde", function()
  local cam = Camera.new({ mode = "screens", world_w = 1920, world_h = 720, slide_time = 0.5 })
  local p = body(100, 100)
  Camera.snap(cam, p)
  expect(cam.x == 0 and cam.y == 0 and not Camera.sliding(cam), "empieza en la primera pantalla")
  p.x = 600
  Camera.follow(cam, p, DT)
  expect(cam.x == 0 and not Camera.sliding(cam), "sin cruzar el borde no se mueve")
  p.x = 650
  Camera.follow(cam, p, DT)
  expect(Camera.sliding(cam), "al cruzar empieza a deslizarse")
  for _ = 1, 14 do Camera.follow(cam, p, DT) end
  expect(cam.x > 0 and cam.x < 640 and Camera.sliding(cam), "a mitad del deslizamiento")
  for _ = 1, 30 do Camera.follow(cam, p, DT) end
  expect(cam.x == 640 and not Camera.sliding(cam), "termina exactamente en la pantalla nueva")
  p.y = 400
  Camera.follow(cam, p, DT)
  expect(Camera.sliding(cam) and cam.slide.to_y == 360, "también en vertical")
end)

test("camera screens: la última pantalla se ajusta al borde del mundo", function()
  local cam = Camera.new({ mode = "screens", world_w = 1000, world_h = 360 })
  Camera.snap(cam, body(900, 100))
  expect(cam.x == 1000 - 640, "el mundo mide 1000: la segunda pantalla empieza en 360")
end)
