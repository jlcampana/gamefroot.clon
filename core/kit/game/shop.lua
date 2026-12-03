-- (core/kit: código de juego compartido por los juegos; ver docs/tecnica/kit.md.)
-- Tiendas: un VENDEDOR (un objeto del nivel con "shop": true en
-- elements.json) vende objetos a cambio de MONEDAS (pickup "coin";
-- State.stats.coins, del grupo). Ver docs/tecnica/tiendas.md.
--
-- En el nivel, el vendedor lleva su lista:
--   { "type": "shop", "x": 600, "y": 352,
--     "items": [ {"item": "map", "price": 10},
--                {"item": "life", "price": 5},
--                {"item": "ability:key_red", "price": 20, "once": true} ] }
-- "item" es lo mismo que el "pickup" de un objeto (game/pickups.lua: map,
-- compass, life, power, bomb, ability:<x>...), así que se puede vender
-- cualquier cosa que se pueda coger. "once": solo se vende una vez (en la
-- partida); el mapa, la brújula y las habilidades se venden una vez siempre
-- (no tiene sentido comprarlos dos veces).
--
-- Al tocar al vendedor sale "ARRIBA: tienda". Dentro (el juego se para):
-- arriba/abajo elige, SALTAR compra, DISPARAR (o el botón del mapa) sale.
--
-- Estado: State.level.shop = { obj (índice del vendedor), sel } mientras
-- está abierta; lo vendido "una vez", en State.stats.sold[clave] = true.

local Text = require("core.text")
local Config = require("core.config")
local Lighting = require("core.lighting")
local Group = require("core.group")
local PlayerStats = require("core.kit.game.player_stats")
local Pickups = require("core.kit.game.pickups")
local WorldPlay = require("core.kit.game.world_play")
local I18n = require("core.i18n")

local Shop = {}

local SMALL = { size = "small" }

-- ¿Se vende una sola vez? (El mapa, la brújula y las habilidades siempre.)
local function once(entry)
  local it = entry.item or ""
  return entry.once == true or it == "map" or it == "compass" or it:sub(1, 8) == "ability:"
end

-- Clave de "ya vendido" (por nivel y vendedor).
local function sold_key(level_name, obj_index, entry)
  return level_name .. ":" .. obj_index .. ":" .. tostring(entry.item)
end

-- ¿Se puede comprar? Devuelve true, o false y el motivo ("agotado",
-- "ya lo tienes", "faltan monedas"). Función pura salvo por State.
function Shop.can_buy(stats, level_name, obj_index, entry)
  stats.sold = stats.sold or {}
  if once(entry) and stats.sold[sold_key(level_name, obj_index, entry)] then return false, I18n.t("shop_sold_out") end
  local it = entry.item or ""
  if it:sub(1, 8) == "ability:" and WorldPlay.has(it:sub(9)) then return false, I18n.t("shop_owned") end
  if (stats.coins or 0) < (entry.price or 0) then return false, I18n.t("shop_no_coins") end
  return true
end

-- Compra: cobra, apunta lo vendido y da el objeto (Pickups.give). Devuelve
-- true o false y el motivo.
function Shop.buy(g, lv, obj_index, entry, label)
  local ok, why = Shop.can_buy(State.stats, lv.name, obj_index, entry)
  if not ok then return false, why end
  PlayerStats.spend_coins(State.stats, entry.price or 0)
  if once(entry) then State.stats.sold[sold_key(lv.name, obj_index, entry)] = true end
  Pickups.give(g, lv, entry.item, label)
  return true
end

-- El vendedor que toca algún jugador (índice en el nivel), o nil.
local function touching(g, lv)
  local defs = lv.elements.objects or {}
  for i, o in ipairs(lv.data.objects or {}) do
    local def = defs[o.type]
    if def and def.shop then
      local box = { x = o.x - (def.w or 64) / 2, y = o.y - (def.h or 80), w = def.w or 64, h = def.h or 80 }
      for _, p in ipairs(Group.active(g.players)) do
        if util.rect_overlap(p, box) then return i end
      end
    end
  end
  return nil
end

