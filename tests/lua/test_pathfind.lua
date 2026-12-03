---@diagnostic disable: need-check-nil, param-type-mismatch
-- (Las pruebas comprueban antes con expect que el camino no es nil: los avisos no aplican aquí.)
-- core/pathfind.lua: A* en el mapa de baldosas.

local Pathfind = require("core.pathfind")
local H = require("helpers")

local TS = H.TS

local function cells(path)
  local out = {}
  for _, p in ipairs(path) do table.insert(out, math.floor(p.x / TS) .. "," .. math.floor(p.y / TS)) end
  return table.concat(out, " ")
end

test("pathfind: sin obstáculos, en línea recta (diagonal incluida)", function()
  local lv = H.map({
    "......",
    "......",
    "......",
  })
  local path = Pathfind.find(lv.tilemap, 0.5 * TS, 0.5 * TS, 5.5 * TS, 0.5 * TS)
  expect(path and #path == 5, "5 pasos: " .. (path and cells(path) or "nil"))
  path = Pathfind.find(lv.tilemap, 0.5 * TS, 0.5 * TS, 2.5 * TS, 2.5 * TS)
  expect(path and #path == 2, "en diagonal, 2 pasos: " .. (path and cells(path) or "nil"))
  expect(#Pathfind.find(lv.tilemap, 10, 10, 20, 20) == 0, "misma celda: nada que andar")
end)

test("pathfind: rodea una pared y llega al punto exacto", function()
  local lv = H.map({
    "..#...",
    "..#...",
    "..#...",
    "......",
  })
  local path = Pathfind.find(lv.tilemap, 0.5 * TS, 0.5 * TS, 4.5 * TS, 0.5 * TS)
  expect(path ~= nil, "hay camino por abajo")
  local last = path[#path]
  expect(last.x == 4.5 * TS and last.y == 0.5 * TS, "el último punto es el destino")
  for _, p in ipairs(path) do
    expect(Pathfind.free(lv.tilemap, math.floor(p.x / TS), math.floor(p.y / TS)), "no pisa la pared: " .. cells(path))
  end
  expect(cells(path):find("2,3", 1, true), "pasa por debajo de la pared: " .. cells(path))
end)

test("pathfind: no corta esquinas en diagonal", function()
  local lv = H.map({
    ".#",
    "..",
  })
  local path = Pathfind.find(lv.tilemap, 0.5 * TS, 0.5 * TS, 1.5 * TS, 1.5 * TS)
  -- La diagonal (0,0) -> (1,1) rozaría la esquina de (1,0): va por (0,1).
  expect(path and #path == 2 and cells(path) == "0,1 1,1", path and cells(path) or "nil")
end)

test("pathfind: sin salida o destino en la pared, nil", function()
  local lv = H.map({
    "..#..",
    "..#..",
    "..#..",
  })
  expect(Pathfind.find(lv.tilemap, 0.5 * TS, 0.5 * TS, 4.5 * TS, 1.5 * TS) == nil, "la pared corta el mapa entero")
  expect(Pathfind.find(lv.tilemap, 0.5 * TS, 0.5 * TS, 2.5 * TS, 1.5 * TS) == nil, "el destino es pared")
end)

test("pathfind: uno grande no cabe por un hueco de una baldosa, sí por uno de dos", function()
  local one = H.map({
    "........",
    "........",
    "...#....",
    "........",
    "...#....",
    "........",
    "........",
  })
  -- 40 px: el hueco de la fila 3 (32 px, entre dos paredes) no le basta; va por arriba o por abajo.
  local path = Pathfind.find(one.tilemap, 0.5 * TS, 3.5 * TS, 7.5 * TS, 3.5 * TS, 40)
  expect(path ~= nil, "hay camino")
  for _, p in ipairs(path) do
    expect(not (math.floor(p.x / TS) == 3 and math.floor(p.y / TS) == 3), "no pasa por el hueco estrecho")
  end
  local small = Pathfind.find(one.tilemap, 0.5 * TS, 3.5 * TS, 7.5 * TS, 3.5 * TS)
  expect(#small == 7, "uno de una baldosa va recto por el hueco: " .. #small)
  local two = H.map({
    "...#....",
    "...#....",
    "........",
    "........",
    "...#....",
    "...#....",
  })
  path = Pathfind.find(two.tilemap, 0.5 * TS, 0.5 * TS, 7.5 * TS, 0.5 * TS, 40)
  expect(path ~= nil, "por el hueco de dos baldosas sí cabe")
  for _, p in ipairs(path) do
    if math.floor(p.x / TS) == 3 then
      expect(p.y - 20 >= 2 * TS and p.y + 20 <= 4 * TS, string.format("en el hueco, se coloca donde cabe (y %.0f)", p.y))
    end
  end
end)
