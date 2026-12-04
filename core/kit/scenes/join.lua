-- Pantalla "¿Quién juega?" / "Elige personaje": entre el título y el nivel.
-- Sale si el juego admite más de un jugador (data/game.json: players.max > 1)
-- o si hay donde elegir: más de un personaje jugador o dibujos extra
-- ("players": {"sprites": [...]}, core/kit/game/unlocks.lua). Los dibujos
-- que aún no se han desbloqueado salen en silueta, con "???".
--
-- Cada fuente de entrada (game/controls.lua: dos mitades del teclado, un
-- mando cada uno con el Usagi parcheado, o "teclado o mando" de Usagi) se
-- une pulsando su botón de SALTAR. Ya dentro:
--   izquierda / derecha  cambia de personaje
--   disparar             el jugador 1 empieza la partida
-- Con un solo jugador, ya está dentro ("any") y empieza con saltar o disparar.
--
-- "any" (las acciones de Usagi: Z/X o cualquier mando) junta todos los
-- dispositivos, así que solo puede usarse si juega una persona: con el Usagi
-- oficial, para jugar varios hay que repartirse el teclado.

local Anim = require("core.anim")
local Controls = require("game.controls")
local Characters = require("core.characters")
local Config = require("core.config")
local Text = require("core.text")
local I18n = require("core.i18n")
local Unlocks = require("core.kit.game.unlocks")

local M = {}


-- Personajes jugadores que pueden salir en la vista del nivel elegido, y el
-- del inicio del nivel (el script con el que se juegan los dibujos extra).
local function characters_for(level)
  local ok, data = pcall(usagi.read_json, "levels/" .. tostring(level) .. ".json")
  local view = ok and data.view and data.view.mode or "side"
  local list = {}
  for _, id in ipairs(Characters.of_type("player")) do
    if Characters.has_view(Characters.require(id), view) then
      table.insert(list, id)
    end
  end
  local start = nil
  for _, o in ipairs(ok and data.objects or {}) do
    if o.type == "player" and o.character then start = start or o.character end
  end
  return list, start or list[1]
end

-- Las opciones del nivel (personajes y dibujos extra).
local function options_for(level)
  local chars, start = characters_for(level)
  return Unlocks.options(chars, Unlocks.entries(), State.save), start
end

-- ¿Hace falta la pantalla? (title.lua)
function M.needed(level)
  return Config.game().players.max > 1 or #options_for(level) > 1
end

-- Fuentes con las que unirse: las del teclado y mandos, y "any".
local function all_sources()
  local list = Controls.sources()
  table.insert(list, "any")
  return list
end

function M.init()
  local options, start = options_for(State.level_name)
  local single = Config.game().players.max == 1
  State.join = { members = {}, message = nil, options = options, start = start, single = single, anims = {} }
  if single then
    State.join.members[1] = { source = "any", choice = 1 }
  end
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
    local o = j.options[m.choice] or {}
    if o.locked then
      j.message = I18n.t("join_locked")
      return
    end
    members[i] = { source = m.source, character = o.character, sprite = o.sprite }
  end
  State.members = members
  SwitchScene("level")
end

function M.update(dt)
  local j = State.join
  for _, a in pairs(j.anims) do Anim.update(a, dt) end
  for _, source in ipairs(all_sources()) do
    local intent = Controls.read(source)
    local m = member_of(source)
    if not m then
      if intent.jump then try_join(source) end
    else
      local n = #j.options
      if n > 0 then
        if intent.left_pressed then m.choice = util.wrap(m.choice - 1, 1, n + 1); j.message = nil end
        if intent.right_pressed then m.choice = util.wrap(m.choice + 1, 1, n + 1); j.message = nil end
      end
      if m == j.members[1] and (intent.shoot_pressed or (j.single and intent.jump)) then
        return start()
      end
    end
  end
end

-- Lo que se ve de una opción: nombre, dibujo y caja.
local function look(j, o)
  local c = Characters.get(o.character or j.start or "")
  local sprite = o.sprite or (c and c.sprite)
  local name
  if o.locked then
    name = "???"
  elseif o.character then
    name = c and I18n.text(c.name) or "?"
  else
    name = I18n.text(Anim.name(sprite))
  end
  local size = c and Characters.size(c, sprite) or Anim.size(sprite) or { w = 32, h = 32 }
  return name, sprite, size, c
end

-- El dibujo de una opción, quieto, con los pies en (cx, foot).
local function draw_look(j, o, cx, foot)
  local _, sprite, size, c = look(j, o)
  if sprite and Anim.available(sprite) then
    local key = sprite
    if not j.anims[key] then
      j.anims[key] = Anim.new(sprite, Anim.start(sprite, Characters.anims(c or {}, sprite), "idle"))
    end
    Anim.draw(j.anims[key], cx - size.w / 2, foot - size.h, size.w, size.h, false,
      o.locked and gfx.COLOR_BLACK or nil)
  else
    local color = o.locked and gfx.COLOR_DARK_GRAY or (c and gfx["COLOR_" .. string.upper(c.color or "white")]) or gfx.COLOR_WHITE
    gfx.rect_fill(cx - size.w / 2, foot - size.h, size.w, size.h, color)
  end
end

function M.draw()
  local j = State.join
  local small = { size = "small" }
  local col, skip, pos = Text.column(Config.px(30))
  col(I18n.t(j.single and "choose_title" or "join_title"), gfx.COLOR_PINK, { size = "big" }, 16)

  if j.single then
    -- Un jugador: el dibujo grande en el centro y su nombre.
    local m = j.members[1]
    local o = j.options[m.choice] or {}
    -- Un recuadro detrás: la silueta (bloqueado) es negra.
    local top, h, w = pos(), Config.px(84), Config.px(120)
    gfx.rect_fill((usagi.GAME_W - w) / 2, top, w, h, gfx.COLOR_DARK_BLUE)
    draw_look(j, o, usagi.GAME_W / 2, top + h - Config.px(8))
    skip(84 + 10)
    local name = look(j, o)
    local arrows = #j.options > 1 and ("< " .. name .. " >") or name
    col(arrows, o.locked and gfx.COLOR_DARK_GRAY or gfx.COLOR_WHITE, nil, 2)
    col(o.locked and I18n.t("locked_hint") or nil, gfx.COLOR_LIGHT_GRAY, small, 12)
    skip(6)
    col(I18n.t("choose_help"), gfx.COLOR_LIGHT_GRAY, small, 12)
    local btn = input.mapping_for(input.BTN1) or "?"
    col(util.flash(usagi.elapsed, 2) and I18n.t("press_start", { btn = btn }) or nil, gfx.COLOR_PEACH)
  else
    local max = Config.game().players.max
    for slot = 1, max do
      local m = j.members[slot]
      if m then
        local o = j.options[m.choice] or {}
        local name = look(j, o)
        col(I18n.t("player_short", { n = slot }) .. ": < " .. name .. " >", o.locked and gfx.COLOR_DARK_GRAY or gfx.COLOR_WHITE, nil, 2)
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
  end
  if j.message then
    Text.centered(j.message, usagi.GAME_H - 8 - Text.line_height(small), gfx.COLOR_YELLOW, small)
  end
end

return M
