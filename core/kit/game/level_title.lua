-- (core/kit: código de juego compartido por los juegos; ver docs/tecnica/kit.md.)
-- El título del nivel al empezar: el "name" del nivel (el campo "Título" del
-- editor de niveles) en letras grandes en el centro de la pantalla, unos
-- segundos, y se desvanece. Solo si el nivel lo pide:
--   { "name": "El prado", "show_title": true, ... }
-- En un mundo de salas sale al entrar en cada sala que lo pida.
--
-- Estado: State.level.title_t = segundos que le quedan (nil = no se ve).
-- El juego no se para mientras se ve. Durante una cinemática (la del
-- principio del nivel, "on_start") ni se ve ni corre: sale al acabar.

local Text = require("core.text")
local Lighting = require("core.lighting")
local Config = require("core.config")
local I18n = require("core.i18n")

local LevelTitle = {}

LevelTitle.TIME = 2.5   -- segundos en pantalla
LevelTitle.FADE = 0.6   -- de ellos, los del final se desvanece

-- Al empezar el nivel: los segundos que se verá, o nil.
function LevelTitle.start(level_data)
  if level_data.show_title and (I18n.text(level_data.name) or "") ~= "" then
    return LevelTitle.TIME
  end
  return nil
end

function LevelTitle.update(g, dt)
  if g.title_t then
    g.title_t = g.title_t - dt
    if g.title_t <= 0 then g.title_t = nil end
  end
end

-- Lo que se ve: 1 mientras está entero; baja a 0 al final.
function LevelTitle.alpha(t)
  return util.clamp(t / LevelTitle.FADE, 0, 1)
end

function LevelTitle.draw(g, level_data)
  if not g.title_t then return end
  local a = LevelTitle.alpha(g.title_t)
  local big = { size = "title", alpha = a }
  local lines = Text.wrap(I18n.text(level_data.name), usagi.GAME_W - Config.px(48), big)
  local lh = Text.line_height(big)
  local h = lh * #lines + Config.px(16)
  local y = math.floor(usagi.GAME_H * 0.3)
  gfx.rect_fill(0, y - Config.px(8), usagi.GAME_W, h, gfx.COLOR_BLACK, 0.55 * a)
  Lighting.ui(0, y - Config.px(8), usagi.GAME_W, h)
  for i, line in ipairs(lines) do
    Text.centered(line, y + (i - 1) * lh, gfx.COLOR_WHITE, big)
  end
end

return LevelTitle
