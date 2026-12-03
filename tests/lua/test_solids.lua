---@diagnostic disable: need-check-nil
-- (Los estados que crean las pruebas no son nil: el aviso no aplica aquí.)
-- Sólidos que se mueven (core/mechanisms.lua + core/physics.lua): las
-- plataformas llevan encima a quien esté, no se atraviesan al caer deprisa,
-- recorren su camino, arrancan al pisarlas; los bloques caen al pisarlos.

local Physics = require("core.physics")
local Mechanisms = require("core.mechanisms")
local H = require("helpers")

local TS, DT = H.TS, H.DT

-- Un fotograma como en la escena: primero los mecanismos, luego llevar a
-- los que están encima y mover a los cuerpos.
local function frame(lv, defs, st, bodies, vx)
  Mechanisms.update(defs, st, lv.tilemap, DT, { players = bodies })
  lv.solids = Mechanisms.solids(defs, st, TS)
  for _, b in ipairs(bodies) do
    Physics.carry(b, lv.solids)
    b.vx = vx or 0
    Physics.step(b, lv, DT)
  end
end

local function empty_map()
  return H.map({
    "....................",
    "....................",
    "....................",
    "....................",
    "....................",
    "....................",
    "....................",
    "....................",
    "....................",
    "....................",
  })
end

test("solids: una plataforma que va en horizontal lleva al cuerpo encima", function()
  local lv = empty_map()
  local defs = { { id = "p", type = "platform", x = 2, y = 5, w = 3, path = { { 2, 5 }, { 10, 5 } }, speed = 60 } }
  local st = Mechanisms.init(defs, lv.tilemap)
  local b = H.body(2 * TS + 20, 5 * TS - 40, 20, 40)
  for _ = 1, 60 do frame(lv, defs, st, { b }) end
  expect(b.on_ground and b.ground_solid == "p", "de pie en la plataforma")
  near(b.y + b.h, 5 * TS, 0.01, "los pies en su borde")
  near(b.x - (2 * TS + 20), st.p.x - 2 * TS, 1.5, "se ha movido con la plataforma (1 fotograma de retraso al aterrizar)")
  expect(st.p.x > 2 * TS + 50, "la plataforma avanza")
end)

test("solids: en vertical, subiendo y bajando, el cuerpo sigue encima", function()
  local lv = empty_map()
  local defs = { { id = "a", type = "platform", x = 4, y = 8, w = 2, path = { { 4, 8 }, { 4, 3 } }, speed = 90 } }
  local st = Mechanisms.init(defs, lv.tilemap)
  local b = H.body(4 * TS + 10, 8 * TS - 40, 20, 40)
  local lost = 0
  for _ = 1, 360 do  -- 6 s: sube, espera 0 y baja
    frame(lv, defs, st, { b })
    if b.ground_solid ~= "a" then lost = lost + 1 end
  end
  expect(lost <= 1, "pegado a la plataforma (fotogramas sin ella: " .. lost .. ")")
  near(b.y + b.h, st.a.y, 0.01, "en su borde")
end)

test("solids: no se atraviesa cayendo deprisa, ni con la plataforma subiendo", function()
  local lv = empty_map()
  local defs = { { id = "u", type = "platform", x = 4, y = 6, w = 3, path = { { 4, 6 }, { 4, 2 } }, speed = 200 } }
  local st = Mechanisms.init(defs, lv.tilemap)
  local b = H.body(4 * TS + 20, 0, 20, 40)
  b.vy = 600
  for _ = 1, 90 do frame(lv, defs, st, { b }) end
  expect(b.ground_solid == "u" and b.y + b.h <= st.u.y + 0.01, "aterriza encima, no la atraviesa")
end)

test("solids: pingpong, loop, once y arrancar al pisarla", function()
  local lv = empty_map()
  local defs = {
    { id = "pp", type = "platform", x = 0, y = 2, w = 1, path = { { 0, 2 }, { 2, 2 } }, speed = 640 },
    { id = "lp", type = "platform", x = 0, y = 4, w = 1, path = { { 0, 4 }, { 2, 4 }, { 2, 6 } }, speed = 640,
      loop = "loop" },
    { id = "on", type = "platform", x = 0, y = 8, w = 1, path = { { 0, 8 }, { 3, 8 } }, speed = 640, loop = "once" },
    { id = "st", type = "platform", x = 10, y = 5, w = 2, path = { { 10, 5 }, { 15, 5 } }, speed = 60,
      start = "step" },
  }
  local st = Mechanisms.init(defs, lv.tilemap)
  for _ = 1, 9 do Mechanisms.update(defs, st, lv.tilemap, DT, {}) end
  expect(st.pp.dir == -1, "pingpong: al llegar al final vuelve")
  for _ = 1, 30 do Mechanisms.update(defs, st, lv.tilemap, DT, {}) end
  expect(st.on.state == "stopped" and st.on.x == 3 * TS, "once: se para en el último punto")
  expect(st.st.state == "stopped" and st.st.x == 10 * TS, "start step: quieta hasta que la pisan")
  local b = H.body(10 * TS + 10, 5 * TS - 40, 20, 40)
  for _ = 1, 30 do frame(lv, defs, st, { b }) end
  expect(st.st.state == "moving" and st.st.x > 10 * TS, "al pisarla arranca")
end)

