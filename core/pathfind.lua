-- Buscar camino en el mapa de baldosas (A*), para que un enemigo rodee las
-- paredes en vez de quedarse atascado contra ellas. Ver docs/tecnica/sigilo.md.
--
-- La rejilla son las celdas del mapa: se puede pasar por las que no tapan
-- (no son sólidas ni pendientes; los suelos pisables sí se pisan). Se
-- avanza en 8 direcciones, pero en diagonal solo si las dos celdas de al
-- lado también están libres: así no se "corta" la esquina de una pared.
--
-- Tamaño de quien camina (size, en px: el lado de un cuadrado; en la vista
-- desde arriba, sus pies): si es más grande que una baldosa, el centro de
-- la celda puede no servir (rozaría la pared de al lado). Una celda vale si
-- el cuadrado cabe en ella centrado o desplazado un poco, y cada punto del
-- camino se pone donde cabe. Así un centinela de 40 px pasa por un hueco
-- de 2 baldosas (64 px) y no por uno de 1.
--
-- A* en dos palabras: se exploran primero las celdas que parecen más
-- prometedoras, las que tienen menor  coste ya recorrido + lo que falta
-- (estimado en línea recta, la "heurística"). Con una heurística que nunca
-- se pasa, el primer camino que llega al destino es el más corto.
--
-- Rendimiento (lo usan varios centinelas a la vez): las celdas pendientes
-- van en un montículo (sacar la mejor cuesta log n, no recorrer la lista) y
-- dónde cabe quien camina en cada celda (spot) se calcula una vez por
-- búsqueda, no una por cada vecino que la mira.

local Tilemap = require("core.tilemap")

local Pathfind = {}

Pathfind.MAX_NODES = 4000   -- celdas exploradas como mucho (que no se cuelgue en mapas enormes)

local function free(tm, tx, ty)
  if tx < 0 or ty < 0 or tx >= tm.w or ty >= tm.h then return false end
  local cell = Tilemap.get(tm, tx, ty)
  return not (cell and (cell.kind == "solid" or cell.kind == "slope"))
end

Pathfind.free = free

-- ¿Cabe un cuadrado de lado `size` centrado en (x, y) sin tocar paredes?
local function fits(tm, x, y, size)
  local ts, h = tm.ts, size / 2
  for ty = math.floor((y - h) / ts), math.floor((y + h - 0.001) / ts) do
    for tx = math.floor((x - h) / ts), math.floor((x + h - 0.001) / ts) do
      if not free(tm, tx, ty) then return false end
    end
  end
  return true
end

-- Dónde se puede poner el cuadrado dentro de la celda (tx, ty): el centro
-- si cabe; si no, lo más cerca del centro que quepa (sin salir de la celda).
-- nil si no cabe en ningún sitio.
local OFFSETS = { 0, -1, 1 }   -- el centro y desplazado a un lado o al otro (x d)

local function spot(tm, tx, ty, size)
  local ts = tm.ts
  local cx, cy = (tx + 0.5) * ts, (ty + 0.5) * ts
  if not size or size <= ts and free(tm, tx, ty) then
    return free(tm, tx, ty) and cx or nil, cy
  end
  local d = math.max(0, math.ceil((size - ts) / 2))
  -- Atajo antes de las 9 pruebas: si la propia celda está tapada y el centro
  -- no puede salir de ella (d < media baldosa), no cabe.
  if d < ts / 2 and not free(tm, tx, ty) then return nil end
  local bx, by, bd = nil, nil, math.huge
  for _, ox in ipairs(OFFSETS) do
    for _, oy in ipairs(OFFSETS) do
      local px, py = cx + ox * d, cy + oy * d
      local dist = (ox * d) ^ 2 + (oy * d) ^ 2
      if dist < bd and fits(tm, px, py, size) then
        bx, by, bd = px, py, dist
      end
    end
  end
  if bx then return bx, by end
  return nil
end

