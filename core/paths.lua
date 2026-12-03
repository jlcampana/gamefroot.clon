-- Trayectorias (matamarcianos): por dónde vuela un enemigo de una oleada.
-- Una trayectoria es una lista de puntos {x, y} en px de PANTALLA (no del
-- mundo): el enemigo cruza la pantalla igual aunque el fondo avance. Ver
-- docs/tecnica/autoscroll.md.
--
-- En el nivel, "path" es una lista de puntos ([[x, y], ...], la dibuja el
-- editor) o el nombre de una trayectoria hecha:
--   straight  entra por el borde de delante y cruza en línea recta
--   sine      igual, haciendo eses
--   dive      entra, se para un momento arriba y se lanza (la IA "path",
--             con after = "dive", se lanza hacia el jugador)
--   loop      entra, da una vuelta y vuelve por donde ha venido
--   swoop     entra por un lado, baja en curva y sale por el otro
-- Las hechas se definen para un avance hacia arriba (entran por arriba) en
-- coordenadas (u, v): u = cuánto ha entrado (0 = el borde de delante, 1 =
-- el de detrás), v = de lado a lado (0..1). Paths.to_screen las gira para
-- cada dirección de avance. `lane` (0..1) = por dónde entra (v).

local Paths = {}

Paths.PRESETS = { "straight", "sine", "dive", "loop", "swoop" }

-- (u, v) -> pantalla, según hacia dónde avanza la cámara.
function Paths.to_screen(dir, u, v, sw, sh)
  if dir == "down" then return v * sw, sh - u * sh end
  if dir == "left" then return u * sw, v * sh end
  if dir == "right" then return sw - u * sw, v * sh end
  return v * sw, u * sh
end

local function preset_uv(name, lane)
  local pts = {}
  if name == "sine" then
    for i = 0, 12 do
      local u = -0.1 + 1.25 * i / 12
      table.insert(pts, { u, lane + 0.15 * math.sin(i / 12 * math.pi * 4) })
    end
  elseif name == "dive" then
    pts = { { -0.1, lane }, { 0.25, lane } }
  elseif name == "loop" then
    -- Entra recto, da una vuelta entera (centro en u = 0.45) y vuelve a salir por delante.
    local cu, r = 0.45, 0.15
    table.insert(pts, { -0.1, lane })
    for i = 0, 16 do
      local a = math.pi + 2 * math.pi * i / 16
      table.insert(pts, { cu + r * math.cos(a), lane + r * math.sin(a) })
    end
    table.insert(pts, { -0.15, lane })
  elseif name == "swoop" then
    local from, to = lane < 0.5 and -0.1 or 1.1, lane < 0.5 and 1.1 or -0.1
    for i = 0, 10 do
      local k = i / 10
      table.insert(pts, { -0.05 + 0.7 * math.sin(k * math.pi), from + (to - from) * k })
    end
  else -- straight
    pts = { { -0.1, lane }, { 1.15, lane } }
  end
  return pts
end

-- Puntos en pantalla de una trayectoria: una lista ([[x, y], ...] del
-- editor) o el nombre de una hecha. dir = dirección del avance.
function Paths.points(path, dir, sw, sh, lane)
  if type(path) == "table" then
    local out = {}
    for _, pt in ipairs(path) do table.insert(out, { x = pt[1] or pt.x, y = pt[2] or pt.y }) end
    return out
  end
  local out = {}
  for _, uv in ipairs(preset_uv(path or "straight", lane or 0.5)) do
    local x, y = Paths.to_screen(dir or "up", uv[1], uv[2], sw, sh)
    table.insert(out, { x = x, y = y })
  end
  return out
end

-- Largo total (px).
function Paths.length(pts)
  local total = 0
  for i = 2, #pts do
    total = total + math.sqrt((pts[i].x - pts[i - 1].x) ^ 2 + (pts[i].y - pts[i - 1].y) ^ 2)
  end
  return total
end

-- Posición a `dist` px del principio. Devuelve x, y, dx, dy (dirección del
-- tramo, unitaria) y true si ya ha llegado al final.
function Paths.at(pts, dist)
  if #pts == 0 then return 0, 0, 0, 1, true end
  if #pts == 1 then return pts[1].x, pts[1].y, 0, 1, true end
  local d = math.max(0, dist)
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    local len = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
    if len > 0 then
      local dx, dy = (b.x - a.x) / len, (b.y - a.y) / len
      if d <= len then return a.x + dx * d, a.y + dy * d, dx, dy, false end
      d = d - len
      if i == #pts then return b.x, b.y, dx, dy, true end
    end
  end
  local last = pts[#pts]
  return last.x, last.y, 0, 1, true
end

return Paths
