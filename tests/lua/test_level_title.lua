-- core/kit/game/level_title.lua: el título del nivel al empezar.

local LevelTitle = require("core.kit.game.level_title")

test("level_title: solo si el nivel lo pide y tiene nombre", function()
  expect(LevelTitle.start({ name = "El prado", show_title = true }) == LevelTitle.TIME, "con show_title y nombre")
  expect(LevelTitle.start({ name = "El prado" }) == nil, "sin show_title, no")
  expect(LevelTitle.start({ name = "", show_title = true }) == nil, "sin nombre, no")
end)

test("level_title: se ve unos segundos y se desvanece al final", function()
  local g = { title_t = LevelTitle.start({ name = "El prado", show_title = true }) }
  LevelTitle.update(g, 1)
  expect(g.title_t and LevelTitle.alpha(g.title_t) == 1, "al principio, entero")
  LevelTitle.update(g, LevelTitle.TIME - 1 - LevelTitle.FADE / 2)
  local a = LevelTitle.alpha(g.title_t)
  expect(a > 0.4 and a < 0.6, "a mitad del desvanecido, a medias: " .. a)
  LevelTitle.update(g, 1)
  expect(g.title_t == nil, "y luego desaparece")
end)
