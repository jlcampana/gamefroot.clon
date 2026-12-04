---@diagnostic disable: duplicate-set-field
-- (Sustituye usagi.read_json a propósito: el aviso no aplica aquí.)
-- Personajes para elegir y desbloquear (core/kit/game/unlocks.lua).

local Anim = require("core.anim")
local Unlocks = require("core.kit.game.unlocks")

local FILES = {
  ["anims/caminante.json"] = { cell = 32, anchor_x = 16, foot_y = 32, anims = { idle = { frames = { 1 }, fps = 1, loop = true } } },
  ["anims/robot.json"] = { cell = 32, anchor_x = 16, foot_y = 32, anims = { idle = { frames = { 2 }, fps = 1, loop = true } } },
}

local function with_files(fn)
  local real = usagi.read_json
  usagi.read_json = function(path)
    local data = FILES[path]
    if data == nil then error("no existe: " .. path) end
    return data
  end
  Anim._reset()
  local ok, err = pcall(fn)
  usagi.read_json = real
  Anim._reset()
  if not ok then error(err, 0) end
end

local LIST = { { sprite = "caminante", unlock = "clear" }, "robot", { sprite = "no_existe" } }

test("unlocks: solo los dibujos que existen; un nombre suelto vale", function()
  with_files(function()
    local e = Unlocks.entries(LIST)
    expect(#e == 2, "dos dibujos, no " .. #e)
    expect(e[1].sprite == "caminante" and e[1].unlock == "clear", "caminante, al pasarse el juego")
    expect(e[2].sprite == "robot" and e[2].unlock == nil, "robot, desde el principio")
  end)
end)

test("unlocks: opciones: primero los personajes, luego los dibujos (bloqueados o no)", function()
  with_files(function()
    local o = Unlocks.options({ "explorador" }, Unlocks.entries(LIST), { best = 0 })
    expect(#o == 3, "tres opciones")
    expect(o[1].character == "explorador" and not o[1].sprite and not o[1].locked, "el personaje, con su dibujo")
    expect(o[2].sprite == "caminante" and o[2].locked, "caminante bloqueado")
    expect(o[3].sprite == "robot" and not o[3].locked, "robot libre")
    o = Unlocks.options({ "explorador" }, Unlocks.entries(LIST), { unlocked = { caminante = true } })
    expect(not o[2].locked, "desbloqueado, se puede elegir")
  end)
end)

test("unlocks: pasarse el juego desbloquea una vez", function()
  with_files(function()
    local save = { best = 0 }
    local new = Unlocks.on_clear(Unlocks.entries(LIST), save)
    expect(#new == 1 and new[1] == "caminante", "se gana el caminante")
    expect(save.unlocked.caminante == true, "queda guardado")
    expect(#Unlocks.on_clear(Unlocks.entries(LIST), save) == 0, "la segunda vez, nada nuevo")
  end)
end)

test("unlocks: qué cuenta como pasarse el juego", function()
  expect(not Unlocks.counts("game_over", {}, true), "perder no cuenta")
  expect(Unlocks.counts("clear", {}, false), "sin «Nueva partida», cualquier final")
  expect(not Unlocks.counts("clear", { start = "nivel1" }, false), "con «Nueva partida», no vale un nivel suelto")
  expect(Unlocks.counts("clear", { start = "nivel1" }, true), "empezando por «Nueva partida», sí")
end)
