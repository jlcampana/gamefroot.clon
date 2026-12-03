-- Física de plataformas reutilizable para cualquier "cuerpo".
--
-- Un cuerpo es una tabla plana con:
--   x, y, w, h   caja de colisión (AABB) en coordenadas del mundo; (x, y) es
--                la esquina superior izquierda
--   vx, vy       velocidad en píxeles/segundo
--   on_ground    lo mantiene Physics.step
--
-- Nivel: { world_w, world_h, platforms = { {x, y, w, h}, ... } } o, en los
-- niveles hechos con el editor, { world_w, world_h, tilemap = <core/tilemap> }. Las
-- plataformas son de un solo sentido: se atraviesan desde abajo y por los
-- lados, y solo frenan al cuerpo cuando cae sobre su borde superior.
--
-- Sólidos que se mueven (plataformas móviles, bloques que caen): el nivel
-- puede llevar además `solids = { {id, x, y, w, h, prev_x, prev_y}, ... }`
-- (los da Mechanisms.solids cada fotograma). Se pisan desde arriba, como
-- las plataformas, y el cuerpo que está encima guarda b.ground_solid = id
-- para que Physics.carry lo lleve con ellos en el fotograma siguiente.
-- Los que llevan `push` (una plataforma con "push": true, un bloque mientras
-- cae) además EMPUJAN al que se les pone delante y lo APLASTAN contra una
-- pared u otro sólido (Physics.push).
--
-- Ver docs/tecnica/fisicas-y-colisiones.md.

local Tilemap = require("core.tilemap")

local Physics = {}

Physics.GRAVITY = 1200  -- px/s²
Physics.MAX_FALL = 600  -- px/s, velocidad terminal

-- Avanza un paso: gravedad, movimiento en X, movimiento en Y y aterrizaje
-- en plataformas. opts (opcional): { gravity, max_fall }.
-- Devuelve true si el cuerpo ha aterrizado en este paso.
-- Aterrizar sobre un sólido que se mueve. La comprobación es "barrida": el
-- cuerpo tenía los pies por encima de donde estaba el sólido en el
-- fotograma anterior (prev_y) y ahora están en su borde o por debajo. Así
-- no se atraviesa ni cayendo deprisa ni con la plataforma subiendo.
-- Devuelve true si se ha apoyado en uno (y mejora el suelo de las baldosas
-- si el sólido está más alto).
local function land_on_solids(b, solids, prev_bottom)
  b.ground_solid = nil
  if b.vy < 0 then return false end
  local bottom = b.y + b.h
  local best = nil
  for _, s in ipairs(solids) do
    local overlaps_x = b.x + b.w > s.x and b.x < s.x + s.w
    -- El más bajo de los dos bordes (antes y ahora): si la plataforma sube,
    -- el de antes; si baja, el de ahora (el cuerpo que lleva encima ya se
    -- ha movido con ella, Physics.carry).
    local was_above = prev_bottom <= math.max(s.prev_y or s.y, s.y) + 0.5
    if overlaps_x and was_above and bottom >= s.y and (not best or s.y < best.y) then
      best = s
    end
  end
  if best and (not b.on_ground or best.y <= bottom) then
    b.y = best.y - b.h
    b.vy = 0
    b.on_ground = true
    b.ground_solid = best.id
    return true
  end
  return false
end

-- Lleva a un cuerpo con el sólido sobre el que estaba (b.ground_solid):
-- se mueve lo mismo que se ha movido el sólido en este fotograma. Se llama
-- ANTES de mover al cuerpo (los sólidos se mueven antes que nadie).
function Physics.carry(b, solids)
  if not b.ground_solid or not solids then return end
  for _, s in ipairs(solids) do
    if s.id == b.ground_solid then
      b.x = b.x + (s.x - (s.prev_x or s.x))
      b.y = b.y + (s.y - (s.prev_y or s.y))
      return
    end
  end
  b.ground_solid = nil  -- el sólido ya no existe (un bloque que se ha caído)
end

