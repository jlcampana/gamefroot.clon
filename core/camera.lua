-- Cámara 2D. Usagi no tiene transformaciones de cámara: todo gfx.* dibuja en
-- coordenadas de pantalla, así que las entidades restan la posición de la
-- cámara al dibujar (Camera.sx / Camera.sy).
--
-- Modos:
--   "side"  scroll horizontal: sigue al objetivo en X, con anticipación hacia
--           donde mira; Y fija abajo del mundo (o sigue en Y si follow_y).
--   "top"   vista desde arriba: sigue al objetivo en X e Y.
--   "fixed" no se mueve (pantallas fijas, menús, arenas de una pantalla).
--   "screens" por pantallas, como Zelda: el mundo se divide en una rejilla
--           de pantallas (GAME_W x GAME_H). La cámara se queda quieta
--           mientras el objetivo está en la misma pantalla y, al cruzar el
--           borde, se DESLIZA a la siguiente en `slide_time` s. Mientras se
--           desliza, Camera.sliding(cam) es true y la escena pausa el juego.
--   "autoscroll" avanza SOLA (matamarcianos): scroll_dir ("up" | "down" |
--           "left" | "right") a scroll_speed px/s, desde el principio del
--           mundo en esa dirección hasta el final, donde se para
--           (Camera.scroll_done). En el otro eje sigue al objetivo, si el
--           mundo es más grande que la pantalla. cam.travel = píxeles
--           recorridos (las oleadas y los disparadores "scroll" lo miran).
--           La escena mantiene a los jugadores dentro (Camera.keep_inside).
--
-- cam.view es la VISTA del nivel ("side" | "top"), aparte del modo: un
-- Zelda es view "top" con mode "screens". Lo que depende de la vista (el
-- dibujo, el modo debug...) mira cam.view, no cam.mode.
--
-- La cámara es solo datos: se guarda en State y se opera con estas funciones.

local Camera = {}

function Camera.new(opts)
  return {
    mode = opts.mode or "side",
    view = opts.view or (opts.mode == "top" and "top" or "side"),
    x = 0,
    y = 0,
    world_w = opts.world_w or usagi.GAME_W,
    world_h = opts.world_h or usagi.GAME_H,
    smoothing = opts.smoothing or 8,    -- mayor = sigue más rápido
    look_ahead = opts.look_ahead or 80, -- solo "side": píxeles por delante
    follow_y = opts.follow_y or false,  -- solo "side": seguir también en Y
    slide_time = opts.slide_time or 0.5, -- solo "screens": s del deslizamiento
    slide = nil,                        -- solo "screens": deslizamiento en curso
    scroll_dir = opts.scroll_dir or "up", -- solo "autoscroll"
    scroll_speed = opts.scroll_speed or 40,
    travel = 0,
  }
end

-- --- Autoscroll ---------------------------------------------------------------

local AXIS = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

-- Dirección del avance (dx, dy: -1, 0 o 1).
function Camera.scroll_vector(cam)
  local a = AXIS[cam.scroll_dir] or AXIS.up
  return a[1], a[2]
end

local function max_xy(cam)
  return math.max(0, cam.world_w - usagi.GAME_W), math.max(0, cam.world_h - usagi.GAME_H)
end

-- Dónde empieza: al principio del mundo según la dirección (subiendo, abajo
-- del todo; hacia la derecha, a la izquierda del todo...).
local function scroll_start(cam)
  local dx, dy = Camera.scroll_vector(cam)
  local mx, my = max_xy(cam)
  return dx < 0 and mx or 0, dy < 0 and my or 0
end

-- Cuánto queda por recorrer (px).
function Camera.scroll_left(cam)
  local dx, dy = Camera.scroll_vector(cam)
  local mx, my = max_xy(cam)
  if dx > 0 then return mx - cam.x end
  if dx < 0 then return cam.x end
  if dy > 0 then return my - cam.y end
  return cam.y
end

-- ¿Ha llegado al final del recorrido?
function Camera.scroll_done(cam)
  return cam.mode == "autoscroll" and Camera.scroll_left(cam) <= 0
end

local function follow_autoscroll(cam, target, dt)
  local dx, dy = Camera.scroll_vector(cam)
  local mx, my = max_xy(cam)
  local step = math.min(cam.scroll_speed * dt, math.max(0, Camera.scroll_left(cam)))
  cam.x = util.clamp(cam.x + dx * step, 0, mx)
  cam.y = util.clamp(cam.y + dy * step, 0, my)
  cam.travel = cam.travel + step
  -- El otro eje sigue al objetivo (si cabe moverse).
  if target then
    local t = math.min(1, cam.smoothing * dt)
    if dx == 0 then
      cam.x = util.lerp(cam.x, util.clamp(target.x + target.w / 2 - usagi.GAME_W / 2, 0, mx), t)
    else
      cam.y = util.lerp(cam.y, util.clamp(target.y + target.h / 2 - usagi.GAME_H / 2, 0, my), t)
    end
  end
end

