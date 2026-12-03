-- Mapa del nivel: minimapa en una esquina y mapa completo. Se genera solo a
-- partir del mapa de baldosas; la "niebla" recuerda qué partes se han visto.
-- Ver docs/tecnica/mapa.md.
--
-- Configuración (data/game.json "map", y el nivel puede cambiarla con su
-- propio "map"; core/config.lua, Config.map):
--   enabled   ¿hay mapa?
--   mode      "always"        se ve entero
--             "explore"       solo lo que has tenido en pantalla
--             "item"          nada hasta coger el objeto "mapa"; entonces, todo
--             "item+explore"  nada sin el mapa; con él, todo en tenue y con
--                             detalle lo que has visto (como Hollow Knight)
--   update    "realtime" (lo visto se apunta al momento) o "rest" (se apunta
--             al descansar en un banco)
--   compass   "always" (te ves en el mapa) o "item" (solo con la brújula)
--   minimap   "corner" | "off"
--   cell      tamaño (en baldosas) de cada trozo de la niebla
--
-- Estado (solo datos, en State): { seen = {[i] = true}, pending = {[i] = true},
-- has_map, has_compass, marks = { {x, y, label} } }.

local Tilemap = require("core.tilemap")

local Map = {}

-- Tipo de cada celda en el mapa.
Map.EMPTY, Map.SOLID, Map.ONEWAY, Map.SLOPE, Map.FLOOR = 0, 1, 2, 3, 4

local KIND = { solid = Map.SOLID, oneway = Map.ONEWAY, slope = Map.SLOPE, floor = Map.FLOOR }

-- Colores (gfx.COLOR_*) de cada tipo.
local COLORS = {
  [Map.SOLID] = "COLOR_LIGHT_GRAY", [Map.ONEWAY] = "COLOR_BROWN",
  [Map.SLOPE] = "COLOR_LIGHT_GRAY", [Map.FLOOR] = "COLOR_DARK_GRAY",
}

function Map.new_state()
  return { seen = {}, pending = {}, has_map = false, has_compass = false, marks = {} }
end

-- Rejilla del mapa (tipo de cada celda). Caché en el propio mapa de
-- baldosas: se rehace si sus celdas han cambiado (tm.version, que suben
-- Tilemap.set y Tilemap.clear).
function Map.grid(tm)
  local version = tm.version or 0
  if tm.map_grid and tm.map_grid.version == version then return tm.map_grid end
  local kinds = {}
  for ty = 0, tm.h - 1 do
    for tx = 0, tm.w - 1 do
      local cell = Tilemap.get(tm, tx, ty)
      kinds[ty * tm.w + tx + 1] = cell and KIND[cell.kind] or Map.EMPTY
    end
  end
  tm.map_grid = { w = tm.w, h = tm.h, kinds = kinds, version = version }
  return tm.map_grid
end

