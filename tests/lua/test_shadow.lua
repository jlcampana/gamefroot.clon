---@diagnostic disable: duplicate-set-field, need-check-nil
-- (Sustituye usagi.read_json y gfx.* a propósito, y las configuraciones de
-- las pruebas no son nil: los avisos no aplican aquí.)
-- core/shadow.lua: tamaño automático y manual, encogerse en el aire, elipse,
-- suelo bajo un salto y dibujo.

local Shadow = require("core.shadow")
local Characters = require("core.characters")
local H = require("helpers")

local function char(shadow, w, h)
  return { size = { w = w or 40, h = h or 100 }, shadow = shadow }
end

test("shadow: sin campo o con style none no hay sombra", function()
  expect(Shadow.resolve(char(nil), "side") == nil, "sin campo")
  expect(Shadow.resolve(char({ style = "none" }), "side") == nil, "none")
end)

test("shadow: tamaño automático desde la huella del sprite o la caja", function()
  local s = Shadow.resolve(char({ style = "alpha" }), "side", 36)
  expect(s.w == 36 and s.h == 9, "huella 36 -> alto 25 % = 9, obtenido " .. s.w .. "x" .. s.h)
  local box = Shadow.resolve(char({ style = "alpha" }, 40), "side", nil)
  near(box.w, 36, 0.01, "sin sprite: 90 % de la caja")
  local top = Shadow.resolve(char({ style = "alpha" }), "top", 20)
  expect(top.h == 10 and not top.shrink, "top: alto 50 % y sin encoger")
  local big = Shadow.resolve(char({ style = "alpha" }), "side", 200)
  expect(big.h == 16, "alto máximo 16")
  local tiny = Shadow.resolve(char({ style = "alpha" }), "side", 6)
  expect(tiny.h == 4, "alto mínimo 4")
end)

test("shadow: tamaño manual en fracción de la caja", function()
  local s = Shadow.resolve(char({ style = "pattern", size = "manual", width = 0.5, height = 6,
    offset_x = 3, offset_y = 1, opacity = 0.7 }, 60), "side", 99)
  expect(s.w == 30 and s.h == 6 and s.ox == 3 and s.oy == 1, "manual ignora la huella")
  expect(s.style == "pattern" and s.opacity == 0.7, "estilo y opacidad")
end)

test("shadow: más pequeña y clara cuanto más alto", function()
  local s = Shadow.resolve(char({ style = "alpha" }), "side", 40)
  expect(Shadow.scale(s, 0) == 1, "en el suelo, tamaño completo")
  local mid = Shadow.scale(s, Shadow.FADE_HEIGHT / 2)
  expect(mid < 1 and mid > Shadow.MIN_SCALE, "a media altura, intermedia: " .. mid)
  expect(Shadow.scale(s, 10000) == Shadow.MIN_SCALE, "muy alto, el mínimo")
  local fixed = Shadow.resolve(char({ style = "alpha", shrink_in_air = false }), "side", 40)
  expect(Shadow.scale(fixed, 100) == 1, "shrink_in_air = false")
end)

test("shadow: filas de la elipse simétricas y más anchas en el centro", function()
  local rows = Shadow.rows(20, 6)
  expect(#rows == 6, "una fila por px de alto")
  for i = 1, 3 do
    expect(rows[i].width == rows[7 - i].width, "simétrica")
    expect(rows[i].dx == (20 - rows[i].width) // 2, "centrada")
  end
  expect(rows[1].width < rows[3].width and rows[3].width <= 20, "más ancha en el centro")
end)

test("shadow: suelo bajo un salto (baldosas, plataformas y agujero)", function()
  local lv = H.map({
    "........",
    "........",
    "........",
    "....####",
  })
  expect(Shadow.ground(lv, 5 * H.TS, H.TS) == 3 * H.TS, "baldosa")
  expect(Shadow.ground(lv, 1 * H.TS, H.TS) == nil, "agujero")
  local level = { platforms = { { x = 0, y = 300, w = 100, h = 10 }, { x = 0, y = 200, w = 50, h = 10 } } }
  expect(Shadow.ground(level, 20, 100) == 200, "la plataforma más alta por debajo")
  expect(Shadow.ground(level, 70, 100) == 300, "solo la que está debajo")
  expect(Shadow.ground(level, 20, 250) == 300, "no la que está por encima")
end)

test("shadow: se dibuja en el suelo, no bajo los pies, al saltar", function()
  local real_read = usagi.read_json
  usagi.read_json = function(path)
    if path == "characters/heroe.json" then
      return { type = "player", size = { w = 40, h = 100 }, shadow = { style = "alpha" } }
    end
    error("no existe: " .. path)
  end
  Characters._reset()
  Shadow._reset()
  local ys = {}
  rawset(gfx, "rect_fill", function(_, y) table.insert(ys, y) end)
  local ok, err = pcall(function()
    local level = { platforms = { { x = 0, y = 300, w = 400, h = 10 } } }
    local body = { kind = "heroe", x = 100, y = 100, w = 40, h = 100, on_ground = false }
    local cam = { x = 0, y = 0 }
    Shadow.draw(body, "side", level, cam)
    expect(#ys > 0, "dibuja filas")
    local s = Shadow.config("heroe", "side")
    expect(ys[1] >= 300 - s.h and ys[#ys] <= 300 + s.h, "en el suelo (y=300), no en los pies (y=200): " .. ys[1])
    ys = {}
    body.x = 1000  -- sin plataforma debajo
    Shadow.draw(body, "side", level, cam)
    expect(#ys == 0, "encima de un agujero no hay sombra")
  end)
  rawset(gfx, "rect_fill", nil)
  usagi.read_json = real_read
  Characters._reset()
  Shadow._reset()
  if not ok then error(err, 0) end
end)
