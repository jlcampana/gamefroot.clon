-- Sombras automáticas: una elipse en el suelo, bajo los pies de cada
-- personaje. Se configuran en el personaje (data/characters/<id>.json,
-- pestaña General de tools/character-editor.py):
--
--   "shadow": { "style": "alpha", "size": "auto", "opacity": 0.4,
--               "shrink_in_air": true }
--
--   style          "none" | "alpha" (negro semitransparente) | "pattern"
--                  (trama de puntos en damero, como en los juegos de 8/16
--                  bits: se ve bien sobre cualquier fondo sin mezclar colores)
--   size           "auto": el tamaño lo calcula tools/spritelib.py al
--                  empaquetar (la "huella" del sprite: el ancho de los pies
--                  en "side", del cuerpo en "top"); sin sprite, el 90 % de la
--                  caja. "manual": usa los números de abajo.
--   width          (manual) ancho, en fracción del ancho de la caja
--   height         (manual) alto de la elipse en px
--   offset_x/y     (manual) desplazamiento en px del centro de la elipse
--                  (que, sin desplazar, está en la línea del suelo)
--   opacity        opacidad con "alpha" (la trama siempre tapa un 50 %)
--   shrink_in_air  en "side", al saltar la sombra se queda en el suelo y se
--                  hace más pequeña y clara cuanto más alto está
--
-- En "autoscroll" (naves) la sombra es del tamaño del cuerpo, va debajo
-- del centro y desplazada abajo a la derecha, como si volara sobre el
-- suelo (con "auto"; "manual" usa offset_x/y desde el centro).
--
-- Cómo se dibuja: fila a fila (Shadow.rows), con rect_fill de 1 px de alto
-- y transparencia, o con puntos alternos para la trama. Son pocas filas
-- (4-16) por personaje, así que es barato y no ocupa sitio en sprites.png.

local Camera = require("core.camera")
local Tilemap = require("core.tilemap")
local Characters = require("core.characters")
local Physics = require("core.physics")

local Shadow = {}

Shadow.FADE_HEIGHT = 240  -- px de altura a los que la sombra llega al mínimo
Shadow.MIN_SCALE = 0.35   -- tamaño y opacidad mínimos en el aire
Shadow.MAX_DOWN = 600     -- más lejos que esto, no se busca suelo (no hay sombra)

---@class ShadowConfig
---@field style "alpha"|"pattern"
---@field w number          ancho en px
---@field h number          alto en px
---@field ox number
---@field oy number
---@field opacity number
---@field shrink boolean

-- Configuración en píxeles a partir del personaje, la vista y la huella del
-- sprite (px, o nil sin sprite). nil = sin sombra. Función pura (se prueba
-- en tests/lua/test_shadow.lua).
---@return ShadowConfig|nil
function Shadow.resolve(c, view, footprint)
  local s = c.shadow
  if type(s) ~= "table" or (s.style or "none") == "none" then return nil end
  local w, h, ox, oy
  if (s.size or "auto") == "auto" then
    w = footprint or c.size.w * 0.9
    h = util.clamp(util.round(w * (view == "top" and 0.5 or 0.25)), 4, 16)
    ox, oy = 0, 0
    if view == "autoscroll" then
      h = util.clamp(util.round(c.size.h * 0.6), 4, 64)
      ox, oy = util.round(c.size.w * 0.3), util.round(c.size.h * 0.4)
    end
  else
    w = c.size.w * (s.width or 0.9)
    h = s.height or 10
    ox, oy = s.offset_x or 0, s.offset_y or 0
  end
  return {
    style = s.style, w = w, h = h, ox = ox, oy = oy,
    opacity = s.opacity or 0.4,
    shrink = s.shrink_in_air ~= false and view == "side",
  }
end

-- Escala (tamaño y opacidad) a una altura sobre el suelo, en px.
function Shadow.scale(cfg, height)
  if not cfg.shrink or height <= 0 then return 1 end
  return math.max(Shadow.MIN_SCALE, 1 - height / Shadow.FADE_HEIGHT * (1 - Shadow.MIN_SCALE))
end

-- Filas de una elipse de w x h: lista de { dx, width } (dx desde el borde
-- izquierdo de la elipse). Se guardan en caché por tamaño.
local rows_cache = {}