-- Montículo de mínimos por f (las celdas pendientes de A*).
local function heap_push(h, node)
  h[#h + 1] = node
  local i = #h
  while i > 1 do
    local parent = i // 2
    if h[parent].f <= node.f then break end
    h[i], h[parent] = h[parent], node
    i = parent
  end
end

local function heap_pop(h)
  local top, last = h[1], h[#h]
  h[#h] = nil
  local n = #h
  if n > 0 then
    h[1] = last
    local i = 1
    while true do
      local l, r, small = 2 * i, 2 * i + 1, i
      if l <= n and h[l].f < h[small].f then small = l end
      if r <= n and h[r].f < h[small].f then small = r end
      if small == i then break end
      h[i], h[small] = h[small], h[i]
      i = small
    end
  end
  return top
end

-- Distancia "octil": la de ir en 8 direcciones (las diagonales cuestan √2).
local function octile(ax, ay, bx, by)
  local dx, dy = math.abs(ax - bx), math.abs(ay - by)
  return math.max(dx, dy) + (math.sqrt(2) - 1) * math.min(dx, dy)
end

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

-- Camino de (sx, sy) a (gx, gy), en px del mundo. Devuelve la lista de
-- puntos a seguir ({x, y}: dónde cabe quien camina en cada celda y, el
-- último, el destino exacto), sin la celda de salida; {} si ya está en la
-- celda del destino; nil si no se puede llegar (o el destino está dentro de
-- una pared). size: lado de quien camina en px (sin él, cabe en una celda).
function Pathfind.find(tm, sx, sy, gx, gy, size)
  local ts = tm.ts
  local ax, ay = math.floor(sx / ts), math.floor(sy / ts)
  local bx, by = math.floor(gx / ts), math.floor(gy / ts)
  if not free(tm, bx, by) then return nil end
  if ax == bx and ay == by then return {} end

  local function key(x, y) return y * tm.w + x end
  -- spot de cada celda, una vez por búsqueda (false = no cabe).
  local spots = {}
  local function spot_of(x, y)
    if x < 0 or y < 0 or x >= tm.w or y >= tm.h then return false end
    local k = key(x, y)
    local v = spots[k]
    if v == nil then
      local px, py = spot(tm, x, y, size)
      v = px and { px, py } or false
      spots[k] = v
    end
    return v
  end
  local open = { { x = ax, y = ay, f = octile(ax, ay, bx, by) } }
  local g = { [key(ax, ay)] = 0 }
  local from = {}
  local closed = {}
  local explored = 0

  while #open > 0 do
    local cur = heap_pop(open)   -- la más prometedora
    local ck = key(cur.x, cur.y)
    if not closed[ck] then
      closed[ck] = true
      explored = explored + 1
      if explored > Pathfind.MAX_NODES then return nil end
      if cur.x == bx and cur.y == by then
        -- Reconstruir el camino hacia atrás.
        local cells = {}
        local k = ck
        while k ~= key(ax, ay) do
          table.insert(cells, 1, k)
          k = from[k]
        end
        local out = {}
        for i, c in ipairs(cells) do
          local cx, cy = c % tm.w, c // tm.w
          if i == #cells then
            table.insert(out, { x = gx, y = gy })
          else
            local sp = spot_of(cx, cy)
            table.insert(out, { x = sp and sp[1], y = sp and sp[2] })
          end
        end
        return out
      end
      for _, d in ipairs(DIRS) do
        local nx, ny = cur.x + d[1], cur.y + d[2]
        local diagonal = d[1] ~= 0 and d[2] ~= 0
        local ok = spot_of(nx, ny)
          and (not diagonal or (spot_of(cur.x + d[1], cur.y) and spot_of(cur.x, cur.y + d[2])))
        if ok then
          local nk = key(nx, ny)
          local cost = g[ck] + (diagonal and math.sqrt(2) or 1)
          if not closed[nk] and (g[nk] == nil or cost < g[nk]) then
            g[nk] = cost
            from[nk] = ck
            heap_push(open, { x = nx, y = ny, f = cost + octile(nx, ny, bx, by) })
          end
        end
      end
    end
  end
  return nil
end

return Pathfind
