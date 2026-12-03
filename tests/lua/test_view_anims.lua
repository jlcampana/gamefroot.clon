---@diagnostic disable: duplicate-set-field
-- core/anim.lua: animaciones por dirección en la vista desde arriba
-- (Anim.dir_of, Anim.pick). El sprite es de mentira: "explorador" tiene
-- run, run_up, idle e idle_down; "viejo" solo run e idle.

local Anim = require("core.anim")

local function setup()
  local sprites = {
    explorador = { cell = 32, anchor_x = 16, foot_y = 32,
                   anims = { run = { frames = { 1 } }, run_up = { frames = { 2 } }, idle = { frames = { 3 } },
                             idle_down = { frames = { 4 } }, andar_arriba = { frames = { 5 } } } },
    viejo = { cell = 32, anchor_x = 16, foot_y = 32, anims = { run = { frames = { 1 } }, idle = { frames = { 2 } } } },
  }
  ---@return table
  usagi.read_json = function(path)
    local name = path:match("anims/(.+)%.json")
    if name and sprites[name] then return sprites[name] end
    error("no existe " .. path)
  end
end

test("view anims: dirección de un movimiento", function()
  expect(Anim.dir_of(0, -1) == "up" and Anim.dir_of(0.2, 1) == "down", "arriba y abajo")
  expect(Anim.dir_of(1, 0.5) == nil and Anim.dir_of(0, 0) == nil, "de lado o quieto: sin dirección")
end)

test("view anims: con dirección si el sprite la tiene; si no, la de siempre", function()
  setup()
  expect(Anim.pick("explorador", {}, "run", "up") == "run_up", "run_up existe")
  expect(Anim.pick("explorador", {}, "run", "down") == "run", "run_down no: run")
  expect(Anim.pick("explorador", {}, "idle", "down") == "idle_down", "idle_down")
  expect(Anim.pick("explorador", {}, "run", nil) == "run", "de lado: run")
  expect(Anim.pick("viejo", {}, "run", "up") == "run", "un sprite sin direcciones no cambia")
  expect(Anim.pick("explorador", { run_up = "andar_arriba", run = "run" }, "run", "up") == "andar_arriba",
    "el mapa pose -> animación del personaje vale también para las poses con dirección")
end)
