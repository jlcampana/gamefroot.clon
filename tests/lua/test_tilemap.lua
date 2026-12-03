-- core/tilemap.lua: colisiones contra el mapa de baldosas (vía Physics.step).

local Physics = require("core.physics")
local Tilemap = require("core.tilemap")
local H = require("helpers")

local TS, DT = H.TS, H.DT

-- Avanza n pasos con velocidad horizontal fija y devuelve el cuerpo.
local function walk(b, lv, vx, steps, each)
  for i = 1, steps do
    b.vx = vx
    Physics.step(b, lv, DT)
    if each then each(b, i) end
  end
  return b
end

-- Superficie del suelo bajo el centro de los pies (para comparar).
local function ground_y(lv, b)
  return Tilemap.ground_below(lv.tilemap, b.x + b.w / 2, b.y + b.h - TS, TS * 2)
end

test("tilemap: aterriza sobre terreno lleno", function()
  local lv = H.map({
    "..........",
    "..........",
    "..........",
    "##########",
  })
  local b = H.body(100, 0)
  for _ = 1, 120 do Physics.step(b, lv, DT) end
  expect(b.on_ground, "no está en el suelo")
  near(b.y + b.h, 3 * TS, 0.001, "pies en la fila 3")
end)

test("tilemap: autotiling top/fill", function()
  local lv = H.map({
    "...",
    "###",
    "###",
  })
  expect(Tilemap.get(lv.tilemap, 1, 1).key == "grass:top", "la fila de arriba es top")
  expect(Tilemap.get(lv.tilemap, 1, 2).key == "grass:fill", "la de abajo es fill")
end)

test("tilemap: una pared de dos baldosas bloquea", function()
  local lv = H.map({
    "..........",
    "......#...",
    "......#...",
    "##########",
  })
  local b = H.body(40, 0)
  H.stand_on_row(b, 3)
  walk(b, lv, 200, 120)
  near(b.x + b.w, 6 * TS, 0.001, "se para justo en la pared")
end)

test("tilemap: techo", function()
  local lv = H.map({
    "..........",
    "....##....",
    "..........",
    "..........",
    "##########",
  })
  local b = H.body(4 * TS + 6, 0)
  H.stand_on_row(b, 4)
  b.vy = -600
  local min_y = b.y
  for _ = 1, 60 do
    Physics.step(b, lv, DT)
    min_y = math.min(min_y, b.y)
  end
  near(min_y, 2 * TS, 0.001, "la cabeza no pasa del techo")
end)

test("tilemap: plataforma de un sentido", function()
  local lv = H.map({
    "..........",
    "...===....",
    "..........",
    "..........",
    "##########",
  })
  local b = H.body(4 * TS, 0)
  H.stand_on_row(b, 4)
  b.vy = -650
  for _ = 1, 120 do Physics.step(b, lv, DT) end
  near(b.y + b.h, 1 * TS, 0.001, "acaba sobre la plataforma tras atravesarla desde abajo")
end)

test("tilemap: caerse por un agujero marca fell", function()
  local lv = H.map({
    "..........",
    "..........",
    "###...####",
  })
  local b = H.body(4 * TS, 0)
  for _ = 1, 120 do Physics.step(b, lv, DT) end
  expect(b.fell, "fell debería ser true")
end)

local function slope_walk_check(rows, start_x, vx, steps, name)
  local lv = H.map(rows)
  local b = H.body(start_x, 0)
  for _ = 1, 120 do Physics.step(b, lv, DT) end -- caer al suelo
  expect(b.on_ground, name .. ": empieza en el suelo")
  local airborne, max_sink, last_x = 0, 0, b.x
  walk(b, lv, vx, steps, function(bb)
    if not bb.on_ground then airborne = airborne + 1 end
    local g = ground_y(lv, bb)
    if g then max_sink = math.max(max_sink, (bb.y + bb.h) - g) end
    last_x = bb.x
  end)
  expect(airborne <= 2, name .. ": no debe despegarse del suelo (" .. airborne .. " pasos en el aire)")
  expect(max_sink <= 1, name .. string.format(": no debe hundirse (%.1f px)", max_sink))
  return b, lv, last_x
end

test("tilemap: subir una pendiente de 45°", function()
  local b = slope_walk_check({
    "..........",
    "..........",
    "..../#####",
    ".../######",
    "##########",
  }, 20, 150, 140, "45 sube")
  near(b.y + b.h, 2 * TS, 0.5, "llega arriba")
  expect(b.x > 6 * TS, "avanza hasta el final")
end)

test("tilemap: bajar una pendiente de 45° sin despegarse", function()
  local b = slope_walk_check({
    "..........",
    "..........",
    "#####\\....",
    "######\\...",
    "##########",
  }, 20, 150, 140, "45 baja")
  near(b.y + b.h, 4 * TS, 0.5, "llega abajo")
end)

test("tilemap: pendientes suaves arriba y abajo", function()
  slope_walk_check({
    "..............",
    "..............",
    "....ab####cd..",
    "##############",
  }, 10, 150, 160, "suave")
end)

test("tilemap: aterrizar en una pendiente avanzando cuesta arriba no hunde", function()
  -- El caso que hundía a Shaia (40x112): llega a la pendiente cayendo, a unos
  -- píxeles de su superficie y avanzando cuesta arriba. Al moverse primero en
  -- X, el suelo "sube" por encima de donde estaban los pies.
  local lv = H.map({
    "............",
    "............",
    "............",
    "............",
    ".....ab#####",
    "############",
  })
  for start = 0, 60, 3 do
    for above = 1, 9, 2 do
      local b = H.body(4 * TS + start - 20, 0, 40, 112)
      local cx = b.x + b.w / 2
      local g = Tilemap.ground_below(lv.tilemap, cx, 3 * TS, 3 * TS)
      b.y = g - b.h - above
      b.vy = 480
      for _ = 1, 40 do
        b.vx = 180
        Physics.step(b, lv, DT)
        local gg = ground_y(lv, b)
        if gg then
          expect((b.y + b.h) - gg <= 1, string.format("hundido %.1f px (x %d, %d px por encima)",
            (b.y + b.h) - gg, start, above))
        end
      end
    end
  end
end)

test("tilemap: ground_below detecta bordes", function()
  local lv = H.map({
    "......",
    "###...",
  })
  expect(Tilemap.ground_below(lv.tilemap, 2 * TS + 4, TS, 24) == TS, "suelo bajo la baldosa 2")
  expect(Tilemap.ground_below(lv.tilemap, 4 * TS + 4, TS, 24) == nil, "sin suelo en la 4")
end)
