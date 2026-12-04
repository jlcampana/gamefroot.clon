---@diagnostic disable: duplicate-set-field
-- (Sustituye usagi.read_json a propósito: el aviso no aplica aquí.)
-- Dibujo y comportamiento por separado: los nombres comunes de las
-- animaciones y sus sustitutos (core/anim.lua: Anim.resolve, Anim.start) y
-- un personaje con otro dibujo (core/characters.lua: sprite, size, anims;
-- core/shadow.lua: la sombra con la caja del dibujo).

local Anim = require("core.anim")
local Characters = require("core.characters")
local Shadow = require("core.shadow")

local function anims(names)
  local t = {}
  for i, n in ipairs(names) do t[n] = { frames = { i }, fps = 8, loop = true } end
  return t
end

local FILES = {
  -- Un dibujo nuevo, con nombres comunes y su propia caja.
  ["anims/murcielago.json"] = { cell = 32, anchor_x = 16, foot_y = 32, name = "Murciélago",
    size = { w = 20, h = 14 }, anims = anims({ "idle", "move", "hurt", "move_up" }) },
  -- Uno de antes: con los nombres de las poses del jugador.
  ["anims/explorador.json"] = { cell = 32, anchor_x = 16, foot_y = 32, anims = anims({ "idle", "run", "jump" }) },
  -- Solo una animación, que ni siquiera es "idle".
  ["anims/rana.json"] = { cell = 32, anchor_x = 16, foot_y = 32, anims = anims({ "saltito" }) },
  ["characters/explorador.json"] = { name = "Explorador", type = "player", behavior = "player",
    sprite = "explorador", size = { w = 24, h = 36 }, anims = { run = "run" }, shadow = { style = "alpha" } },
  ["characters/caminante.json"] = { name = "Caminante", type = "enemy", behavior = "walker",
    size = { w = 56, h = 48 }, anims = { walk = "andar" } },
}

local function with_files(fn)
  local real = usagi.read_json
  usagi.read_json = function(path)
    local data = FILES[path]
    if data == nil then error("no existe: " .. path) end
    return data
  end
  Anim._reset()
  Characters._reset()
  Shadow._reset()
  local ok, err = pcall(fn)
  usagi.read_json = real
  Anim._reset()
  Characters._reset()
  Shadow._reset()
  if not ok then error(err, 0) end
end

test("sprites: las poses de cada comportamiento usan los nombres comunes", function()
  with_files(function()
    for _, pose in ipairs({ "run", "walk", "fly", "chase", "patrol" }) do
      expect(Anim.resolve("murcielago", {}, pose) == "move", pose .. " -> move")
    end
    expect(Anim.resolve("murcielago", {}, "idle") == "idle", "idle")
    expect(Anim.resolve("murcielago", {}, "hurt") == "hurt", "hurt")
  end)
end)

test("sprites: si falta, una parecida; si no hay ninguna, nil (sigue la que había)", function()
  with_files(function()
    expect(Anim.resolve("murcielago", {}, "jump") == nil, "sin jump ni fall: sigue la de antes")
    expect(Anim.resolve("murcielago", {}, "alert") == "idle", "sin alert: idle")
    expect(Anim.resolve("murcielago", {}, "recover") == "hurt", "aturdido: hurt")
    expect(Anim.resolve("murcielago", {}, "attack") == nil, "sin attack: sigue la de antes")
    expect(Anim.resolve("murcielago", {}, "crouch") == nil, "sin crouch: sigue la de antes")
    expect(Anim.resolve("explorador", {}, "fall") == "jump", "sin fall: jump")
  end)
end)

test("sprites: los dibujos de antes (run, walk...) sirven con cualquier comportamiento", function()
  with_files(function()
    expect(Anim.resolve("explorador", {}, "walk") == "run", "un caminante con el dibujo del explorador anda con run")
    expect(Anim.resolve("explorador", {}, "chase") == "run", "y un perseguidor también")
    expect(Anim.resolve("explorador", {}, "run") == "run", "el jugador, igual que antes")
  end)
end)

test("sprites: con dirección (vista desde arriba) y con el mapa del personaje", function()
  with_files(function()
    expect(Anim.resolve("murcielago", {}, "walk", "up") == "move_up", "walk hacia arriba: move_up")
    expect(Anim.resolve("murcielago", {}, "walk", "down") == "move", "sin move_down: move")
    expect(Anim.resolve("explorador", { run = "jump" }, "run") == "jump", "el mapa pose -> animación manda")
  end)
end)

test("sprites: para empezar, la de la pose, idle o la que haya", function()
  with_files(function()
    expect(Anim.start("murcielago", {}, "walk") == "move", "la de la pose")
    expect(Anim.start("murcielago", {}, "attack") == "idle", "sin la de la pose: idle")
    expect(Anim.start("rana", {}, "walk") == "saltito", "sin idle: la que haya")
  end)
end)

test("sprites: un personaje con otro dibujo usa su caja y no su mapa de animaciones", function()
  with_files(function()
    local c = Characters.require("explorador")
    expect(Characters.sprite(c, nil) == "explorador" and Characters.sprite(c, "") == "explorador", "sin otro: el suyo")
    expect(Characters.sprite(c, "murcielago") == "murcielago", "el que se pide")
    local s = Characters.size(c, "murcielago")
    expect(s.w == 20 and s.h == 14, "la caja del dibujo")
    s = Characters.size(c, nil)
    expect(s.w == 24 and s.h == 36, "su dibujo no tiene caja: la del personaje")
    expect(Characters.anims(c, nil).run == "run", "con su dibujo, su mapa")
    expect(next(Characters.anims(c, "murcielago")) == nil, "con otro dibujo, sin mapa")
    local e = Characters.require("caminante")
    expect(Characters.sprite(e, nil) == nil and Characters.size(e, nil).w == 56, "sin dibujo: caja de color")
    expect(Anim.name("murcielago") == "Murciélago" and Anim.name("rana") == "rana", "nombre del dibujo")
  end)
end)

test("sprites: la sombra usa la caja del dibujo con el que sale", function()
  with_files(function()
    local own = Shadow.config("explorador", "side")
    local bat = Shadow.config("explorador", "side", "murcielago")
    expect(own and bat, "con sombra")
    near(own.w, 24 * 0.9, 0.01, "la suya")
    near(bat.w, 20 * 0.9, 0.01, "la del murciélago")
  end)
end)
