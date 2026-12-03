-- Vista desde arriba (core/tilemap.lua, Tilemap.move_top): suelos que no
-- chocan, paredes que paran por los pies y deslizarse a lo largo de ellas.

local Tilemap = require("core.tilemap")
local H = require("helpers")

local TS, DT = H.TS, H.DT

-- Avanza n pasos con una velocidad fija.
local function move(b, lv, vx, vy, steps)
  for _ = 1, steps do
    b.vx, b.vy = vx, vy
    Tilemap.move_top(b, lv.tilemap, DT)
  end
  return b
end

test("top: el suelo pisable no choca ni es suelo para ground_below", function()
  local lv = H.map({
    "______",
    "______",
    "______",
  })
  local b = move(H.body(4, 4, 20, 20), lv, 300, 300, 30)
  expect(b.x > 4 + TS and b.y > 4 + TS, "cruza el suelo en diagonal")
  expect(Tilemap.ground_below(lv.tilemap, 40, 0, TS * 3) == nil, "no es suelo para las IA laterales")
  expect(lv.tilemap.cells[1].kind == "floor", "celda floor")
end)

test("top: una pared para al cuerpo justo en su borde (derecha y abajo)", function()
  local lv = H.map({
    "____#_",
    "____#_",
    "______",
    "######",
  })
  local b = move(H.body(8, 8, 20, 20), lv, 400, 0, 60)
  near(b.x + b.w, 4 * TS, 0.01, "se para en el borde izquierdo de la pared")
  b = move(H.body(8, 8, 20, 20), lv, 0, 400, 60)
  near(b.y + b.h, 3 * TS, 0.01, "se para encima de la fila de pared")
end)

test("top: en diagonal contra una pared se desliza a lo largo de ella", function()
  local lv = H.map({
    "____#___",
    "____#___",
    "____#___",
    "____#___",
  })
  local b = move(H.body(8, 8, 20, 20), lv, 200, 200, 40)
  near(b.x + b.w, 4 * TS, 0.01, "pegado a la pared")
  expect(b.y >= 4 * TS - 20, "baja hasta el fondo a lo largo de la pared a lo largo de la pared: y=" .. b.y)
end)

test("top: solo chocan los pies (la cabeza puede tapar la pared de arriba)", function()
  local lv = H.map({
    "______",
    "######",
    "______",
    "______",
    "______",
  })
  -- Cuerpo alto (20x60): los pies son la franja de abajo de 20 px.
  local b = H.body(40, 0, 20, 60)
  b.y = 5 * TS - 60
  move(b, lv, 0, -300, 60)
  near(b.y + b.h - b.w, 2 * TS, 0.01, "los pies paran bajo la pared")
  expect(b.y < 2 * TS, "la cabeza tapa la pared: y=" .. b.y)
end)

test("top: no sale del mundo", function()
  local lv = H.map({
    "___",
    "___",
  })
  local b = move(H.body(10, 10, 20, 20), lv, -500, -500, 30)
  expect(b.x == 0 and b.y == 0, "esquina de arriba a la izquierda")
  b = move(b, lv, 500, 500, 30)
  expect(b.x == 3 * TS - 20 and b.y == 2 * TS - 20, "esquina de abajo a la derecha")
end)
