-- "Mira lo que ha pasado": la acción reveal de los disparadores. Cuando un
-- botón abre una puerta lejos, el jugador tiene que enterarse. Modos:
--
--   pan        la cámara viaja hasta el sitio, se queda `time` s y vuelve;
--              el juego se pausa mientras tanto
--   cut        corte directo al sitio `time` s y vuelta; pausa el juego
--   indicator  una flecha en el borde de la pantalla apunta hacia el sitio
--              durante `time` s; el juego sigue
--   none       nada
--   auto       pan si está a menos de dos pantallas, si no indicator
--
-- El estado es solo datos (va en State). La cámara se mueve con su x, y.

local Reveal = {}

Reveal.TRAVEL = 0.6         -- s de viaje de ida (y de vuelta) en "pan"
Reveal.DEFAULT_TIME = 1.0   -- s mirando el sitio (o con la flecha: el doble)

local function clamp_cam(cam, x, y, screen_w, screen_h)
  return util.clamp(x, 0, math.max(0, cam.world_w - screen_w)),
         util.clamp(y, 0, math.max(0, cam.world_h - screen_h))
end

-- Modo real de "auto" según lo lejos que está el sitio.
function Reveal.resolve_mode(mode, cam, target, screen_w, screen_h)
  mode = mode or "auto"
  if mode ~= "auto" then return mode end
  local cx, cy = cam.x + screen_w / 2, cam.y + screen_h / 2
  local tx, ty = target.x + target.w / 2, target.y + target.h / 2
  local far = math.abs(tx - cx) > screen_w * 2 or math.abs(ty - cy) > screen_h * 2
  return far and "indicator" or "pan"
end

-- Empieza a enseñar `target` ({x, y, w, h} del mundo). nil si el modo es "none".
function Reveal.start(cam, target, mode, time, screen_w, screen_h)
  mode = Reveal.resolve_mode(mode, cam, target, screen_w, screen_h)
  if mode == "none" then return nil end
  local tx, ty = clamp_cam(cam, target.x + target.w / 2 - screen_w / 2, target.y + target.h / 2 - screen_h / 2,
    screen_w, screen_h)
  local hold = time or Reveal.DEFAULT_TIME
  return {
    mode = mode, t = 0,
    from_x = cam.x, from_y = cam.y, to_x = tx, to_y = ty,
    hold = mode == "indicator" and hold * 2 or hold,
    target = { x = target.x, y = target.y, w = target.w, h = target.h },
  }
end

-- ¿Pausa el juego? (pan y cut sí; la flecha no.)
function Reveal.pauses(r)
  return r ~= nil and (r.mode == "pan" or r.mode == "cut")
end

-- Duración total.
function Reveal.duration(r)
  if r.mode == "pan" then return Reveal.TRAVEL * 2 + r.hold end
  return r.hold
end

-- Suavizado (empieza y acaba despacio): 0 -> 0, 1 -> 1.
local function smooth(k)
  k = util.clamp(k, 0, 1)
  return k * k * (3 - 2 * k)
end

-- Avanza y mueve la cámara. Devuelve true mientras dure.
function Reveal.update(r, cam, dt)
  r.t = r.t + dt
  local total = Reveal.duration(r)
  if r.mode == "pan" then
    local k
    if r.t < Reveal.TRAVEL then
      k = smooth(r.t / Reveal.TRAVEL)
    elseif r.t < Reveal.TRAVEL + r.hold then
      k = 1
    else
      k = 1 - smooth((r.t - Reveal.TRAVEL - r.hold) / Reveal.TRAVEL)
    end
    cam.x = util.lerp(r.from_x, r.to_x, k)
    cam.y = util.lerp(r.from_y, r.to_y, k)
  elseif r.mode == "cut" then
    if r.t < total then
      cam.x, cam.y = r.to_x, r.to_y
    else
      cam.x, cam.y = r.from_x, r.from_y
    end
  end
  return r.t < total
end

-- Punto del borde de la pantalla hacia el que apunta la flecha (pantalla),
-- y su ángulo. nil si el sitio ya se ve.
function Reveal.indicator(r, cam, screen_w, screen_h, margin)
  margin = margin or 20
  local tx = r.target.x + r.target.w / 2 - cam.x
  local ty = r.target.y + r.target.h / 2 - cam.y
  if tx >= 0 and tx <= screen_w and ty >= 0 and ty <= screen_h then return nil end
  local cx, cy = screen_w / 2, screen_h / 2
  local dx, dy = tx - cx, ty - cy
  local sx = dx ~= 0 and (cx - margin) / math.abs(dx) or math.huge
  local sy = dy ~= 0 and (cy - margin) / math.abs(dy) or math.huge
  local s = math.min(sx, sy)
  return cx + dx * s, cy + dy * s, math.atan(dy, dx)
end

-- Dibuja la flecha (en coordenadas de pantalla).
function Reveal.draw(r, cam, screen_w, screen_h)
  if not r or r.mode ~= "indicator" then return end
  local x, y, a = Reveal.indicator(r, cam, screen_w, screen_h)
  if not (x and y and a) then return end
  if util.flash(r.t, 4) then return end
  local c, s = math.cos(a), math.sin(a)
  local function pt(fx, fy) return x + fx * c - fy * s, y + fx * s + fy * c end
  local x1, y1 = pt(10, 0)
  local x2, y2 = pt(-8, -8)
  local x3, y3 = pt(-8, 8)
  gfx.tri_fill(x1, y1, x2, y2, x3, y3, gfx.COLOR_YELLOW)
  gfx.tri(x1, y1, x2, y2, x3, y3, gfx.COLOR_BLACK)
end

return Reveal
