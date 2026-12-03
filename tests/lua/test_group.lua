---@diagnostic disable: duplicate-set-field, need-check-nil
-- (Sustituye usagi.read_json a propósito, y las cajas de las pruebas no son
-- nil: los avisos no aplican aquí.)
-- Varios jugadores: core/group.lua (el más cercano, encuadre de la cámara,
-- arrastrar al que se queda atrás, fuego amigo) y core/config.lua.

local Group = require("core.group")
local Config = require("core.config")

local function p(slot, x, y, out)
  return { slot = slot, x = x, y = y, w = 20, h = 40, out = out }
end

test("group: el enemigo va a por el jugador activo más cercano", function()
  local players = { p(1, 0, 0), p(2, 500, 0), p(3, 90, 0, true) }
  expect(Group.nearest(players, 400, 20).slot == 2, "el 2 está más cerca")
  expect(Group.nearest(players, 100, 20).slot == 1, "el 3 está más cerca pero ya no juega")
  expect(Group.nearest({ p(1, 0, 0, true) }, 0, 0) == nil, "sin activos: nadie")
end)

test("group: la cámara encuadra a todos los activos", function()
  local solo = p(1, 10, 20)
  solo.facing = 1
  expect(Group.box({ solo }) == solo, "un jugador: su caja (con facing)")
  local box = Group.box({ p(1, 0, 100), p(2, 300, 50), p(3, 900, 0, true) })
  expect(box.x == 0 and box.y == 50 and box.w == 320 and box.h == 90, "unión de las cajas sin el que no juega")
  expect(Group.box({ p(1, 0, 0, true) }) == nil, "nadie activo")
end)

test("group: el que se queda atrás es arrastrado por el borde de la pantalla", function()
  local players = { p(1, 50, 300), p(2, 900, 300) }
  local cam = { mode = "side", x = 100, y = 0 }
  Group.keep_on_screen(players, cam, 640, 360)
  expect(players[1].x == 100, "arrastrado por el borde izquierdo")
  expect(players[2].x == 100 + 640 - 20, "sujeto por el borde derecho")
  expect(players[1].y == 300, "en side no se toca la Y")
  local top = { p(1, 200, 10) }
  Group.keep_on_screen(top, { mode = "top", view = "top", x = 0, y = 50 }, 640, 360)
  expect(top[1].y == 50, "en top también en vertical")
end)

test("group: fuego amigo", function()
  expect(Group.can_hurt(nil, 1, false), "las balas enemigas hieren siempre")
  expect(not Group.can_hurt(1, 1, true), "nunca a quien la disparó")
  expect(not Group.can_hurt(1, 2, false), "sin fuego amigo, no a los demás")
  expect(Group.can_hurt(1, 2, true), "con fuego amigo, sí")
end)

test("config: valores por defecto, data/game.json y el nivel manda", function()
  local real = usagi.read_json
  usagi.read_json = function(path)
    if path == "game.json" then return { players = { max = 4, friendly_fire = true } } end
    error("no existe: " .. path)
  end
  Config._reset()
  local ok, err = pcall(function()
    local c = Config.game()
    expect(c.players.max == 4 and c.players.shared_lives == false, "mezcla con los valores por defecto")
    expect(Config.friendly_fire(nil) == true, "el del juego")
    expect(Config.friendly_fire({ friendly_fire = false }) == false, "el nivel manda")
  end)
  usagi.read_json = real
  Config._reset()
  if not ok then error(err, 0) end
  expect(Config.game().players.max == 1, "sin archivo: un jugador")
  Config._reset()
end)

test("config: como mucho 4 jugadores (y al menos 1)", function()
  local real = usagi.read_json
  local want = 8
  usagi.read_json = function(path)
    if path == "game.json" then return { players = { max = want } } end
    error("no existe: " .. path)
  end
  Config._reset()
  local got8 = Config.game().players.max
  want = 0
  Config._reset()
  local got0 = Config.game().players.max
  want = 3
  Config._reset()
  local got3 = Config.game().players.max
  usagi.read_json = real
  Config._reset()
  expect(got8 == 4 and got0 == 1 and got3 == 3, string.format("8 -> %d, 0 -> %d, 3 -> %d", got8, got0, got3))
end)