-- Nombre de un artículo: el "label" del objeto que lo da en elements.json.
function Shop.label(lv, item)
  local names = { map = "item_map", compass = "item_compass", life = "item_life", power = "item_power",
                  bomb = "item_bomb" }
  if names[item] then return I18n.t(names[item]) end
  for _, def in pairs(lv.elements.objects or {}) do
    if def.pickup == item then return I18n.text(def.label) or item end
  end
  return item
end

-- Cada fotograma: abrir con ARRIBA junto al vendedor; dentro, elegir,
-- comprar y salir. Devuelve true mientras está abierta (el juego se para).
function Shop.update(g, lv, intents)
  if not g.shop then
    g.shop_hint = touching(g, lv)
    if g.shop_hint then
      for _, it in pairs(intents) do
        if it.up_pressed then
          g.shop = { obj = g.shop_hint, sel = 1, msg = nil }
          sfx.play("shop")
          return true
        end
      end
    end
    return false
  end
  local o = lv.data.objects[g.shop.obj]
  local items = o.items or {}
  local first = intents[1]
  if not first then
    for _, it in pairs(intents) do first = it break end
  end
  if first then
    if first.up_pressed then g.shop.sel = math.max(1, g.shop.sel - 1) end
    if first.down_pressed then g.shop.sel = math.min(#items, g.shop.sel + 1) end
    if first.shoot_pressed or first.map_pressed then
      g.shop = nil
      return false
    end
    if first.jump and items[g.shop.sel] then
      local entry = items[g.shop.sel]
      local ok, why = Shop.buy(g, lv, g.shop.obj, entry, Shop.label(lv, entry.item))
      g.shop.msg = ok and I18n.t("shop_thanks") or why
      sfx.play(ok and "buy" or "error")
    end
  end
  return true
end

-- La tienda (si está abierta) o el aviso junto al vendedor.
function Shop.draw(g, lv)
  if not g.shop then
    if g.shop_hint then
      local y = usagi.GAME_H - Config.px(4) - Text.line_height()
      local w = Text.centered(I18n.t("shop_hint"), y, gfx.COLOR_WHITE)
      Lighting.ui((usagi.GAME_W - w) / 2, y, w, Text.line_height())
    end
    return
  end
  local o = lv.data.objects[g.shop.obj]
  local items = o.items or {}
  local lh = Text.line_height()
  local px = Config.px
  local w = math.min(usagi.GAME_W - px(32), px(420))
  local h = lh * (#items + 3) + px(24)
  local x, y = (usagi.GAME_W - w) / 2, math.max(px(16), (usagi.GAME_H - h) / 2)
  gfx.rect_fill(x, y, w, h, gfx.COLOR_DARK_BLUE, 0.95)
  Lighting.ui(x, y, w, h)
  gfx.rect(x, y, w, h, gfx.COLOR_WHITE)
  Text.draw(I18n.t("shop_title"), x + px(10), y + px(8), gfx.COLOR_YELLOW)
  Text.draw(I18n.t("shop_coins", { n = State.stats.coins or 0 }), x + w - px(10), y + px(8), gfx.COLOR_ORANGE, { align = "right" })
  for k, entry in ipairs(items) do
    local ty = y + px(12) + lh * k
    local selected = k == g.shop.sel
    local ok = Shop.can_buy(State.stats, lv.name, g.shop.obj, entry)
    local color = selected and gfx.COLOR_WHITE or (ok and gfx.COLOR_LIGHT_GRAY or gfx.COLOR_DARK_GRAY)
    Text.draw((selected and "> " or "  ") .. Shop.label(lv, entry.item), x + px(10), ty, color)
    Text.draw(tostring(entry.price or 0), x + w - px(10), ty, ok and gfx.COLOR_ORANGE or gfx.COLOR_DARK_GRAY,
      { align = "right" })
  end
  local foot = g.shop.msg or I18n.t("shop_help")
  Text.draw(foot, x + px(10), y + h - lh - px(6), g.shop.msg and gfx.COLOR_YELLOW or gfx.COLOR_LIGHT_GRAY, SMALL)
end

return Shop