-- Trozo de la niebla de una celda (tx, ty).
local function chunk(cfg, grid, tx, ty)
  local c = cfg.cell or 4
  local cw = math.ceil(grid.w / c)
  return (ty // c) * cw + (tx // c) + 1
end

-- Marca como vistos (o pendientes, con update = "rest") los trozos que
-- tocan el rectángulo `r` en píxeles (lo que hay en pantalla).
function Map.see(st, cfg, tm, r)
  local grid = Map.grid(tm)
  local ts = tm.ts
  local x0, y0 = math.max(0, math.floor(r.x / ts)), math.max(0, math.floor(r.y / ts))
  local x1 = math.min(grid.w - 1, math.floor((r.x + r.w - 1) / ts))
  local y1 = math.min(grid.h - 1, math.floor((r.y + r.h - 1) / ts))
  local c = cfg.cell or 4
  local target = cfg.update == "rest" and st.pending or st.seen
  for ty = y0 - y0 % c, y1, c do
    for tx = x0 - x0 % c, x1, c do
      local i = chunk(cfg, grid, tx, ty)
      if not st.seen[i] then target[i] = true end
    end
  end
end

-- Descansar en un banco: lo visto pendiente pasa al mapa.
function Map.rest(st)
  for i in pairs(st.pending) do st.seen[i] = true end
  st.pending = {}
end

-- Cómo se ve un trozo: "hidden" | "faint" | "full".
function Map.chunk_state(st, cfg, i)
  local mode = cfg.mode or "always"
  if mode == "always" then return "full" end
  if mode == "explore" then return st.seen[i] and "full" or "hidden" end
  if mode == "item" then return st.has_map and "full" or "hidden" end
  -- item+explore
  if not st.has_map then return "hidden" end
  return st.seen[i] and "full" or "faint"
end

-- ¿Se ve al jugador en el mapa?
function Map.shows_player(st, cfg)
  return (cfg.compass or "always") == "always" or st.has_compass
end

-- Tramos para dibujar: por cada fila de la ventana [x0..x1] x [y0..y1],
-- celdas seguidas del mismo tipo y la misma visibilidad juntas en un solo
-- rectángulo. Devuelve { {x, y, n, kind, faint} } (en celdas).
function Map.runs(st, cfg, grid, x0, y0, x1, y1)
  local out = {}
  x0, y0 = math.max(0, x0), math.max(0, y0)
  x1, y1 = math.min(grid.w - 1, x1), math.min(grid.h - 1, y1)
  for ty = y0, y1 do
    local run = nil
    for tx = x0, x1 do
      local kind, faint = Map.EMPTY, false
      local vis = Map.chunk_state(st, cfg, chunk(cfg, grid, tx, ty))
      if vis ~= "hidden" then
        kind = grid.kinds[ty * grid.w + tx + 1]
        faint = vis == "faint"
      end
      if run and run.kind == kind and run.faint == faint then
        run.n = run.n + 1
      else
        if run and run.kind ~= Map.EMPTY then table.insert(out, run) end
        run = { x = tx, y = ty, n = 1, kind = kind, faint = faint }
      end
    end
    if run and run.kind ~= Map.EMPTY then table.insert(out, run) end
  end
  return out
end

-- ¿Cuántos trozos se han visto? (Pruebas y depuración.)
function Map.seen_count(st)
  local n = 0
  for _ in pairs(st.seen) do n = n + 1 end
  return n
end

-- Dónde se dibuja cada celda: la del mapa (cx, cy) en el centro de la caja
-- o, si el mapa es más pequeño que la caja, el mapa entero centrado.
-- Devuelve { s, cols, rows, x0, y0 (primera celda que se ve), ox, oy
-- (esquina en pantalla) } y la función to_screen(celda_x, celda_y) -> px.
function Map.layout(tm, box, opts)
  local grid = Map.grid(tm)
  local s = opts.scale or 2
  local cols, rows = math.floor(box.w / s), math.floor(box.h / s)
  local cx = opts.cx or grid.w / 2
  local cy = opts.cy or grid.h / 2
  local x0, y0 = math.floor(cx - cols / 2), math.floor(cy - rows / 2)
  local ox = box.x + math.max(0, (cols - grid.w) * s / 2)
  local oy = box.y + math.max(0, (rows - grid.h) * s / 2)
  if grid.w <= cols then x0 = 0 end
  if grid.h <= rows then y0 = 0 end
  local L = { s = s, cols = cols, rows = rows, x0 = x0, y0 = y0, ox = ox, oy = oy, grid = grid }
  local function to_screen(cellx, celly)
    return ox + (cellx - x0) * s, oy + (celly - y0) * s
  end
  return L, to_screen
end

-- Marcas que pone el jugador (puestas con el mapa completo abierto): si hay
-- una a menos de `radius` px de (x, y), la quita; si no, pone una nueva
-- (como mucho `max`). Función pura: marks = { {x, y, color} }. Devuelve
-- "added", "removed" o "full".
function Map.toggle_mark(marks, x, y, radius, color, max)
  for i, m in ipairs(marks) do
    if (m.x - x) ^ 2 + (m.y - y) ^ 2 <= radius * radius then
      table.remove(marks, i)
      return "removed"
    end
  end
  if #marks >= (max or 20) then return "full" end
  table.insert(marks, { x = x, y = y, color = color })
  return "added"
end

-- Dibuja el mapa en el rectángulo de pantalla `box` = {x, y, w, h}.
-- opts: scale (px por celda), cx, cy (centro en celdas; nil = el mapa
-- entero centrado), marks = { {x, y (px del mundo), color, size?} }, bg
-- (opacidad del fondo, 0.7 por defecto).
function Map.draw(st, cfg, tm, box, opts)
  local L = Map.layout(tm, box, opts)
  local s, cols, rows, x0, y0, ox, oy, grid = L.s, L.cols, L.rows, L.x0, L.y0, L.ox, L.oy, L.grid
  gfx.rect_fill(box.x, box.y, box.w, box.h, gfx.COLOR_BLACK, opts.bg or 0.7)
  for _, r in ipairs(Map.runs(st, cfg, grid, x0, y0, x0 + cols - 1, y0 + rows - 1)) do
    gfx.rect_fill(ox + (r.x - x0) * s, oy + (r.y - y0) * s, r.n * s, s, gfx[COLORS[r.kind]], r.faint and 0.35 or 1)
  end
  local ts = tm.ts
  for _, m in ipairs(opts.marks or {}) do
    local mx = ox + (m.x / ts - x0) * s
    local my = oy + (m.y / ts - y0) * s
    if mx >= box.x and mx < box.x + box.w and my >= box.y and my < box.y + box.h then
      if not m.blink or util.flash(usagi.elapsed, 3) then
        local h = m.size or 1
        if h > 1 then gfx.rect_fill(mx - h - 1, my - h - 1, h * 2 + 3, h * 2 + 3, gfx.COLOR_BLACK) end
        gfx.rect_fill(mx - h, my - h, h * 2 + 1, h * 2 + 1, m.color or gfx.COLOR_WHITE)
      end
    end
  end
  gfx.rect(box.x, box.y, box.w, box.h, gfx.COLOR_LIGHT_GRAY)
end

return Map
