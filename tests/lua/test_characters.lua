---@diagnostic disable: duplicate-set-field
-- (Sustituye usagi.read_json a propósito: el aviso no aplica aquí.)
-- core/characters.lua: leer personajes, lista, poses y física por vista.

local Characters = require("core.characters")

-- Archivos de data/ falsos: usagi.read_json lee de esta tabla.
local FILES = {
  ["characters/index.json"] = { characters = { "heroe", "bicho", "roto" } },
  ["characters/heroe.json"] = {
    name = "Héroe", type = "player", behavior = "player", views = { "side", "top" },
    sprite = "heroe", size = { w = 40, h = 100 },
    anims = { run = "correr" }, lives = { easy = 6, normal = 4 },
  },
  ["characters/bicho.json"] = { name = "Bicho", type = "enemy", behavior = "walker", stats = { hp = 3 } },
  ["physics/heroe.json"] = { side = { run_speed = 250 }, top = { speed = 99 } },
}

local function with_files(fn)
  local real = usagi.read_json
  usagi.read_json = function(path)
    local data = FILES[path]
    if data == nil then error("no existe: " .. path) end
    return data
  end
  Characters._reset()
  local ok, err = pcall(fn)
  usagi.read_json = real
  Characters._reset()
  if not ok then error(err, 0) end
end

test("characters: lista del índice y filtro por tipo (ignora los que no existen)", function()
  with_files(function()
    local list = Characters.list()
    expect(#list == 3 and list[1] == "heroe", "índice")
    local enemies = Characters.of_type("enemy")
    expect(#enemies == 1 and enemies[1] == "bicho", "enemigos: " .. table.concat(enemies, ","))
    expect(Characters.of_type("player")[1] == "heroe", "jugador")
  end)
end)

test("characters: get rellena valores por defecto y devuelve nil si no existe", function()
  with_files(function()
    local b = Characters.require("bicho")
    expect(b.id == "bicho", "id")
    expect(b.views[1] == "side", "vista por defecto")
    expect(b.size.w == 32, "caja por defecto")
    expect(Characters.get("roto") == nil, "personaje sin archivo")
    expect(not pcall(Characters.require, "roto"), "require falla")
  end)
end)

test("characters: anim_for usa el mapa y, si no, la pose con su nombre", function()
  with_files(function()
    local h = Characters.require("heroe")
    expect(Characters.anim_for(h, "run") == "correr", "mapeada")
    expect(Characters.anim_for(h, "jump") == "jump", "por defecto")
  end)
end)

test("characters: física por vista sobre los valores por defecto", function()
  with_files(function()
    local side = Characters.physics("heroe", "side", { run_speed = 180, gravity = 1200 })
    expect(side.run_speed == 250 and side.gravity == 1200, "side")
    local top = Characters.physics("heroe", "top", { speed = 160 })
    expect(top.speed == 99, "top")
    local none = Characters.physics("bicho", "side", { speed = 70 })
    expect(none.speed == 70, "sin archivo de física")
  end)
end)

test("characters: vidas por dificultad, stats y vistas", function()
  with_files(function()
    local h, b = Characters.require("heroe"), Characters.require("bicho")
    expect(Characters.lives(h, "easy") == 6, "easy")
    expect(Characters.lives(h, "hard") == 4, "sin hard usa normal")
    expect(Characters.stat(b, "hp", 1) == 3 and Characters.stat(b, "sight", 50) == 50, "stats")
    expect(Characters.has_view(h, "top") and not Characters.has_view(b, "top"), "vistas")
  end)
end)
