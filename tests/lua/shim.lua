---@diagnostic disable: duplicate-set-field, lowercase-global
-- (Redefine a propósito las globales del motor: los avisos no aplican aquí.)
-- Sustitutos mínimos de las globales de Usagi para probar core/ fuera del
-- motor. Solo lo que usa la lógica (no el dibujo). Si un módulo de core/
-- empieza a usar otra función de util, añádela aquí con el mismo
-- comportamiento que la de Usagi (docs/tecnica/usagi/usagi-reference.md, sección util).

usagi = {
  GAME_W = 640,
  GAME_H = 360,
  SPRITE_SIZE = 256,
  IS_DEV = false,
  elapsed = 0,
  read_json = function(path) error("read_json no disponible en las pruebas: " .. path) end,
}

util = {}

function util.clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function util.sign(v)
  return v > 0 and 1 or (v < 0 and -1 or 0)
end

function util.round(v)
  return math.floor(v + 0.5)
end

function util.approach(current, target, max_delta)
  if current < target then return math.min(current + max_delta, target) end
  return math.max(current - max_delta, target)
end

function util.lerp(a, b, t)
  return a + (b - a) * t
end

function util.vec_normalize(v)
  local len = math.sqrt(v.x * v.x + v.y * v.y)
  if len == 0 then return { x = 0, y = 0 } end
  return { x = v.x / len, y = v.y / len }
end

function util.rect_overlap(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

function util.circ_rect_overlap(c, r)
  local nx = util.clamp(c.x, r.x, r.x + r.w)
  local ny = util.clamp(c.y, r.y, r.y + r.h)
  local dx, dy = c.x - nx, c.y - ny
  return dx * dx + dy * dy <= c.r * c.r
end

-- gfx: constantes que algunos módulos leen al cargarse.
gfx = setmetatable({}, {
  __index = function(_, k)
    if type(k) == "string" and k:sub(1, 6) == "COLOR_" then return 1 end
    return function() end
  end,
})
