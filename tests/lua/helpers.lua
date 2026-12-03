-- Utilidades para construir mapas y simular cuerpos en las pruebas.

local Tilemap = require("core.tilemap")

local H = {}

H.TS = 32
H.DT = 1 / 60
H.ELEMENTS = {
  tile_size = 32,
  terrains = { grass = {} },
  platforms = { wood = {} },
  blocks = { crate = {} },
  floors = { flagstone = {} },
}

-- Mapa a partir de filas de texto (de arriba abajo):
--   "#" terreno lleno   "=" plataforma   "B" bloque   "." vacío
--   "_" suelo pisable (vista desde arriba: no choca)
--   "/" sube 45°        "\" baja 45°
--   "a" b" sube suave (mitad baja, mitad alta)   "c" "d" baja suave (alta, baja)
function H.map(rows)
  local shapes = {
    ["/"] = "slope_r", ["\\"] = "slope_l",
    a = "slope_r_low", b = "slope_r_high", c = "slope_l_high", d = "slope_l_low",
  }
  local tiles = {}
  for y, row in ipairs(rows) do
    for x = 1, #row do
      local ch = row:sub(x, x)
      local t = { x = x - 1, y = y - 1 }
      if ch == "#" then
        t.t = "grass"
      elseif ch == "=" then
        t.t = "wood"
      elseif ch == "B" then
        t.t = "crate"
      elseif ch == "_" then
        t.t = "flagstone"
      elseif shapes[ch] then
        t.t, t.s = "grass", shapes[ch]
      end
      if t.t then table.insert(tiles, t) end
    end
  end
  local level = { tile_size = H.TS, width = #rows[1], height = #rows, tiles = tiles }
  local tm = Tilemap.new(level, H.ELEMENTS)
  return { world_w = tm.w * tm.ts, world_h = tm.h * tm.ts, tilemap = tm }
end

function H.body(x, y, w, h)
  return { x = x, y = y, w = w or 20, h = h or 40, vx = 0, vy = 0, on_ground = false }
end

-- Coloca el cuerpo con los pies en la fila `row` (su borde superior).
function H.stand_on_row(b, row)
  b.y = row * H.TS - b.h
  b.on_ground = true
end

return H