function Shadow.rows(w, h)
  w, h = math.max(1, util.round(w)), math.max(1, util.round(h))
  local key = w * 1000 + h
  if not rows_cache[key] then
    local rows = {}
    for i = 0, h - 1 do
      local t = (i + 0.5) / h * 2 - 1           -- -1 arriba, 1 abajo
      local width = util.round(w * math.sqrt(1 - t * t))
      table.insert(rows, { dx = (w - width) // 2, width = width })
    end
    rows_cache[key] = rows
  end
  return rows_cache[key]
end

-- Y del suelo bajo el punto (x, y) del mundo, o nil (un agujero). level es
-- el de la física: con tilemap o con platforms.
function Shadow.ground(level, x, y)
  -- Plataformas que se mueven y bloques que caen (level.solids).
  local best = Physics.solid_below(level.solids, x, y, Shadow.MAX_DOWN)
  if level.tilemap then
    local g = Tilemap.ground_below(level.tilemap, x, y, Shadow.MAX_DOWN)
    if g and (not best or g < best) then best = g end
    return best
  end
  for _, p in ipairs(level.platforms or {}) do
    if x >= p.x and x < p.x + p.w and p.y >= y - 1 and p.y <= y + Shadow.MAX_DOWN then
      if not best or p.y < best then best = p.y end
    end
  end
  return best
end

-- Configuración del personaje `id` en una vista. Caché del módulo: al
-- guardar el JSON del personaje con el juego abierto, se vuelve a leer.
local configs = {}

local function footprint(sprite, view)
  if not sprite then return nil end
  local ok, data = pcall(usagi.read_json, "anims/" .. sprite .. ".json")
  local f = ok and type(data) == "table" and data.footprint
  return f and f[view] or nil
end

-- sprite: el dibujo con el que sale (nil = el del personaje): la huella y la
-- caja son las de ese dibujo.
---@return ShadowConfig|nil
function Shadow.config(id, view, sprite)
  local key = tostring(id) .. "/" .. view .. "/" .. tostring(sprite)
  if configs[key] == nil then
    local c = Characters.get(id)
    if c then
      local s = Characters.sprite(c, sprite)
      local body = setmetatable({ size = Characters.size(c, s) }, { __index = c })
      configs[key] = Shadow.resolve(body, view, footprint(s, view)) or false
    else
      configs[key] = false
    end
  end
  return configs[key] or nil
end

-- Dibuja una elipse centrada en (cx, cy) de pantalla.
function Shadow.draw_ellipse(cfg, cx, cy, scale)
  local w, h = cfg.w * scale, cfg.h * scale
  local x0 = util.round(cx - w / 2)
  local y0 = util.round(cy - h / 2)
  for i, r in ipairs(Shadow.rows(w, h)) do
    local y = y0 + i - 1
    if cfg.style == "pattern" then
      for x = x0 + r.dx, x0 + r.dx + r.width - 1 do
        if (x + y) % 2 == 0 then
          gfx.px(x, y, gfx.COLOR_BLACK)
        end
      end
    elseif r.width > 0 then
      gfx.rect_fill(x0 + r.dx, y, r.width, 1, gfx.COLOR_BLACK, cfg.opacity * scale)
    end
  end
end

-- Sombra de un cuerpo (tabla con x, y, w, h, kind y, opcional, on_ground).
-- level: el de la física (para buscar el suelo en "side").
function Shadow.draw(body, view, level, cam)
  local cfg = Shadow.config(body.kind, view, body.sprite)
  if not cfg then return end
  local cx = body.x + body.w / 2 + cfg.ox
  local feet = body.y + body.h
  if view == "autoscroll" then feet = body.y + body.h / 2 end  -- vuela: desde el centro
  local ground = feet
  if view == "side" and not body.on_ground then
    ground = Shadow.ground(level, cx, feet)
    if not ground then return end
  end
  -- La elipse queda centrada en la línea del suelo: mitad sobre él, mitad
  -- "apoyada" en la superficie.
  Shadow.draw_ellipse(cfg, Camera.sx(cam, cx), Camera.sy(cam, ground + cfg.oy), Shadow.scale(cfg, ground - feet))
end

-- Sombras de una lista de cuerpos (los muertos se saltan).
function Shadow.draw_all(bodies, view, level, cam)
  for _, b in ipairs(bodies) do
    if b.alive ~= false then
      Shadow.draw(b, view, level, cam)
    end
  end
end

-- Solo para las pruebas: vacía las cachés.
function Shadow._reset()
  configs, rows_cache = {}, {}
end

return Shadow
