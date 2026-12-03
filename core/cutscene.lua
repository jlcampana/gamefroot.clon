-- Cinemáticas: una lista de PASOS que se reproducen en orden (retratos,
-- texto letra a letra, ilustraciones, fundidos, bandas de cine, títulos,
-- sonido, cámara, mover personajes). Ver docs/tecnica/cinematicas.md.
--
-- data/cutscenes/<id>.json (y cutscenes/index.json, lo mantiene el editor):
--   { "name": "El rey esqueleto",
--     "style": "radio", "frequency": "140.85",   (opcional) como una llamada por
--                                                radio (el códec de Metal Gear)
--     "steps": [
--       { "do": "letterbox", "on": true },
--       { "do": "portrait", "side": "left", "image": "conejo", "name": "Conejo" },
--       { "do": "say", "side": "left", "text": "¿Quién anda ahí?" },
--       { "do": "end" } ] }
--
-- Pasos ("do"):
--   say          text, side ("left" | "right"), auto (s: pasa solo; sin auto,
--                espera a que se pulse un botón). Aparece letra a letra; un
--                botón a mitad lo enseña entero.
--   portrait     side, image (de data/images.json; sin image, lo quita), name
--   illustration image a pantalla completa (sin image, la quita); time (s) o,
--                sin time, sigue al momento (se queda puesta)
--   title        text grande en el centro, time (s)
--   fade_out / fade_in   time (s): a negro / desde negro
--   letterbox    on (true | false): bandas negras de cine
--   shake        time, intensity      flash  time
--   music        track (nil = parar), loop          sfx  name
--   camera       x, y (px del mundo) o target ("player"), time (s)
--   move         who ("player" o el id de un personaje), x (px), time (s)
--   face         who, dir (-1 | 1)
--   wait         time (s)
--   end          termina
--
-- El estado es solo datos (va en State). Lo que toca el mundo (cámara,
-- personajes, sonido, efectos) lo hace la escena con `hooks`:
--   hooks.sfx(name), hooks.music(track, loop), hooks.shake(time, intensity),
--   hooks.flash(time), hooks.camera(step) -> true al terminar,
--   hooks.move(step, dt, t) -> true al terminar, hooks.face(step)

local Text = require("core.text")
local Config = require("core.config")
local I18n = require("core.i18n")

local Cutscene = {}

Cutscene.CHARS_PER_SECOND = 40
Cutscene.LINES = 3   -- líneas del cuadro de texto

local cache = {}

function Cutscene.load(id)
  if cache[id] == nil then
    local ok, data = pcall(usagi.read_json, "cutscenes/" .. id .. ".json")
    cache[id] = ok and data or false
  end
  return cache[id] or nil
end

function Cutscene.start(id)
  return { id = id, step = 1, t = 0, shown = 0, portraits = {}, speaker = nil, text = nil,
           letterbox = false, fade = 0, fade_from = 0, fade_to = 0, illustration = nil, title = nil,
           done = false }
end

local function next_step(st)
  st.step = st.step + 1
  st.t = 0
  st.shown = 0
end