-- Mete el cuerpo b dentro de la pantalla (los jugadores en un autoscroll:
-- el borde que avanza los empuja). Devuelve cuánto se ha movido (dx, dy).
function Camera.keep_inside(cam, b, screen_w, screen_h)
  screen_w, screen_h = screen_w or usagi.GAME_W, screen_h or usagi.GAME_H
  local x = util.clamp(b.x, cam.x, cam.x + screen_w - b.w)
  local y = util.clamp(b.y, cam.y, cam.y + screen_h - b.h)
  local mx, my = x - b.x, y - b.y
  b.x, b.y = x, y
  return mx, my
end

-- Pantalla (columna, fila, desde 0) en la que está un punto del mundo.
function Camera.screen_of(x, y)
  return math.floor(x / usagi.GAME_W), math.floor(y / usagi.GAME_H)
end

-- Esquina de una pantalla, sin salirse del mundo (la última puede ser más
-- pequeña que una pantalla: entonces se ajusta al borde).
local function screen_origin(cam, col, row)
  return util.clamp(col * usagi.GAME_W, 0, math.max(0, cam.world_w - usagi.GAME_W)),
         util.clamp(row * usagi.GAME_H, 0, math.max(0, cam.world_h - usagi.GAME_H))
end

-- ¿Se está deslizando a otra pantalla? (La escena pausa el juego.)
function Camera.sliding(cam)
  return cam.slide ~= nil
end

local function target_position(cam, t)
  local tx = t.x + t.w / 2 - usagi.GAME_W / 2
  local ty = t.y + t.h / 2 - usagi.GAME_H / 2

  if cam.mode == "side" then
    tx = tx + (t.facing or 0) * cam.look_ahead
    if not cam.follow_y then
      ty = cam.world_h - usagi.GAME_H
    end
  elseif cam.mode == "fixed" then
    tx, ty = cam.x, cam.y
  end

  tx = util.clamp(tx, 0, math.max(0, cam.world_w - usagi.GAME_W))
  ty = util.clamp(ty, 0, math.max(0, cam.world_h - usagi.GAME_H))
  return tx, ty
end

-- Modo "screens": quieta en la pantalla del objetivo; si ha cambiado de
-- pantalla, empieza (o sigue) el deslizamiento.
local function follow_screens(cam, target, dt)
  if cam.slide then
    local sl = cam.slide
    sl.t = sl.t + dt
    local k = math.min(1, sl.t / cam.slide_time)
    cam.x = util.lerp(sl.from_x, sl.to_x, k)
    cam.y = util.lerp(sl.from_y, sl.to_y, k)
    if k >= 1 then cam.slide = nil end
    return
  end
  local col, row = Camera.screen_of(target.x + target.w / 2, target.y + target.h / 2)
  local tx, ty = screen_origin(cam, col, row)
  if tx ~= cam.x or ty ~= cam.y then
    cam.slide = { t = 0, from_x = cam.x, from_y = cam.y, to_x = tx, to_y = ty }
  end
end

-- Sigue al objetivo (cualquier tabla con x, y, w, h y opcionalmente facing).
function Camera.follow(cam, target, dt)
  if cam.mode == "autoscroll" then
    return follow_autoscroll(cam, target, dt)
  end
  if cam.mode == "screens" then
    return follow_screens(cam, target, dt)
  end
  local tx, ty = target_position(cam, target)
  local t = math.min(1, cam.smoothing * dt)
  cam.x = util.lerp(cam.x, tx, t)
  cam.y = util.lerp(cam.y, ty, t)
end

-- Coloca la cámara al instante (al empezar un nivel o tras un respawn).
function Camera.snap(cam, target)
  if cam.mode == "screens" then
    cam.slide = nil
    cam.x, cam.y = screen_origin(cam, Camera.screen_of(target.x + target.w / 2, target.y + target.h / 2))
    return
  end
  if cam.mode == "autoscroll" then
    -- Al principio del recorrido, centrada en el objetivo en el otro eje.
    cam.x, cam.y = scroll_start(cam)
    cam.travel = 0
    local mx, my = max_xy(cam)
    local dx = Camera.scroll_vector(cam)
    if target and dx == 0 then cam.x = util.clamp(target.x + target.w / 2 - usagi.GAME_W / 2, 0, mx) end
    if target and dx ~= 0 then cam.y = util.clamp(target.y + target.h / 2 - usagi.GAME_H / 2, 0, my) end
    return
  end
  cam.x, cam.y = target_position(cam, target)
end

-- Mundo -> pantalla. Redondea para que el pixel art no tiemble.
function Camera.sx(cam, x)
  return util.round(x - util.round(cam.x))
end

function Camera.sy(cam, y)
  return util.round(y - util.round(cam.y))
end

-- ¿El rectángulo {x, y, w, h} (en mundo) es visible? Útil para no dibujar ni
-- actualizar lo que está fuera de pantalla.
function Camera.is_visible(cam, r, margin)
  margin = margin or 0
  return util.rect_overlap(r, {
    x = cam.x - margin,
    y = cam.y - margin,
    w = usagi.GAME_W + margin * 2,
    h = usagi.GAME_H + margin * 2,
  })
end

return Camera
