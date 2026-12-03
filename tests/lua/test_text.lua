---@diagnostic disable: duplicate-set-field
-- core/text.lua: tamaños, medidas con la fuente principal y con una extra,
-- líneas que caben en un ancho y columnas de menú. Las fuentes son de
-- mentira: la principal mide 5 px por letra y 12 de alto; la extra
-- ("grande"), 8 px por letra y 20 de alto.

local Text = require("core.text")
local Config = require("core.config")

local function setup(game)
  Config._reset()
  Text._reset()
  ---@return integer, integer
  usagi.measure_text = function(s) return 5 * utf8.len(s), 12 end
  local glyphs = { ["32"] = { x = 0, y = 0, w = 0, h = 0, advance = 8, ox = 0, oy = 0 } }
  for cp = 33, 126 do glyphs[tostring(cp)] = { x = 0, y = 0, w = 6, h = 16, advance = 8, ox = 1, oy = 2 } end
  ---@return table
  usagi.read_json = function(path)
    if path == "game.json" then return game or {} end
    if path == "fonts.json" then return { grande = { x = 0, y = 500, line_height = 20, glyphs = glyphs } } end
    error("no existe " .. path)
  end
end

test("text: tamaños sobre la escala del juego", function()
  setup()
  expect(Text.scale("small") == 1 and Text.scale() == 2 and Text.scale("big") == 3 and Text.scale("title") == 4,
    "escala 2 (la de Usagi): 1, 2, 3, 4")
  setup({ font = { scale = 1 } })
  expect(Text.scale("small") == 1 and Text.scale() == 1 and Text.scale("big") == 2 and Text.scale("title") == 2,
    "escala 1 (una fuente grande): 1, 1, 2, 2")
end)

test("text: medir con la fuente principal y con una extra", function()
  setup()
  local w, h = Text.measure("Hola")
  expect(w == 40 and h == 24, "principal a escala 2: 4 letras x 5 x 2, alto 12 x 2")
  w, h = Text.measure("Hola", { font = "grande", scale = 1 })
  expect(w == 32 and h == 20, "extra: 4 x 8, alto 20")
  w = Text.measure("ñandú", { font = "grande", scale = 1 })
  expect(w == 40, "una letra que no está cuenta como un espacio (y se cuenta por letras, no bytes)")
end)

test("text: los títulos usan la fuente de los títulos", function()
  setup({ font = { scale = 2, title = "grande" } })
  local _, h = Text.measure("FIN", { size = "title" })
  expect(h == 40, "extra (20 px): el doble de una línea normal (12 x 2 = 24, x 2 = 48) -> escala 48 // 20 = 2")
  setup({ font = { scale = 2 } })
  _, h = Text.measure("FIN", { size = "title" })
  expect(h == 48, "sin fuente de títulos: la principal (12) x 4")
end)

test("text: partir en líneas por píxeles", function()
  setup()
  local lines = Text.wrap("uno dos tres cuatro", 80)  -- 10 px por letra
  expect(#lines == 3 and lines[1] == "uno dos" and lines[2] == "tres" and lines[3] == "cuatro",
    table.concat(lines, " | "))
  lines = Text.wrap("supercalifragilistico", 40)
  expect(#lines == 1, "una palabra más larga que la línea va sola")
end)

test("text: columna de menú", function()
  setup()
  local ys = {}
  Text.centered = function(_s, y) table.insert(ys, y) end
  local line, skip = Text.column(10)
  line("A", 1)
  line("B", 1, { size = "small" }, 0)
  skip(5)
  line("C", 1)
  package.loaded["core.text"] = nil
  Text = require("core.text")
  expect(ys[1] == 10 and ys[2] == 10 + 24 + 4 and ys[3] == 38 + 12 + 5, table.concat(ys, ", "))
end)

test("text: Config.px escala los huecos de Text.column con screen.pixel_scale", function()
  setup({ screen = { pixel_scale = 3 } })
  expect(Config.px(4) == 12, "px(4) = 12 con pixel_scale 3")
  local line, skip, pos = Text.column(0)
  line("A", 1)
  skip(10)
  expect(pos() == Text.line_height() + 12 + 30, "un hueco de 4 y uno de 10, por 3: " .. pos())
  setup()
  expect(Config.px(4) == 4, "sin screen.pixel_scale, px(n) = n")
end)
