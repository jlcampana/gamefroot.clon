-- Sigilo (estilo Metal Gear): ver sin ser visto. Ver docs/tecnica/sigilo.md.
--
--   - CONO DE VISIÓN: distancia (range) y apertura (fov, en grados), hacia
--     donde mira el guardia; la línea de visión se corta con las paredes
--     (Tilemap.ray).
--   - ESCONDERSE: quieto sobre un suelo que esconde (hierba alta), no se te ve.
--   - ALARMA global del nivel, con fases:
--       normal  -> (te ven) -> alert -> (dejan de verte alert_time s)
--       -> evasion (te buscan donde te vieron, cuenta atrás evasion_time s)
--       -> normal.  Si te vuelven a ver en evasión, otra vez alert.
--   - RUIDO: disparar hace ruido en un radio; los guardias que lo oyen van a
--     mirar.
--
-- Todo es lógica pura con datos (se prueba en tests/lua/test_stealth.lua).

local Tilemap = require("core.tilemap")

local Stealth = {}

Stealth.DEFAULTS = { alert_time = 5, evasion_time = 10 }

-- ¿Está el punto (tx, ty) dentro del cono? eye = {x, y}; dir = {x, y}
-- (dirección en la que mira, no hace falta que mida 1); range en px; fov en
-- grados (apertura total).
function Stealth.in_cone(eye, dir, range, fov, tx, ty)
  local dx, dy = tx - eye.x, ty - eye.y
  local d2 = dx * dx + dy * dy
  if d2 > range * range then return false end
  if d2 < 1 then return true end
  local dl = math.sqrt(dir.x * dir.x + dir.y * dir.y)
  if dl == 0 then return false end
  local cos_a = (dx * dir.x + dy * dir.y) / (math.sqrt(d2) * dl)
  return cos_a >= math.cos(math.rad(fov / 2))
end

-- ¿Ve el guardia al cuerpo `b`? Mira tres puntos (cabeza, centro y pies):
-- basta con que vea uno, dentro del cono y sin pared por medio. tm puede
-- ser nil (sin paredes). hidden = el cuerpo está escondido.
function Stealth.can_see(tm, eye, dir, range, fov, b, hidden)
  if hidden then return false end
  local cx = b.x + b.w / 2
  for _, py in ipairs({ b.y + 4, b.y + b.h / 2, b.y + b.h - 4 }) do
    if Stealth.in_cone(eye, dir, range, fov, cx, py) and (not tm or Tilemap.ray(tm, eye.x, eye.y, cx, py)) then
      return true
    end
  end
  return false
end

-- ¿Está escondido? Quieto (sin velocidad) con los pies sobre un suelo que
-- esconde.
function Stealth.hidden(tm, b)
  if not tm or (b.vx or 0) ~= 0 or (b.vy or 0) ~= 0 then return false end
  local cell = Tilemap.get(tm, math.floor((b.x + b.w / 2) / tm.ts), math.floor((b.y + b.h - 2) / tm.ts))
  return cell ~= nil and cell.hide == true
end

-- --- Alarma ----------------------------------------------------------------

function Stealth.new_alarm()
  return { phase = "normal", t = 0, last_seen = nil, raised = 0 }
end

-- Un guardia te ve en (x, y): alerta (o la mantiene).
function Stealth.raise(a, x, y)
  if a.phase ~= "alert" then a.raised = a.raised + 1 end
  a.phase, a.t = "alert", 0
  a.last_seen = { x = x, y = y }
end

-- Avanza la alarma. cfg = { alert_time, evasion_time }. Devuelve la fase.
function Stealth.update_alarm(a, cfg, dt)
  cfg = cfg or Stealth.DEFAULTS
  a.t = a.t + dt
  if a.phase == "alert" and a.t >= (cfg.alert_time or Stealth.DEFAULTS.alert_time) then
    a.phase, a.t = "evasion", 0
  elseif a.phase == "evasion" and a.t >= (cfg.evasion_time or Stealth.DEFAULTS.evasion_time) then
    a.phase, a.t, a.last_seen = "normal", 0, nil
  end
  return a.phase
end

-- Segundos que quedan de la fase (para el marcador).
function Stealth.remaining(a, cfg)
  cfg = cfg or Stealth.DEFAULTS
  if a.phase == "alert" then return (cfg.alert_time or 5) - a.t end
  if a.phase == "evasion" then return (cfg.evasion_time or 10) - a.t end
  return 0
end

-- --- Ruido -----------------------------------------------------------------

-- ¿Oye un ruido en (nx, ny) de radio r el guardia que está en (x, y)?
function Stealth.hears(x, y, nx, ny, r)
  local dx, dy = nx - x, ny - y
  return dx * dx + dy * dy <= r * r
end

return Stealth
