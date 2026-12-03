-- core/platformer.lua: salto, salto variable, coyote time y jump buffer.

local Platformer = require("core.platformer")
local H = require("helpers")

local TS, DT = H.TS, H.DT

local function tuning(over)
  local t = {}
  for k, v in pairs(Platformer.DEFAULTS) do t[k] = v end
  for k, v in pairs(over or {}) do t[k] = v end
  return t
end

local function intent(move_x, jump, held)
  return { move_x = move_x or 0, move_y = 0, jump = jump or false, jump_held = held or false }
end

local FLAT = {
  "....................",
  "....................",
  "....................",
  "....................",
  "....................",
  "....................",
  "....................",
  "....................",
  "####################",
}

test("platformer: altura del salto completo ≈ impulso² / (2·gravedad)", function()
  local lv = H.map(FLAT)
  local t = tuning()
  local b = H.body(100, 0)
  H.stand_on_row(b, 8)
  local start_bottom = b.y + b.h
  local top = b.y
  Platformer.move(b, intent(0, true, true), t, lv, DT)
  for _ = 1, 120 do
    Platformer.move(b, intent(0, false, true), t, lv, DT)
    top = math.min(top, b.y)
  end
  local height = start_bottom - (top + b.h)
  near(height, Platformer.jump_height(t), 6, "altura del salto")
end)

test("platformer: soltar el botón acorta el salto", function()
  local lv = H.map(FLAT)
  local t = tuning()
  local function jump(hold_frames)
    local b = H.body(100, 0)
    H.stand_on_row(b, 8)
    local top = b.y
    Platformer.move(b, intent(0, true, true), t, lv, DT)
    for i = 1, 120 do
      Platformer.move(b, intent(0, false, i < hold_frames), t, lv, DT)
      top = math.min(top, b.y)
    end
    return (8 * TS) - (top + b.h)
  end
  expect(jump(1) < jump(1000) * 0.5, "el salto corto debe ser mucho más bajo")
end)

test("platformer: acelera hasta la velocidad máxima", function()
  local lv = H.map(FLAT)
  local t = tuning()
  local b = H.body(20, 0)
  H.stand_on_row(b, 8)
  for _ = 1, 3 do Platformer.move(b, intent(1), t, lv, DT) end
  expect(b.vx > 0 and b.vx < t.run_speed, "a los 3 pasos aún acelerando")
  for _ = 1, 60 do Platformer.move(b, intent(1), t, lv, DT) end
  near(b.vx, t.run_speed, 0.001, "velocidad máxima")
end)

test("platformer: coyote time permite saltar justo después del borde", function()
  local lv = H.map({
    "..........",
    "..........",
    "..........",
    "###.......",
  })
  local t = tuning()
  local b = H.body(2 * TS, 0)
  H.stand_on_row(b, 3)
  b.vx = t.run_speed
  -- Corre hasta salir del borde.
  local off_steps = 0
  for _ = 1, 30 do
    Platformer.move(b, intent(1), t, lv, DT)
    if not b.on_ground then
      off_steps = off_steps + 1
      break
    end
  end
  expect(off_steps == 1, "ha salido del borde")
  local ev = Platformer.move(b, intent(1, true, true), t, lv, DT)
  expect(ev.jumped, "debería poder saltar dentro del coyote time")
end)

test("platformer: sin coyote time no se salta en el aire", function()
  local lv = H.map(FLAT)
  local t = tuning({ coyote_time = 0 })
  local b = H.body(100, 0)
  for _ = 1, 3 do Platformer.move(b, intent(), t, lv, DT) end -- cayendo desde arriba
  local ev = Platformer.move(b, intent(0, true, true), t, lv, DT)
  expect(not ev.jumped, "no debe saltar en el aire")
end)

test("platformer: jump buffer guarda la pulsación hasta aterrizar", function()
  local lv = H.map(FLAT)
  local t = tuning()
  local b = H.body(100, 8 * TS - 40 - 6) -- 6 px por encima del suelo
  b.vy = 300
  local ev = Platformer.move(b, intent(0, true, true), t, lv, DT) -- pulsa en el aire
  local jumped = ev.jumped
  for _ = 1, 6 do
    ev = Platformer.move(b, intent(0, false, true), t, lv, DT)
    jumped = jumped or ev.jumped
  end
  expect(jumped, "debería saltar al tocar el suelo")
end)

test("platformer: air_jumps = 1 permite un doble salto, y solo uno", function()
  local lv = H.map(FLAT)
  local t = tuning({ air_jumps = 1 })
  local b = H.body(100, 0)
  H.stand_on_row(b, 8)
  Platformer.move(b, intent(), t, lv, DT)                       -- en el suelo: recarga
  expect(Platformer.move(b, intent(0, true, true), t, lv, DT).jumped, "primer salto")
  for _ = 1, 10 do Platformer.move(b, intent(0, false, true), t, lv, DT) end
  local ev = Platformer.move(b, intent(0, true, true), t, lv, DT)
  expect(ev.jumped and ev.air_jump, "doble salto en el aire")
  near(b.vy, -t.jump_speed + t.gravity * DT, 1, "el doble salto da el impulso completo (menos un paso de gravedad)")
  for _ = 1, 10 do Platformer.move(b, intent(0, false, true), t, lv, DT) end
  expect(not Platformer.move(b, intent(0, true, true), t, lv, DT).jumped, "no hay tercer salto")
end)

test("platformer: sin air_jumps no hay doble salto", function()
  local lv = H.map(FLAT)
  local t = tuning()
  local b = H.body(100, 0)
  H.stand_on_row(b, 8)
  Platformer.move(b, intent(), t, lv, DT)
  Platformer.move(b, intent(0, true, true), t, lv, DT)
  for _ = 1, 10 do Platformer.move(b, intent(0, false, true), t, lv, DT) end
  expect(not Platformer.move(b, intent(0, true, true), t, lv, DT).jumped, "no debe saltar en el aire")
end)
