-- (core/kit: código de juego compartido por los juegos; ver docs/tecnica/kit.md.)
-- Inventario con objeto equipado (sigilo, estilo Metal Gear). Ver
-- docs/tecnica/sigilo.md.
--
-- Se activa con "inventory": {"enabled": true} en data/game.json o, en un
-- nivel, con "inventory": true / false (Config.inventory). Sin él, todo
-- sigue como siempre: las llaves abren solas y las raciones dan la vida al
-- momento.
--
-- Con inventario:
--   - los objetos son las llaves y tarjetas conseguidas (las habilidades
--     "key_*") y las RACIONES, que ya no se comen al cogerlas: se guardan;
--   - el botón de SALTAR (en la vista desde arriba, que no salta): pulsado un
--     momento, pasa al objeto siguiente; MANTENIDO medio segundo, USA el
--     equipado (una ración: una vida más ahora mismo). Un recuadro abajo a
--     la derecha enseña el equipado;
--   - una puerta con cerradura solo se abre con SU llave o tarjeta EQUIPADA
--     (si la llevas pero no la tienes puesta, lo avisa);
--   - una ración equipada se gasta sola cuando ibas a perder una vida.
--
-- Estado (solo datos): State.stats.inventory = { selected = nombre o nil,
-- rations = n }. Las llaves están en las habilidades (WorldPlay.owned): así
-- se guardan con el mundo.

local Text = require("core.text")
local Config = require("core.config")
local Lighting = require("core.lighting")
local WorldPlay = require("core.kit.game.world_play")
local I18n = require("core.i18n")

local Inventory = {}

local RATION = "ration"

-- ¿Hay inventario en este nivel? (Lo decide la escena al empezar el nivel.)
function Inventory.on()
  return State.level ~= nil and State.level.inventory == true
end

local function st()
  local stats = assert(State.stats)
  stats.inventory = stats.inventory or { selected = nil, rations = 0 }
  return stats.inventory
end

-- Los objetos, en orden: llaves y tarjetas (por nombre) y, si hay, raciones.
function Inventory.items()
  local list = WorldPlay.owned("key_")
  table.sort(list)
  if st().rations > 0 then table.insert(list, RATION) end
  return list
end

function Inventory.selected()
  return st().selected
end

-- Pasa al objeto siguiente (después del último, ninguno).
function Inventory.cycle()
  local list = Inventory.items()
  local s = st()
  local next_i = 1
  for i, name in ipairs(list) do
    if name == s.selected then next_i = i + 1 end
  end
  s.selected = list[next_i]
  sfx.play("select")
end

function Inventory.add_ration()
  local s = st()
  s.rations = s.rations + 1
end

function Inventory.rations()
  return st().rations
end

Inventory.USE_HOLD = 0.5   -- s manteniendo saltar para usar el objeto

-- Usar el objeto equipado. La ración: una vida más (sin pasar del máximo),
-- si te falta alguna. Devuelve true si se ha usado; si no, deja un aviso.
function Inventory.use(slot)
  local s = st()
  local stats = assert(State.stats)
  if s.selected == RATION and s.rations > 0 then
    local p = stats.players[slot or 1]
    local lives, max = stats.shared_lives and stats.shared.lives or p.lives,
      stats.shared_lives and stats.shared.max_lives or p.max_lives
    if lives >= max then
      Inventory.notice(I18n.t("notice_full_lives"))
      return false
    end
    if stats.shared_lives then stats.shared.lives = lives + 1 else p.lives = lives + 1 end
    s.rations = s.rations - 1
    if s.rations == 0 then s.selected = nil end
    Inventory.notice(I18n.t("notice_eat"))
    sfx.play("eat")
    return true
  end
  Inventory.notice(I18n.t(s.selected and "notice_cant_use" or "notice_nothing"))
  return false
end

function Inventory.notice(text)
  if State.level then State.level.notice = { text = text, t = 1.5 } end
end

-- Pulsar o mantener saltar (cada fotograma, con la intención del jugador):
-- al soltar tras una pulsación corta, el siguiente objeto; al llegar a
-- USE_HOLD s mantenido, usar (una vez por pulsación). hold = estado del
-- jugador ({t, used}), lo guarda la escena.
function Inventory.press(hold, intent, dt, slot)
  if intent.jump_held then
    hold.t = (hold.t or 0) + dt
    if hold.t >= Inventory.USE_HOLD and not hold.used then
      hold.used = true
      Inventory.use(slot)
    end
  elseif (hold.t or 0) > 0 then
    if not hold.used then Inventory.cycle() end
    hold.t, hold.used = 0, false
  end
end

-- Una puerta con cerradura `key` ("card1", "red"...): ¿se abre? Sin
-- inventario, basta con tener la llave; con él, tiene que estar equipada.
function Inventory.can_open(key)
  local name = "key_" .. key
  if not WorldPlay.has(name) then return false end
  return not Inventory.on() or st().selected == name
end

-- Un golpe que iba a quitar una vida: si está equipada una ración, se gasta
-- en su lugar. Devuelve true si la ración lo ha evitado.
function Inventory.absorb()
  if not Inventory.on() then return false end
  local s = st()
  if s.selected ~= RATION or s.rations <= 0 then return false end
  s.rations = s.rations - 1
  if s.rations == 0 then s.selected = nil end
  Inventory.notice(I18n.t("notice_ration_used"))
  return true
end

-- Nombre para mostrar (el "label" del objeto que la da, en elements.json).
function Inventory.label(name, elements)
  if name == RATION then return I18n.t("inv_ration", { n = st().rations }) end
  for _, def in pairs(elements and elements.objects or {}) do
    if def.pickup == "ability:" .. name then return I18n.text(def.label) or name end
  end
  return name
end

-- Recuadro del objeto equipado, abajo a la derecha.
function Inventory.draw(elements)
  if not Inventory.on() then return end
  local small = { size = "small" }
  local sel = st().selected
  local text = sel and Inventory.label(sel, elements) or I18n.t("inv_nothing")
  local w, h = Text.measure(text)
  local _, sh = Text.measure(I18n.t("inv_title"), small)
  local px = Config.px
  local bw = math.max(w, Text.measure(I18n.t("inv_title"), small)) + px(16)
  local bh = h + sh + px(12)
  local x, y = usagi.GAME_W - bw - px(8), usagi.GAME_H - bh - px(6)
  gfx.rect_fill(x, y, bw, bh, gfx.COLOR_BLACK, 0.7)
  gfx.rect(x, y, bw, bh, gfx.COLOR_DARK_GRAY)
  Lighting.ui(x, y, bw, bh)
  Text.draw(I18n.t("inv_title"), x + px(8), y + px(4), gfx.COLOR_LIGHT_GRAY, small)
  Text.draw(text, x + px(8), y + px(6) + sh, sel and gfx.COLOR_YELLOW or gfx.COLOR_DARK_GRAY)
end

return Inventory
