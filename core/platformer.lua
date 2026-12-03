-- Controlador de movimiento de plataformas, reutilizable por cualquier
-- personaje de cualquier juego: correr con aceleración, salto variable,
-- "coyote time" y "jump buffer". La física del mundo (gravedad, suelo,
-- plataformas) la pone core/physics.lua.
--
-- Los valores ("tuning") son la sección "side" de data/physics/<personaje>.json
-- y se ajustan con sliders en tools/character-editor.py (pestaña Física).
-- Como es un archivo de data/, `usagi dev` recarga el juego al guardarlo: se
-- puede ajustar con el juego abierto. Ver docs/tecnica/fisicas-y-colisiones.md.
--
-- Uso:
--   local t = Characters.physics("shaia", "side", Platformer.DEFAULTS)
--   local ev = Platformer.move(body, intent, t, level, dt)
--   if ev.jumped then ... end
--   if ev.landed then ... end
--
-- El cuerpo necesita x, y, w, h, vx, vy y on_ground (ver core/physics.lua).
-- Platformer añade y mantiene: coyote, jump_buffer, air_jumps_left.

local Physics = require("core.physics")

local Platformer = {}

-- Valores por defecto (los de Shaia en game_poc, 640x360). Cualquier clave
-- que falte en el JSON se toma de aquí. La caja de colisión es del personaje
-- (data/characters/<id>.json, "size"), no de la física.
Platformer.DEFAULTS = {
  run_speed = 180,      -- px/s, velocidad máxima corriendo
  ground_accel = 1800,  -- px/s², cuánto tarda en alcanzarla en el suelo
  ground_decel = 2400,  -- px/s², cuánto tarda en pararse al soltar
  air_accel = 1200,     -- px/s², control en el aire (menos = más "pesado")
  gravity = 1200,       -- px/s²
  jump_speed = 520,     -- px/s, impulso del salto
  jump_cut = 180,       -- px/s, subida máxima al soltar el botón (salto variable)
  max_fall = 600,       -- px/s, velocidad terminal
  coyote_time = 0.08,   -- s, margen para saltar después de salir de un borde
  jump_buffer = 0.10,   -- s, margen para pulsar saltar antes de tocar el suelo
  air_jumps = 0,        -- saltos extra en el aire (1 = doble salto)
}

-- Altura y duración del salto completo (para mostrarlas o diseñar niveles).
function Platformer.jump_height(t)
  return t.jump_speed * t.jump_speed / (2 * t.gravity)
end

-- Un paso de movimiento. intent = { move_x, jump, jump_held } (ver
-- game/controls.lua). Opciones: can_move (false = no acelera, p. ej. agachado)
-- y can_jump. Devuelve { jumped, landed, air_jump }.
function Platformer.move(b, intent, t, level, dt, opts)
  local can_move = not (opts and opts.can_move == false)
  local can_jump = not (opts and opts.can_jump == false)

  -- 1. Horizontal: acercarse a la velocidad objetivo con aceleración.
  local target = can_move and intent.move_x * t.run_speed or 0
  local accel
  if not b.on_ground then
    accel = t.air_accel
  elseif target ~= 0 then
    accel = t.ground_accel
  else
    accel = t.ground_decel
  end
  b.vx = util.approach(b.vx, target, accel * dt)

  -- 2. Coyote time: se cuenta desde que dejó de pisar suelo. En el suelo
  -- también se recargan los saltos en el aire.
  if b.on_ground then
    b.coyote = t.coyote_time
    b.air_jumps_left = t.air_jumps
  else
    b.coyote = math.max((b.coyote or 0) - dt, 0)
  end

  -- 3. Jump buffer: recuerda la pulsación un instante.
  if intent.jump then
    b.jump_buffer = t.jump_buffer
  else
    b.jump_buffer = math.max((b.jump_buffer or 0) - dt, 0)
  end

  local jumped, air_jump = false, false
  if can_jump and b.jump_buffer > 0 and (b.on_ground or b.coyote > 0) then
    b.vy = -t.jump_speed
    b.on_ground = false
    b.coyote = 0
    b.jump_buffer = 0
    jumped = true
  elseif can_jump and intent.jump and (b.air_jumps_left or 0) > 0 then
    -- Salto en el aire (doble salto): solo con una pulsación nueva, no con
    -- el buffer, para que no se gaste solo al caer de un borde.
    b.vy = -t.jump_speed
    b.air_jumps_left = b.air_jumps_left - 1
    b.jump_buffer = 0
    jumped, air_jump = true, true
  end

  -- 4. Salto variable: al soltar, la subida se limita.
  if not intent.jump_held and b.vy < -t.jump_cut then
    b.vy = -t.jump_cut
  end

  -- 5. Gravedad, movimiento y suelo.
  local landed = Physics.step(b, level, dt, { gravity = t.gravity, max_fall = t.max_fall })
  return { jumped = jumped, landed = landed, air_jump = air_jump }
end

return Platformer
