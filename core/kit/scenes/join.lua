-- Pantalla "¿Quién juega?": entre el título y el nivel, si el juego admite
-- más de un jugador (data/game.json: players.max > 1).
--
-- Cada fuente de entrada (game/controls.lua: dos mitades del teclado, un
-- mando cada uno con el Usagi parcheado, o "teclado o mando" de Usagi) se
-- une pulsando su botón de SALTAR. Ya dentro:
--   izquierda / derecha  cambia de personaje (los jugadores de esa vista)
--   disparar             el jugador 1 empieza la partida
--
-- "any" (las acciones de Usagi: Z/X o cualquier mando) junta todos los
-- dispositivos, así que solo puede usarse si juega una persona: con el Usagi
-- oficial, para jugar varios hay que repartirse el teclado.

local Controls = require("game.controls")
local Characters = require("core.characters")
local Config = require("core.config")
local Text = require("core.text")
local I18n = require("core.i18n")

local M = {}


-- Personajes jugadores que pueden salir en la vista del nivel elegido.
local function characters_for(level)
  local ok, data = pcall(usagi.read_json, "levels/" .. level .. ".json")
  local view = ok and data.view and data.view.mode or "side"
  local list = {}
  for _, id in ipairs(Characters.of_type("player")) do
    if Characters.has_view(Characters.require(id), view) then
      table.insert(list, id)
    end
  end
  return list
end

-- Fuentes con las que unirse: las del teclado y mandos, y "any".
local function all_sources()
  local list = Controls.sources()
  table.insert(list, "any")
  return list
end

function M.init()
  State.join = { members = {}, message = nil, chars = characters_for(State.level_name) }
end

function M.close()
  State.join = nil
end

local function member_of(source)
  for _, m in ipairs(State.join.members) do
    if m.source == source then return m end
  end
  return nil
end

local function try_join(source)
  local j = State.join
  local max = Config.game().players.max
  if #j.members >= max then
    j.message = I18n.t("join_full", { n = max })
    return
  end
  local uses_any = member_of("any") ~= nil
  if (source == "any" and #j.members > 0) or (source ~= "any" and uses_any) then
    j.message = I18n.t("join_split")
    return
  end
  table.insert(j.members, { source = source, choice = 1 })
  j.message = nil
end

local function start()
  local j = State.join
  local members = {}
  for i, m in ipairs(j.members) do
    members[i] = { source = m.source, character = j.chars[m.choice] }
  end
  State.members = members
  SwitchScene("level")
end

function M.update(_dt)
  local j = State.join
  for _, source in ipairs(all_sources()) do
    local intent = Controls.read(source)
    local m = member_of(source)
    if not m then
      if intent.jump then try_join(source) end
    else
      if #j.chars > 0 then
        if intent.left_pressed then m.choice = util.wrap(m.choice - 1, 1, #j.chars + 1) end
        if intent.right_pressed then m.choice = util.wrap(m.choice + 1, 1, #j.chars + 1) end
      end
      if intent.shoot_pressed and m == j.members[1] then
        return start()
      end
    end
  end
end

function M.draw()
  local j = State.join
  local small = { size = "small" }
  local col, skip = Text.column(Config.px(30))
  col(I18n.t("join_title"), gfx.COLOR_PINK, { size = "big" }, 16)
  local max = Config.game().players.max
  for slot = 1, max do
    local m = j.members[slot]
    if m then
      local c = Characters.get(j.chars[m.choice] or "")
      local name = c and I18n.text(c.name) or "?"
      col(I18n.t("player_short", { n = slot }) .. ": < " .. name .. " >", gfx.COLOR_WHITE, nil, 2)
      col(Controls.label(m.source), gfx.COLOR_LIGHT_GRAY, small, 10)
    else
      col(I18n.t("join_press", { n = slot }), gfx.COLOR_DARK_GRAY, nil, 2)
      col(nil, nil, small, 10)
    end
  end

  skip(4)
  col(I18n.t("join_help1"), gfx.COLOR_LIGHT_GRAY, small)
  col(I18n.t("join_help2"), gfx.COLOR_LIGHT_GRAY, small)
  col(I18n.t("join_help3"), gfx.COLOR_LIGHT_GRAY, small, 12)
  col(j.members[1] and util.flash(usagi.elapsed, 2) and I18n.t("join_start") or nil, gfx.COLOR_PEACH)
  if j.message then
    Text.centered(j.message, usagi.GAME_H - 8 - Text.line_height(small), gfx.COLOR_YELLOW, small)
  end
end

return M
