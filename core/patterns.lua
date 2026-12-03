-- Patrones de disparo (matamarcianos, pero sirven en cualquier vista): de
-- dónde salen las balas de una ráfaga. Función pura: devuelve direcciones;
-- quien dispara crea las balas. Ver docs/tecnica/autoscroll.md.
--
-- Ángulos en grados de PANTALLA: 0 = derecha, 90 = abajo, 180 = izquierda,
-- 270 = arriba (la y crece hacia abajo, como en gfx).
--
--   aimed   `count` balas hacia el objetivo, repartidas en `spread` grados
--   fan     igual, pero hacia `angle` (no apunta)
--   ring    `count` balas en círculo, la primera hacia `angle`
--   spiral  un anillo que gira `spin` grados por segundo (t = tiempo del
--           que dispara): con disparos seguidos dibuja una espiral
--
-- p = { pattern, count, spread, angle, spin }; con count = 1 y aimed, una
-- bala directa al objetivo.

local Patterns = {}

Patterns.KINDS = { "aimed", "fan", "ring", "spiral" }

-- Ángulo (grados) de un vector.
function Patterns.angle_of(dx, dy)
  return math.deg(math.atan(dy, dx))
end

local function vec(deg)
  local a = math.rad(deg)
  return { x = math.cos(a), y = math.sin(a) }
end

-- Abanico de `count` direcciones centrado en `center` (grados), repartidas
-- en `spread` grados (la primera y la última, en los extremos).
local function spread_dirs(center, count, spread)
  local out = {}
  if count <= 1 then return { vec(center) } end
  for i = 0, count - 1 do
    table.insert(out, vec(center - spread / 2 + spread * i / (count - 1)))
  end
  return out
end

-- Direcciones (vectores unitarios {x, y}) de una ráfaga desde (x, y).
-- target = {x, y} (para aimed; sin él, apunta hacia `angle`); t = tiempo.
function Patterns.directions(p, x, y, target, t)
  local kind = p.pattern or "aimed"
  local count = math.max(1, math.floor(p.count or 1))
  local angle = p.angle or 90
  if kind == "aimed" then
    local center = angle
    if target and (target.x ~= x or target.y ~= y) then center = Patterns.angle_of(target.x - x, target.y - y) end
    return spread_dirs(center, count, p.spread or 30)
  elseif kind == "fan" then
    return spread_dirs(angle, count, p.spread or 60)
  elseif kind == "ring" or kind == "spiral" then
    local start = angle + (kind == "spiral" and (p.spin or 90) * (t or 0) or 0)
    local out = {}
    for i = 0, count - 1 do table.insert(out, vec(start + 360 * i / count)) end
    return out
  end
  return { vec(angle) }
end

return Patterns
