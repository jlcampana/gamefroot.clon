---@diagnostic disable: lowercase-global, missing-fields
-- core/kit/game/shop.lua: comprar con monedas (Shop.can_buy, Shop.buy).
-- Fuera de un mundo: las habilidades están en State.stats.abilities.

local Shop = require("core.kit.game.shop")

local function fresh(coins)
  sfx = { play = function() end }
  State = { stats = { coins = coins, abilities = {}, players = { { lives = 2, max_lives = 9, bombs = 0, power = 1, max_power = 1 } }, maps = {} } }
  local lv = { name = "tienda", elements = { objects = {} } }
  local g = { map = {}, players = {} }
  return g, lv
end

test("shop: comprar cobra y da el objeto; sin monedas, no", function()
  local g, lv = fresh(12)
  local ok = Shop.buy(g, lv, 3, { item = "life", price = 5 }, "Racion")
  expect(ok and State.stats.coins == 7 and State.stats.players[1].lives == 3, "una ración: 5 monedas, una vida más")
  ok = Shop.buy(g, lv, 3, { item = "life", price = 5 }, "Racion")
  expect(ok and State.stats.coins == 2, "las raciones se pueden comprar varias veces")
  local why
  ok, why = Shop.buy(g, lv, 3, { item = "life", price = 5 }, "Racion")
  expect(not ok and why == "faltan monedas" and State.stats.coins == 2, "sin monedas no compra ni cobra")
end)

test("shop: lo que se vende una vez (mapa, habilidades, once) se agota", function()
  local g, lv = fresh(100)
  expect(Shop.buy(g, lv, 1, { item = "ability:key_red", price = 20 }, "Llave roja"), "compra la llave")
  local ok, why = Shop.can_buy(State.stats, lv.name, 1, { item = "ability:key_red", price = 20 })
  expect(not ok and (why == "agotado" or why == "ya lo tienes"), "la llave no se vende dos veces: " .. tostring(why))
  expect(Shop.buy(g, lv, 1, { item = "bomb", price = 1, once = true }, "Bomba"), "algo con once")
  ok, why = Shop.can_buy(State.stats, lv.name, 1, { item = "bomb", price = 1, once = true })
  expect(not ok and why == "agotado", "once: agotado")
  expect(Shop.can_buy(State.stats, lv.name, 2, { item = "bomb", price = 1, once = true }),
    "otro vendedor sí lo tiene")
end)