-- Avanza la cinemática. def = su JSON; advance = se ha pulsado un botón en
-- este fotograma. Devuelve true mientras dure.
function Cutscene.update(st, def, dt, advance, hooks)
  hooks = hooks or {}
  -- Varios pasos instantáneos pueden ir en el mismo fotograma.
  for _ = 1, 64 do
    local s = def.steps[st.step]
    if not s or st.done then
      st.done = true
      return false
    end
    local kind = s["do"]
    if kind == "say" then
      st.speaker, st.text = s.side or "left", I18n.text(s.text) or ""
      local len = Cutscene.length(st.text)
      st.shown = math.min(len, st.shown + Cutscene.CHARS_PER_SECOND * dt)
      st.t = st.t + dt
      local complete = st.shown >= len
      if advance and not complete then
        st.shown = len
        return true
      end
      if not ((complete and advance) or (s.auto and st.t >= s.auto + len / Cutscene.CHARS_PER_SECOND)) then
        return true
      end
      -- Terminado: sigue con los pasos siguientes en este mismo fotograma
      -- (la pulsación ya se ha gastado: no enseña entera la frase siguiente).
      st.text = nil
      next_step(st)
      advance = false
    elseif kind == "portrait" then
      st.portraits[s.side or "left"] = s.image and { image = s.image, name = I18n.text(s.name) } or nil
      next_step(st)
    elseif kind == "illustration" then
      st.illustration = s.image
      if s.time then
        st.t = st.t + dt
        if st.t < s.time then return true end
        st.illustration = nil
      end
      next_step(st)
    elseif kind == "title" then
      st.title = I18n.text(s.text)
      st.t = st.t + dt
      if st.t < (s.time or 2) then return true end
      st.title = nil
      next_step(st)
    elseif kind == "fade_out" or kind == "fade_in" then
      local time = s.time or 0.5
      local from, to = kind == "fade_out" and 0 or 1, kind == "fade_out" and 1 or 0
      st.t = st.t + dt
      st.fade = from + (to - from) * math.min(1, st.t / time)
      if st.t < time then return true end
      st.fade = to
      next_step(st)
    elseif kind == "letterbox" then
      st.letterbox = s.on ~= false
      next_step(st)
    elseif kind == "shake" then
      if hooks.shake then hooks.shake(s.time or 0.3, s.intensity or 4) end
      next_step(st)
    elseif kind == "flash" then
      if hooks.flash then hooks.flash(s.time or 0.1) end
      next_step(st)
    elseif kind == "music" then
      if hooks.music then hooks.music(s.track, s.loop ~= false) end
      next_step(st)
    elseif kind == "sfx" then
      if hooks.sfx then hooks.sfx(s.name) end
      next_step(st)
    elseif kind == "face" then
      if hooks.face then hooks.face(s) end
      next_step(st)
    elseif kind == "camera" or kind == "move" then
      st.t = st.t + dt
      local hook = hooks[kind]
      if hook and not hook(s, dt, st.t) then return true end
      next_step(st)
    elseif kind == "wait" then
      st.t = st.t + dt
      if st.t < (s.time or 1) then return true end
      next_step(st)
    elseif kind == "end" then
      st.done = true
      return false
    else
      next_step(st)  -- un paso que no existe: se salta
    end
  end
  return true
end

-- Texto visible del cuadro (letra a letra, contando caracteres UTF-8).
function Cutscene.visible_text(st)
  if not st.text then return nil end
  local n = math.floor(st.shown)
  local out, count = {}, 0
  for ch in st.text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if count >= n then break end
    table.insert(out, ch)
    count = count + 1
  end
  return table.concat(out)
end

-- Los n primeros caracteres (UTF-8) de un texto.
function Cutscene.prefix(text, n)
  local out, count = {}, 0
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if count >= n then break end
    table.insert(out, ch)
    count = count + 1
  end
  return table.concat(out)
end

