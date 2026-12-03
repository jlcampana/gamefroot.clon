-- Herencia mínima para tablas de comportamiento ("clases").
--
-- Las clases son módulos con funciones y heredan de su base vía metatabla.
-- Las INSTANCIAS no llevan metatabla: son tablas planas con un campo `kind`
-- que se resuelve contra un registro (ver entities/enemies/init.lua). Así
-- viven en State, sobreviven a la recarga en vivo y, al editar una clase, las
-- instancias existentes usan el código nuevo en el siguiente frame.
--
--   local Enemy = class.new()
--   local Walker = class.new(Enemy)
--   function Walker.update(e, ctx, dt)
--     Walker.super.update(e, ctx, dt)  -- llamar al método de la base
--   end

local class = {}

function class.new(base)
  local c = { super = base }
  if base then
    setmetatable(c, { __index = base })
  end
  return c
end

-- true si `c` es `base` o hereda de ella.
function class.is_a(c, base)
  while c do
    if c == base then return true end
    c = c.super
  end
  return false
end

-- Fusiona el campo `field` (una tabla) de toda la cadena, base primero e
-- hija después, de modo que cada subclase solo declara lo que cambia:
--   class.merged(Guard, "stats")  ->  Enemy.stats + Guard.stats
function class.merged(c, field)
  local chain = {}
  while c do
    table.insert(chain, 1, c)
    c = c.super
  end
  local out = {}
  for _, k in ipairs(chain) do
    for key, value in pairs(rawget(k, field) or {}) do
      out[key] = value
    end
  end
  return out
end

return class
