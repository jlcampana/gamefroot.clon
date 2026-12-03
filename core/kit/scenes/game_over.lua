-- Resultado de la partida. El récord es del grupo (la suma de los puntos
-- de todos los jugadores); con varios, también los de cada uno.

local PlayerStats = require("core.kit.game.player_stats")
local Text = require("core.text")
local I18n = require("core.i18n")

local M = {}


function M.init()
  local total = PlayerStats.total_score(State.stats)
  if total > State.save.best then
    State.save.best = total
    usagi.save(State.save)
  end
end

function M.update(_dt)
  if input.pressed(input.BTN1) then
    SwitchScene("title")
  end
end

function M.draw()
  local col, skip = Text.column(math.floor(usagi.GAME_H * 0.25))
  if State.result == "clear" then
    col(I18n.t("stage_clear"), gfx.COLOR_GREEN, { size = "title" }, 30)
  else
    col(I18n.t("game_over"), gfx.COLOR_RED, { size = "title" }, 30)
  end
  col(I18n.t("score", { n = PlayerStats.total_score(State.stats) }), gfx.COLOR_WHITE, nil, 8)
  col(I18n.t("best", { n = State.save.best }), gfx.COLOR_LIGHT_GRAY, nil, 8)
  if #State.stats.players > 1 then
    local parts = {}
    for slot, p in ipairs(State.stats.players) do
      table.insert(parts, I18n.t("player_short", { n = slot }) .. " " .. p.score)
    end
    col(table.concat(parts, "   "), gfx.COLOR_LIGHT_GRAY, nil, 8)
  end
  skip(30)
  local btn = input.mapping_for(input.BTN1) or "?"
  col(I18n.t("back_to_title", { btn = btn }), gfx.COLOR_PEACH)
end

return M