test("solids: un bloque tiembla al pisarlo, cae, desaparece y vuelve", function()
  local lv = empty_map()
  local defs = { { id = "f", type = "falling", x = 3, y = 5, w = 2, shake = 0.5, respawn = 1 } }
  local st = Mechanisms.init(defs, lv.tilemap)
  local b = H.body(3 * TS + 10, 5 * TS - 40, 20, 40)
  for _ = 1, 10 do frame(lv, defs, st, { b }) end
  expect(st.f.state == "shaking", "al pisarlo tiembla")
  for _ = 1, 40 do frame(lv, defs, st, { b }) end
  expect(st.f.state == "falling" and st.f.y > 5 * TS, "después cae")
  for _ = 1, math.floor(Mechanisms.FALL_TIME / DT) do frame(lv, defs, st, {}) end
  expect(st.f.state == "gone" and #Mechanisms.solids(defs, st, TS) == 0, "desaparece (ya no es sólido)")
  for _ = 1, 70 do frame(lv, defs, st, {}) end
  expect(st.f.state == "idle" and st.f.y == 5 * TS, "al rato vuelve a su sitio")
end)

test("solids: un caminante no ve un borde en mitad de una plataforma", function()
  local lv = empty_map()
  lv.solids = { { id = "p", x = 64, y = 160, w = 96, h = 10 } }
  expect(Physics.solid_below(lv.solids, 100, 160, 24) == 160, "hay suelo bajo el centro")
  expect(Physics.solid_below(lv.solids, 170, 160, 24) == nil, "pasado el borde, no")
end)

-- Empujar y aplastar (Physics.push). En el escenario, como en la escena: los
-- mecanismos se mueven, cada cuerpo viaja con el suyo y luego los que
-- empujan lo apartan; true = aplastado.
local function push_frame(lv, defs, st, b)
  Mechanisms.update(defs, st, lv.tilemap, DT, { players = { b } })
  lv.solids = Mechanisms.solids(defs, st, TS)
  Physics.carry(b, lv.solids)
  local crushed = Physics.push(b, lv.solids, lv)
  b.vx = 0
  Physics.step(b, lv, DT)
  return crushed
end

local function floor_map(wall)
  return H.map({
    "....................",
    "....................",
    "....................",
    "....................",
    "....................",
    "....................",
    wall and "..........#........." or "....................",
    wall and "..........#........." or "....................",
    "####################",
    "####################",
  })
end

test("solids push: una plataforma que empuja aparta de lado al que está en el suelo", function()
  local lv = floor_map(false)
  local defs = { { id = "p", type = "platform", x = 2, y = 7, w = 2, path = { { 2, 7 }, { 12, 7 } }, speed = 120,
                   push = true } }
  local st = Mechanisms.init(defs, lv.tilemap)
  local b = H.body(5 * TS, 8 * TS - 40, 20, 40)
  H.stand_on_row(b, 8)
  local crushed = false
  for _ = 1, 90 do crushed = push_frame(lv, defs, st, b) or crushed end
  expect(not crushed, "sin pared detrás no se aplasta")
  expect(b.x >= st.p.x + 2 * TS - 0.5, string.format("va delante de la plataforma (x %.0f, plataforma acaba en %.0f)",
    b.x, st.p.x + 2 * TS))
end)

test("solids push: sin \"push\" la plataforma no empuja (se atraviesa de lado)", function()
  local lv = floor_map(false)
  local defs = { { id = "p", type = "platform", x = 2, y = 7, w = 2, path = { { 2, 7 }, { 12, 7 } }, speed = 120 } }
  local st = Mechanisms.init(defs, lv.tilemap)
  local b = H.body(5 * TS, 8 * TS - 40, 20, 40)
  H.stand_on_row(b, 8)
  for _ = 1, 90 do push_frame(lv, defs, st, b) end
  near(b.x, 5 * TS, 0.01, "no se ha movido")
end)

test("solids push: contra una pared, aplasta", function()
  local lv = floor_map(true)
  local defs = { { id = "p", type = "platform", x = 2, y = 7, w = 2, path = { { 2, 7 }, { 12, 7 } }, speed = 120,
                   push = true } }
  local st = Mechanisms.init(defs, lv.tilemap)
  local b = H.body(8 * TS, 8 * TS - 40, 20, 40)
  H.stand_on_row(b, 8)
  local crushed, frames = false, 0
  while not crushed and frames < 200 do
    crushed = push_frame(lv, defs, st, b)
    frames = frames + 1
  end
  expect(crushed, "aplastado contra la pared (columna 10)")
end)

test("solids push: un bloque que cae encima aplasta; uno quieto no", function()
  local lv = floor_map(false)
  local defs = { { id = "f", type = "falling", x = 4, y = 2, w = 2, shake = 0, respawn = 0 } }
  local st = Mechanisms.init(defs, lv.tilemap)
  local b = H.body(4 * TS + 10, 8 * TS - 40, 20, 40)
  H.stand_on_row(b, 8)
  local crushed = false
  for _ = 1, 30 do crushed = push_frame(lv, defs, st, b) or crushed end
  expect(not crushed, "quieto en el aire no hace nada")
  Mechanisms.apply(defs[1], st.f, lv.tilemap, "drop")
  for _ = 1, 120 do crushed = push_frame(lv, defs, st, b) or crushed end
  expect(crushed, "al caer encima, aplasta")
end)
