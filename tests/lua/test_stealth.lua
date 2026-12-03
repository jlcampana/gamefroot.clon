---@diagnostic disable: undefined-field
-- (La alarma es una tabla de datos: el aviso no aplica aquí.)
-- core/stealth.lua y Tilemap.ray: cono de visión, paredes que cortan la
-- vista, esconderse, fases de alarma y ruido.

local Stealth = require("core.stealth")
local Tilemap = require("core.tilemap")
local H = require("helpers")

local TS = H.TS

test("stealth: el rayo se corta con las paredes, no con los suelos", function()
  local tm = H.map({
    "________",
    "___#____",
    "________",
  }).tilemap
  expect(Tilemap.ray(tm, 16, 48, 240, 48) == false, "la pared de la fila 1 corta")
  expect(Tilemap.ray(tm, 16, 16, 240, 16) == true, "por la fila de arriba, sin pared")
  expect(Tilemap.ray(tm, 16, 80, 240, 80) == true, "los suelos no tapan")
end)

test("stealth: cono de visión (distancia y apertura)", function()
  local eye, right = { x = 0, y = 0 }, { x = 1, y = 0 }
  expect(Stealth.in_cone(eye, right, 200, 60, 100, 0), "delante")
  expect(Stealth.in_cone(eye, right, 200, 60, 100, 50), "a 26°: dentro de 60° de apertura")
  expect(not Stealth.in_cone(eye, right, 200, 60, 100, 70), "a 35°: fuera")
  expect(not Stealth.in_cone(eye, right, 200, 60, -100, 0), "detrás")
  expect(not Stealth.in_cone(eye, right, 200, 60, 250, 0), "demasiado lejos")
end)

test("stealth: no te ve detrás de una pared ni escondido", function()
  local lv = H.map({
    "__________",
    "__________",
    "_____#____",
    "_____#____",
    "_____#____",
  })
  local tm = lv.tilemap
  local eye, right = { x = 2 * TS, y = 3 * TS }, { x = 1, y = 0 }
  local target = H.body(8 * TS, 2 * TS + 8, 20, 40)
  expect(not Stealth.can_see(tm, eye, right, 400, 90, target), "la pared corta la vista")
  local open = H.body(4 * TS, 2 * TS + 8, 20, 40)
  expect(Stealth.can_see(tm, eye, right, 400, 90, open), "sin pared, le ve")
  expect(not Stealth.can_see(tm, eye, right, 400, 90, open, true), "escondido, no")
end)

test("stealth: esconderse = quieto sobre un suelo que esconde", function()
  local elements = { tile_size = 32, terrains = {}, platforms = {}, blocks = {},
                     floors = { tallgrass = { hide = true }, flagstone = {} } }
  local tm = Tilemap.new({ tile_size = 32, width = 3, height = 2,
    tiles = { { x = 0, y = 1, t = "tallgrass" }, { x = 2, y = 1, t = "flagstone" } } }, elements)
  local b = { x = 6, y = 64 - 40, w = 20, h = 40, vx = 0, vy = 0 }
  expect(Stealth.hidden(tm, b), "quieto en la hierba alta")
  b.vx = 10
  expect(not Stealth.hidden(tm, b), "moviéndose, se le ve")
  local c = { x = 2 * 32 + 6, y = 64 - 40, w = 20, h = 40, vx = 0, vy = 0 }
  expect(not Stealth.hidden(tm, c), "en un suelo normal, no")
end)

test("stealth: fases de alarma (alerta, evasión, normal) y ruido", function()
  local a = Stealth.new_alarm()
  local cfg = { alert_time = 2, evasion_time = 3 }
  Stealth.raise(a, 100, 50)
  expect(a.phase == "alert" and a.last_seen.x == 100 and a.raised == 1, "te ven: alerta")
  Stealth.update_alarm(a, cfg, 1.5)
  Stealth.raise(a, 120, 50)
  expect(a.t == 0 and a.raised == 1, "si te siguen viendo, la alerta se alarga (no cuenta como otra)")
  Stealth.update_alarm(a, cfg, 2.1)
  expect(a.phase == "evasion", "dejan de verte: evasión")
  Stealth.update_alarm(a, cfg, 3.1)
  expect(a.phase == "normal" and a.last_seen == nil, "pasa la evasión: normal")
  expect(Stealth.hears(0, 0, 100, 0, 150) and not Stealth.hears(0, 0, 200, 0, 150), "ruido en un radio")
end)
