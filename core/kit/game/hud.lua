-- Marcador en coordenadas de pantalla (no le afecta la cámara).
--
-- Un marcador por jugador: los jugadores 1 y 2 en la barra de arriba
-- (izquierda y derecha); el 3 y el 4, en una barra abajo. Con vidas
-- compartidas, las vidas del grupo van en el centro de arriba.
--
-- Debajo, en pequeño y solo en los juegos que los usan (matamarcianos): las
-- bombas, el nivel del arma y el multiplicador de puntos.

local PlayerStats = require("core.kit.game.player_stats")
local Lighting = require("core.lighting")
local Text = require("core.text")
local Config = require("core.config")
local I18n = require("core.i18n")
local px = Config.px

local Hud = {}

-- Colores de cada jugador (sus vidas y su número).
local COLORS = { "COLOR_PINK", "COLOR_BLUE", "COLOR_GREEN", "COLOR_ORANGE" }

local function color(slot)
  return gfx[COLORS[(slot - 1) % #COLORS + 1]]
end

-- Alto de cada barra: el de una línea de texto con un margen (depende de
-- la fuente: core/text.lua). La iluminación no oscurece estas barras.
function Hud.height()
  return Text.line_height() + px(8)
end

-- Vidas: cuadraditos del alto de la letra.
local function lives_row(n, x, y, size, c, right_aligned)
  for i = 1, n do
    local gap = size + px(4)
    local lx = right_aligned and (x - i * gap) or (x + (i - 1) * gap)
    gfx.rect_fill(lx, y, size, size, c)
  end
end

function Hud.draw(stats)
  local many = #stats.players > 1
  local bar = Hud.height()
  local lh = Text.line_height()
  local icon = math.max(px(6), math.min(px(12), math.floor(lh * 0.6)))
  gfx.rect_fill(0, 0, usagi.GAME_W, bar, gfx.COLOR_BLACK, 0.6)
  Lighting.ui(0, 0, usagi.GAME_W, bar)   -- la luz no oscurece el marcador
  if #stats.players > 2 then
    gfx.rect_fill(0, usagi.GAME_H - bar, usagi.GAME_W, bar, gfx.COLOR_BLACK, 0.6)
    Lighting.ui(0, usagi.GAME_H - bar, usagi.GAME_W, bar)
  end

  for slot, p in ipairs(stats.players) do
    local right = slot % 2 == 0
    local y = slot <= 2 and px(4) or usagi.GAME_H - bar + px(4)
    local iy = y + math.floor((lh - icon) / 2)
    local label = (many and I18n.t("player_short", { n = slot }) or I18n.t("hud_score")) .. " " .. string.format("%06d", p.score)
    local c = p.out and gfx.COLOR_DARK_GRAY or gfx.COLOR_WHITE
    local w = Text.draw(label, right and usagi.GAME_W - px(8) or px(8), y, c, { align = right and "right" or "left" })
    if not stats.shared_lives and not p.out then
      if not many then
        lives_row(p.lives, usagi.GAME_W - px(8), iy, icon, color(slot), true)
      elseif right then
        lives_row(p.lives, usagi.GAME_W - px(16) - w, iy, icon, color(slot), true)
      else
        lives_row(p.lives, px(16) + w, iy, icon, color(slot), false)
      end
    end
  end

  -- Bombas, arma y multiplicador.
  local small = { size = "small" }
  local sh = Text.line_height(small)
  for slot, p in ipairs(stats.players) do
    local parts = {}
    if (p.bombs or 0) > 0 then table.insert(parts, I18n.t("hud_bombs", { n = p.bombs })) end
    if (p.max_power or 1) > 1 then table.insert(parts, I18n.t("hud_power", { n = p.power, max = p.max_power })) end
    if (p.chain or 1) > 1 then table.insert(parts, "x" .. p.chain) end
    if slot == 1 and (stats.coins or 0) > 0 then table.insert(parts, I18n.t("hud_coins", { n = stats.coins })) end
    if #parts > 0 and not p.out then
      local right = slot % 2 == 0
      local y = slot <= 2 and bar + px(2) or usagi.GAME_H - bar - sh - px(2)
      local text = table.concat(parts, "  ")
      local w, th = Text.measure(text, small)
      local x = right and usagi.GAME_W - px(8) - w or px(8)
      gfx.rect_fill(x - px(3), y - px(1), w + px(6), th + px(2), gfx.COLOR_BLACK, 0.5)
      Lighting.ui(x - px(3), y - px(1), w + px(6), th + px(2))
      Text.draw(text, x, y, (p.chain or 1) > 1 and gfx.COLOR_YELLOW or gfx.COLOR_LIGHT_GRAY, small)
    end
  end

  if stats.shared_lives then
    local n = PlayerStats.lives(stats, 1)
    lives_row(n, usagi.GAME_W / 2 - n * (icon + px(4)) / 2, px(4) + math.floor((lh - icon) / 2), icon, gfx.COLOR_PINK,
      false)
  end
end

return Hud