-- ¿Está el cuerpo metido en algo sólido: una baldosa sólida o un sólido que
-- se mueve? (Se mira la caja un poco por dentro, para que tocar un borde no
-- cuente.) Si el cuerpo se sale del mundo por los lados, también.
function Physics.blocked(b, solids, level)
  local m = 2
  local inner = { x = b.x + m, y = b.y + m, w = b.w - m * 2, h = b.h - m * 2 }
  if level and level.world_w and (b.x < -0.5 or b.x + b.w > level.world_w + 0.5) then return true end
  local tm = level and level.tilemap
  if tm then
    local xs = { inner.x, inner.x + inner.w / 2, inner.x + inner.w }
    local ys = { inner.y, inner.y + inner.h / 2, inner.y + inner.h }
    for _, px in ipairs(xs) do
      for _, py in ipairs(ys) do
        if Tilemap.solid_at(tm, px, py) then return true end
      end
    end
  end
  for _, s in ipairs(solids or {}) do
    if util.rect_overlap(inner, s) then return true end
  end
  return false
end

-- Empujar y aplastar. Se llama después de Physics.carry, cuando los
-- sólidos ya se han movido: si uno con `push` se ha metido en el cuerpo, lo
-- saca por donde iba el sólido (de lado, o hacia abajo si le baja encima;
-- si sube, el cuerpo se queda encima). Devuelve true si el cuerpo queda
-- APLASTADO: después del empujón sigue metido en una pared, en otro
-- sólido o fuera del mundo. Quien llama decide qué pasa (perder una vida).
function Physics.push(b, solids, level)
  local pushed = false
  for _, s in ipairs(solids or {}) do
    if s.push and s.id ~= b.ground_solid and util.rect_overlap(b, s) then
      local dx, dy = s.x - (s.prev_x or s.x), s.y - (s.prev_y or s.y)
      if dx ~= 0 and math.abs(dx) >= math.abs(dy) then
        b.x = dx > 0 and s.x + s.w or s.x - b.w
        pushed = true
      elseif dy > 0 then
        b.y = s.y + s.h
        if b.vy < 0 then b.vy = 0 end
        pushed = true
      elseif dy < 0 then
        b.y = s.y - b.h
        b.vy, b.on_ground, b.ground_solid = 0, true, s.id
        pushed = true
      end
    end
  end
  if not pushed then return false end
  local others = {}
  for _, s in ipairs(solids) do
    if s.id ~= b.ground_solid then table.insert(others, s) end
  end
  return Physics.blocked(b, others, level)
end

-- ¿Hay un sólido que se mueve bajo el punto (x, y), a menos de max_down px?
-- Devuelve su y o nil. Para las IA (bordes) y las sombras.
function Physics.solid_below(solids, x, y, max_down)
  local best = nil
  for _, s in ipairs(solids or {}) do
    if x >= s.x and x < s.x + s.w and s.y >= y - 1 and s.y <= y + max_down then
      if not best or s.y < best then best = s.y end
    end
  end
  return best
end

function Physics.step(b, level, dt, opts)
  local gravity = opts and opts.gravity or Physics.GRAVITY
  local max_fall = opts and opts.max_fall or Physics.MAX_FALL
  local prev_bottom = b.y + b.h

  -- Niveles del editor: colisión contra el mapa de baldosas (paredes,
  -- techos, plataformas y pendientes). Ver core/tilemap.lua.
  if level.tilemap then
    local was = b.on_ground
    local landed = Tilemap.move(b, level.tilemap, dt,
      { gravity = gravity, max_fall = max_fall, step_up = opts and opts.step_up })
    if level.solids and land_on_solids(b, level.solids, prev_bottom) then
      b.fell = false
      return not was
    end
    return landed
  end

  -- 1. Gravedad (Euler semiimplícito: primero velocidad, luego posición).
  b.vy = math.min(b.vy + gravity * dt, max_fall)

  -- 2. Eje X, limitado a los bordes del mundo.
  b.x = util.clamp(b.x + b.vx * dt, 0, level.world_w - b.w)

  -- 3. Eje Y, con barrido contra el borde superior de cada plataforma.
  local prev_bottom = b.y + b.h
  b.y = b.y + b.vy * dt

  local was_on_ground = b.on_ground
  b.on_ground = false
  if b.vy >= 0 then
    local bottom = b.y + b.h
    for _, plat in ipairs(level.platforms) do
      local overlaps_x = b.x + b.w > plat.x and b.x < plat.x + plat.w
      if overlaps_x and prev_bottom <= plat.y and bottom >= plat.y then
        b.y = plat.y - b.h
        b.vy = 0
        b.on_ground = true
        break
      end
    end
  end

  if level.solids and land_on_solids(b, level.solids, prev_bottom) then
    return not was_on_ground
  end
  return b.on_ground and not was_on_ground
end

return Physics
