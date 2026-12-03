-- core/lighting.lua: ambientes, parpadeo, luces en pantalla (recorte,
-- máximo y orden por cercanía) y la fórmula del shader.

local Lighting = require("core.lighting")

local cam = { x = 1000, y = 0 }

test("lighting: ambientes predefinidos y a medida", function()
  local c, s = Lighting.ambient({ ambient = { preset = "night" } })
  expect(s == 0.35 and math.abs(c[3] - 180 / 255) < 1e-9, "noche")
  c, s = Lighting.ambient(nil)
  expect(s == 1 and c[1] == 1, "sin iluminación: día")
  c, s = Lighting.ambient({ ambient = { preset = "custom", color = { 255, 0, 0 }, strength = 0.5 } })
  expect(s == 0.5 and c[1] == 1 and c[2] == 0, "a medida")
end)

test("lighting: parpadeo entre 1 - flicker y 1", function()
  for t = 0, 3, 0.07 do
    local f = Lighting.flicker(0.2, t, 1)
    expect(f >= 0.8 - 1e-9 and f <= 1 + 1e-9, "fuera de rango: " .. f)
  end
  expect(Lighting.flicker(0, 1, 1) == 1 and Lighting.flicker(nil, 1, 1) == 1, "sin parpadeo")
end)

test("lighting: a pantalla, sin las de fuera, máximo y las más cercanas", function()
  local lights = {}
  for i = 1, 20 do
    table.insert(lights, { x = 1000 + i * 30, y = 180, radius = 50 })
  end
  table.insert(lights, { x = 5000, y = 180, radius = 50 })                -- fuera de pantalla
  table.insert(lights, { id = "apagada", x = 1320, y = 180, radius = 50 })
  local list = Lighting.collect({ lights = lights }, {}, cam, 0, 640, 360, { apagada = true })
  expect(#list == Lighting.MAX, "como mucho " .. Lighting.MAX .. ": " .. #list)
  expect(list[1].x == 330 - 30 or list[1].x == 330, "la más cercana al centro primero: " .. list[1].x)
  for _, l in ipairs(list) do
    expect(l.x ~= 4000 and l.x ~= 320, "sin las de fuera ni las apagadas")
  end
  local body = { x = 1100, y = 100, w = 20, h = 40, light = { radius = 80, offset_y = -10 } }
  local held = Lighting.collect({}, { body }, cam, 0, 640, 360)
  expect(#held == 1 and held[1].x == 110 and held[1].y == 110, "la luz sigue al personaje")
end)

test("lighting: la fórmula (caída, foco, tope en 1)", function()
  local amb, s = Lighting.ambient({ ambient = { preset = "dark" } })
  local point = Lighting.collect({ lights = { { x = 1100, y = 100, radius = 100 } } }, {}, cam, 0, 640, 360)
  local center = Lighting.factor(amb, s, point, 100, 100)
  local half = Lighting.factor(amb, s, point, 150, 100)
  local out = Lighting.factor(amb, s, point, 300, 100)
  expect(center[1] == 1, "en el centro, a tope (y no más de 1)")
  expect(math.abs(half[1] - (40 / 255 * 0.08 + 0.25)) < 1e-6, "a media distancia, (1 - 0.5)^2 = 0.25 más el ambiente")
  expect(math.abs(out[1] - 40 / 255 * 0.08) < 1e-9, "fuera, solo el ambiente")
  local spot = Lighting.collect({ lights = { { type = "spot", x = 1100, y = 100, radius = 200, direction = 0,
    cone = 40, softness = 0 } } }, {}, cam, 0, 640, 360)
  local front = Lighting.factor(amb, s, spot, 180, 100)
  local back = Lighting.factor(amb, s, spot, 20, 100)
  expect(front[1] > 0.3 and back[1] < 0.02, "el foco ilumina delante (dirección 0° = derecha) y no detrás")
end)
