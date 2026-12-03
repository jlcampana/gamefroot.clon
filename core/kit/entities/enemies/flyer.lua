-- IA "flyer" (volador): patrulla como un Walker (hereda de él) pero sin
-- suelo y ondulando en vertical. Ejemplo de herencia en dos niveles:
-- Enemy -> Walker -> Flyer. opts: min_x, max_x.
-- Física (data/physics/<personaje>.json, vista side): speed, amplitude (px
-- arriba y abajo) y wave_speed (rapidez de la ondulación).

local class = require("core.class")
local Walker = require("core.kit.entities.enemies.walker")

local Flyer = class.new(Walker)

Flyer.stats = {
  hp = 1,
  points = 200,
}

Flyer.physics = {
  side = { speed = 90, amplitude = 32, wave_speed = 3 },
}

function Flyer.init(e, opts)
  Flyer.super.init(e, { min_x = opts.min_x, max_x = opts.max_x })
  e.flies = true
  e.base_y = e.y
  e.wave = math.random() * math.pi * 2
end

function Flyer.pose(_e)
  return "fly"
end

function Flyer.update(e, ctx, dt)
  Flyer.super.update(e, ctx, dt)
  e.wave = e.wave + dt * e.wave_speed
  e.y = e.base_y + math.sin(e.wave) * e.amplitude
end

return Flyer
