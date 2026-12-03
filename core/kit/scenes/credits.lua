-- Créditos: el texto sube por la pantalla, como al final de una película.
-- Se llega con "next": "scene:credits" en el último nivel (core/kit/scenes/
-- level.lua). Al terminar (o al pulsar BTN1 cuando ya han pasado), la
-- pantalla del resultado, como al completar un nivel sin "next".
--
-- data/credits.json:
--   { "music": "final",           pista (sin ella, sigue la que sonaba)
--     "speed": 40,                px/s a escala 1 (va por Config.px); BTN1
--                                 mantenido, x4
--     "lines": [ {"text": "KIKO", "size": "title", "color": "pink", "gap": 20},
--                {"text": "Dibujos: ..."},
--                {"text": ""} ],  una línea vacía = un hueco
--     "end": "FIN" }              lo último, quieto en el centro
--
-- size: small | normal | big | title (core/text.lua); color: el nombre de un
-- color de Usagi (gfx.COLOR_<NOMBRE>); gap: px de más debajo (a escala 1).
-- Estado en State.credits = { y, done } (solo datos).

local Config = require("core.config")
local Music = require("core.kit.game.music")
local Text = require("core.text")
local I18n = require("core.i18n")

local M = {}

local function load()
  local ok, def = pcall(usagi.read_json, "credits.json")
  return ok and def or { lines = { { text = "FIN", size = "title" } } }
end

-- Dónde va cada línea, desde arriba del texto (y = 0), y el alto total. Es
-- lógica pura (sin gfx): la usan las pruebas. line_height(size) = el alto
-- de una línea de ese tamaño; k = Config.px(1).
function M.layout(def, line_height, k)
  local out, y = {}, 0
  for _, l in ipairs(def.lines or {}) do
    local size = l.size or "normal"
    table.insert(out, { text = I18n.text(l.text) or "", size = size, color = l.color, y = y })
    y = y + line_height(size) + (4 + (l.gap or 0)) * k
  end
  return out, y
end

-- Avanza: la parte de arriba del texto está en State.credits.y (en pantalla)
-- y sube. Termina cuando la última línea ha salido por arriba.
function M.advance(st, def, total_h, dt, fast, k)
  local speed = (def.speed or 40) * k * (fast and 4 or 1)
  st.y = st.y - speed * dt
  if st.y + total_h < 0 then st.done = true end
end

function M.init()
  local def = load()
  State.credits = { y = usagi.GAME_H, done = false }
  if def.music then Music.play(def.music) end
end

local function sizes(size)
  return Text.line_height({ size = size })
end

local function finish()
  State.result = "clear"
  SwitchScene("game_over")
end

function M.update(dt)
  local st = State.credits
  local def = load()
  local _, total = M.layout(def, sizes, Config.px(1))
  if st.done then
    if input.pressed(input.BTN1) then finish() end
    return
  end
  M.advance(st, def, total, dt, input.held(input.BTN1), Config.px(1))
end

function M.draw()
  local st = State.credits
  local def = load()
  local lines = M.layout(def, sizes, Config.px(1))
  for _, l in ipairs(lines) do
    local y = st.y + l.y
    local h = sizes(l.size)
    if l.text ~= "" and y > -h and y < usagi.GAME_H then
      local color = l.color and gfx["COLOR_" .. string.upper(l.color)] or gfx.COLOR_WHITE
      Text.centered(l.text, y, color, { size = l.size })
    end
  end
  if st.done then
    local title = { size = "title" }
    Text.centered(I18n.text(def["end"]) or I18n.t("the_end"), (usagi.GAME_H - Text.line_height(title)) / 2, gfx.COLOR_YELLOW, title)
    local btn = input.mapping_for(input.BTN1) or "?"
    if util.flash(usagi.elapsed, 2) then
      Text.centered(I18n.t("credits_next", { btn = btn }), usagi.GAME_H - Config.px(40), gfx.COLOR_PEACH)
    end
  end
end

return M
