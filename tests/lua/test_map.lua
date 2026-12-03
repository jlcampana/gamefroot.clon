---@diagnostic disable: need-check-nil
-- (Los estados que crean las pruebas no son nil: el aviso no aplica aquí.)
-- core/map.lua: rejilla del mapa (y que se rehace al cambiar baldosas),
-- niebla por trozos, modos de obtención, descansar y tramos de dibujo.

local Map = require("core.map")
local Tilemap = require("core.tilemap")
local H = require("helpers")

local TS = H.TS

local function lv8()
  return H.map({
    "........",
    "........",
    "...==...",
    "########",
  })
end

test("map: rejilla con el tipo de cada celda, y se rehace al cambiar baldosas", function()
  local tm = lv8().tilemap
  local g = Map.grid(tm)
  expect(g.kinds[3 * 8 + 1] == Map.SOLID and g.kinds[2 * 8 + 4] == Map.ONEWAY and g.kinds[1] == Map.EMPTY, "tipos")
  expect(Map.grid(tm) == g, "la misma rejilla si no cambia nada (caché)")
  Tilemap.clear(tm, 0, 3)
  expect(Map.grid(tm).kinds[3 * 8 + 1] == Map.EMPTY, "al quitar una baldosa, el mapa la quita")
end)

test("map: modos de obtención", function()
  local st = Map.new_state()
  st.seen[1] = true
  expect(Map.chunk_state(st, { mode = "always" }, 2) == "full", "always: todo")
  expect(Map.chunk_state(st, { mode = "explore" }, 1) == "full", "explore: lo visto")
  expect(Map.chunk_state(st, { mode = "explore" }, 2) == "hidden", "explore: lo no visto, no")
  expect(Map.chunk_state(st, { mode = "item" }, 1) == "hidden", "item: sin el mapa, nada")
  expect(Map.chunk_state(st, { mode = "item+explore" }, 1) == "hidden", "item+explore: sin el mapa, nada")
  st.has_map = true
  expect(Map.chunk_state(st, { mode = "item" }, 2) == "full", "item: con el mapa, todo")
  expect(Map.chunk_state(st, { mode = "item+explore" }, 1) == "full", "item+explore: lo visto, con detalle")
  expect(Map.chunk_state(st, { mode = "item+explore" }, 2) == "faint", "item+explore: lo demás, tenue")
end)

test("map: ver la pantalla marca sus trozos; con update rest, al descansar", function()
  local tm = lv8().tilemap
  local st = Map.new_state()
  local cfg = { mode = "explore", cell = 4 }
  Map.see(st, cfg, tm, { x = 0, y = 0, w = 2 * TS, h = 2 * TS })
  expect(Map.seen_count(st) == 1, "una pantalla pequeña: un trozo")
  Map.see(st, cfg, tm, { x = 0, y = 0, w = 8 * TS, h = 4 * TS })
  expect(Map.seen_count(st) == 2, "el nivel entero: los dos trozos")
  local st2 = Map.new_state()
  local rest = { mode = "explore", cell = 4, update = "rest" }
  Map.see(st2, rest, tm, { x = 0, y = 0, w = 8 * TS, h = 4 * TS })
  expect(Map.seen_count(st2) == 0, "con rest, lo visto queda pendiente")
  Map.rest(st2)
  expect(Map.seen_count(st2) == 2, "al descansar se apunta")
end)

test("map: tramos de dibujo (celdas seguidas iguales juntas)", function()
  local tm = lv8().tilemap
  local st = Map.new_state()
  local runs = Map.runs(st, { mode = "always", cell = 4 }, Map.grid(tm), 0, 0, 7, 3)
  expect(#runs == 2, "una plataforma de 2 y un suelo de 8: " .. #runs)
  local ground = runs[2]
  expect(ground.n == 8 and ground.kind == Map.SOLID and ground.y == 3, "el suelo es un solo tramo")
  local fog = Map.runs(st, { mode = "explore", cell = 4 }, Map.grid(tm), 0, 0, 7, 3)
  expect(#fog == 0, "sin explorar, nada")
  expect(Map.shows_player(st, { compass = "item" }) == false and Map.shows_player(st, {}) == true, "brújula")
end)

test("map marks: poner, quitar la de cerca y no pasar del máximo", function()
  local marks = {}
  expect(Map.toggle_mark(marks, 100, 100, 48, "COLOR_RED", 2) == "added", "pone una")
  expect(Map.toggle_mark(marks, 400, 100, 48, "COLOR_BLUE", 2) == "added", "pone otra lejos")
  expect(Map.toggle_mark(marks, 900, 100, 48, "COLOR_RED", 2) == "full", "la tercera no cabe (máximo 2)")
  expect(Map.toggle_mark(marks, 120, 110, 48, "COLOR_RED", 2) == "removed" and #marks == 1, "cerca de una: la quita")
  expect(marks[1].x == 400 and marks[1].color == "COLOR_BLUE", "queda la otra, con su color")
end)

test("map layout: la celda del centro va al centro de la caja; un mapa pequeño, centrado", function()
  local big = H.map({ string.rep(".", 100), string.rep(".", 100) })
  local L, to_screen = Map.layout(big.tilemap, { x = 0, y = 0, w = 200, h = 100 }, { scale = 4, cx = 50, cy = 1 })
  local x = to_screen(50, 1)
  expect(L.cols == 50 and x == 100, "la celda 50 en el centro (x " .. x .. ")")
  local small = H.map({ "....", "...." })
  local L2, to2 = Map.layout(small.tilemap, { x = 0, y = 0, w = 200, h = 100 }, { scale = 4, cx = 2, cy = 1 })
  local sx = to2(0, 0)
  expect(L2.x0 == 0 and sx == (50 - 4) * 4 / 2, "mapa de 4 celdas centrado en 50: empieza en " .. sx)
end)