-- Cuántos caracteres (no bytes) tiene un texto: para no cortar una tilde.
function Cutscene.length(text)
  local n = 0
  for _ in (text or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
  return n
end

-- --- Dibujo -----------------------------------------------------------------

-- La posición de una imagen en sprites.png, en el idioma del juego: con una
-- versión "<nombre>.<idioma>" (un logotipo traducido, una ilustración
-- distinta), esa; si no, la de siempre (core/i18n.lua).
function Cutscene.image(images, name)
  if not (images and name) then return nil end
  return images[I18n.variant(name, function(v) return images[v] ~= nil end)]
end

-- Una imagen de data/images.json ({nombre = {x, y, w, h}} en sprites.png).
-- w y h (opcionales): dibujarla de ese tamaño (los retratos, en su cuadro;
-- las ilustraciones, a toda la pantalla); si no, a su tamaño. Si falta (su
-- pack no está en este ordenador): un recuadro con su nombre. La usa también
-- el título del kit, para el logotipo. Devuelve el tamaño dibujado.
function Cutscene.draw_image(images, name, x, y, alpha, w, h)
  local r = Cutscene.image(images, name)
  if r then
    w, h = w or r[3], h or r[4]
    gfx.sspr_ex(r[1], r[2], r[3], r[4], x, y, w, h, false, false, 0, gfx.COLOR_TRUE_WHITE, alpha or 1)
    return w, h
  end
  w, h = w or Config.px(192), h or Config.px(192)
  gfx.rect_fill(x, y, w, h, gfx.COLOR_DARK_GRAY, alpha or 1)
  Text.draw(tostring(name), x + Config.px(4), y + Config.px(4), gfx.COLOR_WHITE, { size = "small" })
  return w, h
end
local draw_image = Cutscene.draw_image

-- Cuadro de texto, con el nombre de quien habla (los dos estilos).
-- c = colores { fill, edge, name_bg }.
local function draw_text_box(st, bx, by, bw, bh, lh, c)
  local k = Config.px(1)
  local visible = Cutscene.visible_text(st)
  if not visible then return end
  gfx.rect_fill(bx, by, bw, bh, c.fill, 0.92)
  gfx.rect(bx, by, bw, bh, c.edge)
  local who = st.portraits[st.speaker] and st.portraits[st.speaker].name
  if who then
    local ww = Text.measure(who)
    local nx = st.speaker == "right" and bx + bw - ww - 12 * k or bx + 8 * k
    gfx.rect_fill(nx - 4 * k, by - lh - 4 * k, ww + 8 * k, lh + 4 * k, c.name_bg)
    Text.draw(who, nx, by - lh - 2 * k, gfx.COLOR_YELLOW)
  end
  -- Las líneas se parten con el texto ENTERO (para que una palabra no
  -- salte de línea mientras se escribe) y se enseña lo visible.
  local shown = Cutscene.length(visible)
  for i, line in ipairs(Text.wrap(st.text, bw - 16 * k)) do
    if shown <= 0 then break end
    local n = Cutscene.length(line)
    local part = shown >= n and line or Cutscene.prefix(line, shown)
    Text.draw(part, bx + 8 * k, by + 7 * k + (i - 1) * lh, gfx.COLOR_WHITE)
    shown = shown - n - 1
  end
  if Cutscene.length(st.text) <= st.shown and util.flash(usagi.elapsed, 2) then
    gfx.tri_fill(bx + bw - 18 * k, by + bh - 14 * k, bx + bw - 8 * k, by + bh - 14 * k, bx + bw - 13 * k, by + bh - 8 * k,
      gfx.COLOR_WHITE)
  end
end

-- Medidas de la radio (las comparte la vista previa del editor: tools/cutscene-editor.py).
-- k = Config.px(1): los márgenes y los retratos van a la escala del juego.
function Cutscene.radio_layout(screen_w, screen_h, lh, k)
  k = k or 1
  local bh = lh * Cutscene.LINES + 14 * k
  local by = screen_h - bh - 16 * k
  local gap = 120 * k                               -- hueco de la frecuencia, entre los retratos
  local size = math.min(192 * k, math.floor((screen_w - gap - 32 * k) / 2), by - lh - 40 * k)
  local left = math.floor((screen_w - (2 * size + gap)) / 2)
  return { size = size, y = 20 * k, left_x = left, right_x = left + size + gap, gap = gap,
           box = { x = 16 * k, y = by, w = screen_w - 32 * k, h = bh } }
end

-- Medidas del estilo normal: el cuadro de texto, las bandas de cine y los
-- retratos (encima del cuadro). Las comparte la vista previa del editor.
function Cutscene.layout(screen_w, screen_h, lh, k)
  k = k or 1
  local band = 36 * k
  local bh = lh * Cutscene.LINES + 14 * k
  local by = screen_h - band - bh - 4 * k
  local size = 192 * k
  return { band = band, size = size, portrait_y = by - 4 * k - size,
           left_x = 16 * k, right_x = screen_w - 16 * k - size,
           box = { x = 16 * k, y = by, w = screen_w - 32 * k, h = bh } }
end

-- Estilo "radio" (como el códec de Metal Gear): pantalla oscura, los dos
-- retratos arriba en sus marcos, la frecuencia en verde en medio, el texto
-- debajo y líneas de barrido por encima de todo.
local function draw_radio(st, def, images, screen_w, screen_h)
  local lh = Text.line_height()
  local k = Config.px(1)
  local L = Cutscene.radio_layout(screen_w, screen_h, lh, k)
  gfx.rect_fill(0, 0, screen_w, screen_h, gfx.COLOR_BLACK, 0.96)
  for _, side in ipairs({ "left", "right" }) do
    local x = side == "left" and L.left_x or L.right_x
    local p = st.portraits[side]
    if p then
      draw_image(images, p.image, x, L.y, 1, L.size, L.size)
      if st.text and st.speaker ~= side then
        gfx.rect_fill(x, L.y, L.size, L.size, gfx.COLOR_BLACK, 0.55)
      end
    else
      -- Sin nadie: interferencias.
      gfx.rect_fill(x, L.y, L.size, L.size, gfx.COLOR_DARK_GREEN, 0.35)
      for k = 0, L.size - 1, 6 do
        local w = (math.floor(usagi.elapsed * 37 + k * 13) % 7) * L.size // 8
        gfx.rect_fill(x + (k * 5) % math.max(1, L.size - w), L.y + k, w, 2, gfx.COLOR_GREEN, 0.25)
      end
    end
    gfx.rect(x - 2 * k, L.y - 2 * k, L.size + 4 * k, L.size + 4 * k, gfx.COLOR_GREEN)
  end
  -- La frecuencia y la señal (barras que se mueven cuando alguien habla).
  local mid = L.left_x + L.size + L.gap / 2
  Text.draw(def.frequency or "140.85", mid, L.y + L.size / 2 - Text.line_height({ size = "big" }) / 2, gfx.COLOR_GREEN,
    { size = "big", align = "center" })
  local talking = st.text and Cutscene.length(st.text) > st.shown
  for b = 0, 5 do
    local h = (talking and (2 + (math.floor(usagi.elapsed * 12 + b * 3) % 5) * 3) or 2) * k
    gfx.rect_fill(mid + (b * 7 - 21) * k, L.y + L.size - 8 * k - h, 5 * k, h, gfx.COLOR_GREEN)
  end
  draw_text_box(st, L.box.x, L.box.y, L.box.w, L.box.h, lh,
    { fill = gfx.COLOR_BLACK, edge = gfx.COLOR_GREEN, name_bg = gfx.COLOR_DARK_GREEN })
  -- Líneas de barrido.
  for y = 0, screen_h - 1, 3 do
    gfx.rect_fill(0, y, screen_w, 1, gfx.COLOR_BLACK, 0.25)
  end
end

function Cutscene.draw(st, images, screen_w, screen_h)
  screen_w, screen_h = screen_w or usagi.GAME_W, screen_h or usagi.GAME_H
  local def = Cutscene.load(st.id) or {}
  if def.style == "radio" then
    draw_radio(st, def, images, screen_w, screen_h)
  else
    -- La ilustración, estirada a toda la pantalla: se puede empaquetar pequeña.
    if st.illustration then draw_image(images, st.illustration, 0, 0, 1, screen_w, screen_h) end
    -- El cuadro de texto mide 3 líneas de la fuente del juego (core/text.lua).
    local lh = Text.line_height()
    local L = Cutscene.layout(screen_w, screen_h, lh, Config.px(1))
    if st.letterbox then
      gfx.rect_fill(0, 0, screen_w, L.band, gfx.COLOR_BLACK)
      gfx.rect_fill(0, screen_h - L.band, screen_w, L.band, gfx.COLOR_BLACK)
    end
    -- Retratos: quien no habla, más oscuro. Justo encima del cuadro (la
    -- etiqueta del nombre lo tapa un poco).
    for side, p in pairs(st.portraits) do
      local x = side == "left" and L.left_x or L.right_x
      draw_image(images, p.image, x, L.portrait_y, 1, L.size, L.size)
      if st.text and st.speaker ~= side then
        gfx.rect_fill(x, L.portrait_y, L.size, L.size, gfx.COLOR_BLACK, 0.55)
      end
    end
    local bx, by, bw, bh = L.box.x, L.box.y, L.box.w, L.box.h
    draw_text_box(st, bx, by, bw, bh, lh,
      { fill = gfx.COLOR_DARK_BLUE, edge = gfx.COLOR_WHITE, name_bg = gfx.COLOR_DARK_BLUE })
  end
  if st.title then
    local title = { size = "title", align = "center" }
    Text.draw(st.title, screen_w / 2, (screen_h - Text.line_height(title)) / 2, gfx.COLOR_YELLOW, title)
  end
  if st.fade > 0 then
    gfx.rect_fill(0, 0, screen_w, screen_h, gfx.COLOR_BLACK, st.fade)
  end
end

-- Solo para las pruebas.
function Cutscene._reset()
  cache = {}
end

return Cutscene
