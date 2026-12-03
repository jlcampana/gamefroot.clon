-- core/kit/scenes/credits.lua: dónde va cada línea de los créditos y cuándo
-- terminan de pasar.

local Credits = require("core.kit.scenes.credits")

local DEF = { speed = 40, lines = { { text = "KIKO", size = "title", gap = 20 }, { text = "" }, { text = "Fin" } } }
local function lh(size) return size == "title" and 30 or 10 end

test("credits: cada línea, debajo de la anterior (alto + 4 + gap, a escala)", function()
  local lines, total = Credits.layout(DEF, lh, 1)
  expect(lines[1].y == 0 and lines[2].y == 54 and lines[3].y == 68, "y: 0, 30+4+20, +10+4")
  expect(total == 82, "alto total: " .. total)
  local _, total3 = Credits.layout(DEF, lh, 3)
  expect(total3 == 30 + 10 + 10 + (24 + 4 + 4) * 3, "a escala 3, los huecos x3: " .. total3)
end)

test("credits: suben a su velocidad (x4 con el botón) y terminan al salir por arriba", function()
  local st = { y = 100, done = false }
  Credits.advance(st, DEF, 82, 1, false, 1)
  expect(st.y == 60 and not st.done, "40 px en 1 s")
  Credits.advance(st, DEF, 82, 0.5, true, 1)
  expect(st.y == -20 and not st.done, "con el botón, 160 px/s")
  Credits.advance(st, DEF, 82, 2, false, 1)
  expect(st.done, "la última línea ya ha salido")
end)
