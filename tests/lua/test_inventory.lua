---@diagnostic disable: lowercase-global, missing-fields
-- core/kit/game/inventory.lua: objeto equipado (sigilo). Con un State de
-- mentira: fuera de un mundo, las llaves están en State.stats.abilities.

local Inventory = require("core.kit.game.inventory")

local function fresh(on, abilities)
  sfx = { play = function() end }
  State = { stats = { abilities = abilities or {} }, level = { inventory = on } }
end

test("inventory: elegir pasa por las llaves, las raciones y nada", function()
  fresh(true, { key_card2 = true, key_card1 = true, double_jump = true })
  Inventory.add_ration()
  local seen = {}
  for _ = 1, 4 do
    Inventory.cycle()
    table.insert(seen, tostring(Inventory.selected()))
  end
  expect(table.concat(seen, ",") == "key_card1,key_card2,ration,nil", table.concat(seen, ","))
end)

test("inventory: la puerta se abre con la tarjeta equipada (y sin inventario, con llevarla)", function()
  fresh(true, { key_card1 = true })
  expect(not Inventory.can_open("card1"), "llevarla no basta")
  Inventory.cycle()
  expect(Inventory.can_open("card1"), "equipada, sí")
  expect(not Inventory.can_open("card2"), "otra tarjeta no")
  fresh(false, { key_card1 = true })
  expect(Inventory.can_open("card1"), "sin inventario abre con llevarla")
end)

test("inventory: una ración equipada se gasta en vez de una vida", function()
  fresh(true)
  expect(not Inventory.absorb(), "sin ración no hace nada")
  Inventory.add_ration()
  Inventory.add_ration()
  expect(not Inventory.absorb(), "sin equiparla tampoco")
  Inventory.cycle()
  expect(Inventory.selected() == "ration", "equipada")
  expect(Inventory.absorb() and Inventory.rations() == 1, "gasta una")
  expect(Inventory.absorb() and Inventory.rations() == 0 and Inventory.selected() == nil, "la última, y se desequipa")
  fresh(false)
  Inventory.add_ration()
  State.stats.inventory.selected = "ration"
  expect(not Inventory.absorb(), "sin inventario en el nivel no se usa")
end)

test("inventory: pulsar un momento cambia de objeto; mantener medio segundo lo usa", function()
  fresh(true, { key_card1 = true })
  State.stats.players = { { lives = 2, max_lives = 9 } }
  Inventory.add_ration()
  local hold = {}
  local held = { jump_held = true }
  local free = { jump_held = false }
  -- Pulsación corta: al soltar, el siguiente (la tarjeta).
  Inventory.press(hold, held, 0.1, 1)
  Inventory.press(hold, free, 0.1, 1)
  expect(Inventory.selected() == "key_card1", "corta: la tarjeta")
  Inventory.press(hold, held, 0.1, 1)
  Inventory.press(hold, free, 0.1, 1)
  expect(Inventory.selected() == "ration", "otra corta: la ración")
  -- Mantener: la usa una sola vez y, al soltar, no cambia de objeto.
  for _ = 1, 10 do Inventory.press(hold, held, 0.1, 1) end
  Inventory.press(hold, free, 0.1, 1)
  expect(State.stats.players[1].lives == 3 and Inventory.rations() == 0, "mantener: se come la ración (+1 vida)")
  expect(Inventory.selected() == nil, "sin raciones, nada equipado (y soltar no ha cambiado de objeto)")
end)

test("inventory: usar una tarjeta, o con las vidas al máximo, no hace nada", function()
  fresh(true, { key_card1 = true })
  State.stats.players = { { lives = 9, max_lives = 9 } }
  Inventory.cycle()
  expect(not Inventory.use(1), "una tarjeta no se usa así")
  Inventory.add_ration()
  Inventory.cycle()
  expect(Inventory.selected() == "ration" and not Inventory.use(1) and Inventory.rations() == 1,
    "con todas las vidas no gasta la ración")
end)
