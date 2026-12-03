---@diagnostic disable: undefined-field
-- Matamarcianos: core/camera.lua (modo "autoscroll"), core/patterns.lua,
-- core/paths.lua y core/waves.lua.

local Camera = require("core.camera")
local Patterns = require("core.patterns")
local Paths = require("core.paths")
local Waves = require("core.waves")

local DT = 1 / 60

local function body(x, y)
  return { x = x, y = y, w = 20, h = 20 }
end

test("autoscroll: hacia arriba empieza abajo del todo y avanza a su velocidad", function()
  local cam = Camera.new({ mode = "autoscroll", scroll_dir = "up", scroll_speed = 60, world_w = 640, world_h = 3600 })
  Camera.snap(cam, body(300, 3400))
  expect(cam.y == 3600 - 360 and cam.travel == 0, "abajo del todo")
  for _ = 1, 60 do Camera.follow(cam, body(300, 3400), DT) end
  near(cam.travel, 60, 0.01, "60 px en 1 s")
  near(cam.y, 3240 - 60, 0.01, "y ha subido 60 px")
  expect(not Camera.scroll_done(cam), "no ha llegado al final")
end)

test("autoscroll: se para al final del mundo", function()
  local cam = Camera.new({ mode = "autoscroll", scroll_dir = "right", scroll_speed = 600, world_w = 1280, world_h = 360 })
  Camera.snap(cam, body(10, 100))
  expect(cam.x == 0, "hacia la derecha empieza a la izquierda")
  for _ = 1, 120 do Camera.follow(cam, body(10, 100), DT) end
  expect(cam.x == 640 and Camera.scroll_done(cam), "se para en el borde")
  near(cam.travel, 640, 0.01, "no cuenta más de lo que recorre")
end)

test("autoscroll: velocidad 0 la para (un jefe), y el otro eje sigue al jugador", function()
  local cam = Camera.new({ mode = "autoscroll", scroll_dir = "up", scroll_speed = 0, world_w = 1280, world_h = 3600 })
  Camera.snap(cam, body(300, 3400))
  expect(cam.x == 0, "centrada en el jugador (sin salirse por la izquierda)")
  local y0 = cam.y
  for _ = 1, 120 do Camera.follow(cam, body(1100, 3400), DT) end
  expect(cam.y == y0, "parada")
  expect(cam.x > 400, "en horizontal sigue al jugador")
end)

test("autoscroll: keep_inside empuja al cuerpo dentro de la pantalla", function()
  local cam = Camera.new({ mode = "autoscroll", world_w = 640, world_h = 3600 })
  cam.x, cam.y = 0, 1000
  local b = body(-30, 1400)
  local dx, dy = Camera.keep_inside(cam, b)
  expect(b.x == 0 and b.y == 1360 - 20, "dentro")
  expect(dx == 30 and dy == -60, "devuelve cuánto lo ha movido")
end)

test("patterns: apuntado, abanico, anillo y espiral", function()
  local d = Patterns.directions({ pattern = "aimed" }, 0, 0, { x = 10, y = 0 }, 0)
  expect(#d == 1, "una bala")
  near(d[1].x, 1, 1e-6, "hacia el objetivo")
  d = Patterns.directions({ pattern = "aimed", count = 3, spread = 90 }, 0, 0, { x = 0, y = 5 }, 0)
  near(Patterns.angle_of(d[1].x, d[1].y), 45, 1e-4, "la primera, a -45° del objetivo (abajo)")
  near(Patterns.angle_of(d[2].x, d[2].y), 90, 1e-4, "la del medio, al objetivo")
  d = Patterns.directions({ pattern = "fan", count = 5, spread = 60, angle = 270 }, 0, 0, { x = 99, y = 0 }, 0)
  near(Patterns.angle_of(d[3].x, d[3].y), -90, 1e-4, "abanico hacia arriba aunque el objetivo esté a la derecha")
  d = Patterns.directions({ pattern = "ring", count = 4, angle = 0 }, 0, 0, nil, 0)
  expect(#d == 4, "anillo de 4")
  near(d[2].y, 1, 1e-6, "la segunda, abajo")
  local a = Patterns.directions({ pattern = "spiral", count = 1, angle = 0, spin = 90 }, 0, 0, nil, 1)
  near(a[1].y, 1, 1e-6, "la espiral ha girado 90° en 1 s")
end)

test("paths: las hechas entran por el borde de delante", function()
  local pts = Paths.points("straight", "up", 360, 640, 0.5)
  expect(pts[1].y < 0 and pts[#pts].y > 640, "hacia arriba: de arriba (fuera) a abajo")
  near(pts[1].x, 180, 1e-6, "por el carril del centro")
  pts = Paths.points("straight", "right", 640, 360, 0.25)
  expect(pts[1].x > 640 and pts[#pts].x < 0, "hacia la derecha: entran por la derecha")
  near(pts[1].y, 90, 1e-6, "carril 0.25")
  for _, name in ipairs(Paths.PRESETS) do
    expect(#Paths.points(name, "up", 360, 640, 0.3) >= 2, name .. " tiene puntos")
  end
end)

test("paths: posición a una distancia y fin", function()
  local pts = Paths.points({ { 0, 0 }, { 100, 0 }, { 100, 50 } }, "up", 360, 640)
  near(Paths.length(pts), 150, 1e-6, "largo")
  local x, y, dx, dy, done = Paths.at(pts, 120)
  expect(x == 100 and y == 20 and dx == 0 and dy == 1 and not done, "en el segundo tramo")
  x, y, _, _, done = Paths.at(pts, 999)
  expect(x == 100 and y == 50 and done, "al final")
end)

test("waves: salen al llegar a su distancia, uno cada interval", function()
  local defs = { { at = 100, enemy = "a", count = 3, interval = 0.5 }, { at = 400, enemy = "b" } }
  local st = Waves.init()
  local out = {}
  local function spawn(d, n) table.insert(out, d.enemy .. n) end
  Waves.update(defs, st, 50, DT, spawn)
  expect(#out == 0, "aún no")
  Waves.update(defs, st, 100, DT, spawn)
  expect(#out == 1 and out[1] == "a1", "el primero, enseguida")
  for _ = 1, 31 do Waves.update(defs, st, 110, DT, spawn) end
  expect(#out == 2, "el segundo, medio segundo después")
  expect(not Waves.all_done(defs, st), "quedan oleadas")
  for _ = 1, 60 do Waves.update(defs, st, 500, DT, spawn) end
  expect(#out == 4 and Waves.all_done(defs, st), "todas")
end)
