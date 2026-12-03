-- Iluminación de los niveles: un ambiente (día, atardecer, noche,
-- oscuridad) y luces puntuales y focos, con parpadeo; también luces que
-- llevan los personajes. La pinta el shader de postproceso
-- core/shaders/core_lighting.fs (lo genera scripts/gen-lighting-shader.py y
-- lo copia tools/sync-core.sh a src/shaders/). Ver docs/tecnica/iluminacion.md.
--
-- En el nivel:
--   "lighting": { "enabled": true,
--     "ambient": { "preset": "night" }          o { "preset": "custom",
--                                                   "color": [r, g, b], "strength": 0.4 }
--     "lights": [ { "id": "antorcha_1", "type": "point", "x": 600, "y": 280,
--                   "radius": 160, "color": [255, 200, 120], "intensity": 1,
--                   "flicker": 0.15 },
--                 { "type": "spot", "x": 900, "y": 40, "radius": 300,
--                   "direction": 90, "cone": 40, "softness": 0.3, ... } ] }
-- En un personaje: "light": { "radius": 120, "color": [...], "intensity": 1,
--   "flicker": 0, "offset_x": 0, "offset_y": -40 } (lo sigue).
--
--   color final = color * min(1, ambiente * fuerza + suma de luces)
--   luz = color_luz * intensidad * (1 - d / radio)^2 * cono

local Lighting = {}

Lighting.MAX = 16   -- = MAX_LIGHTS de scripts/gen-lighting-shader.py
Lighting.MAX_UI = 8 -- = MAX_UI: zonas del interfaz que no se oscurecen

Lighting.PRESETS = {
  day = { color = { 255, 255, 255 }, strength = 1.0 },
  dusk = { color = { 255, 170, 140 }, strength = 0.75 },
  night = { color = { 80, 100, 180 }, strength = 0.35 },
  dark = { color = { 40, 40, 60 }, strength = 0.08 },
}

-- Ambiente: color (0..1) y fuerza.
function Lighting.ambient(cfg)
  local a = cfg and cfg.ambient or {}
  local p = Lighting.PRESETS[a.preset or "day"]
  local color = a.color or (p and p.color) or { 255, 255, 255 }
  local strength = a.strength or (p and p.strength) or 1
  return { color[1] / 255, color[2] / 255, color[3] / 255 }, strength
end

-- Parpadeo: un factor entre 1 - flicker y 1, que cambia con el tiempo de
-- forma irregular (suma de senos), distinto para cada luz (seed).
function Lighting.flicker(f, t, seed)
  if not f or f <= 0 then return 1 end
  local n = 0.5 + 0.25 * math.sin(t * 13.1 + seed * 1.7) + 0.25 * math.sin(t * 7.3 + seed * 3.1)
  return 1 - f * n
end

-- Coseno de la media apertura de un foco (cone en grados).
local function cos_half(cone)
  return math.cos(math.rad((cone or 40) / 2))
end

-- Luces en PANTALLA listas para el shader: las del nivel (menos las
-- apagadas, off[id]) y las de los personajes (bodies con .light), con el
-- parpadeo aplicado, sin las que no tocan la pantalla y, si hay más de MAX,
-- las más cercanas al centro.
function Lighting.collect(cfg, bodies, cam, t, screen_w, screen_h, off)
  local list = {}
  local function add(l, x, y, seed)
    local r = l.radius or 120
    local sx, sy = x - cam.x, y - cam.y
    if sx + r < 0 or sy + r < 0 or sx - r > screen_w or sy - r > screen_h then return end
    local c = l.color or { 255, 255, 255 }
    local spot = { 0, 0, -2, 0 }
    if l.type == "spot" then
      local a = math.rad(l.direction or 90)
      spot = { math.cos(a), math.sin(a), cos_half(l.cone), l.softness or 0.3 }
    end
    local dx, dy = sx - screen_w / 2, sy - screen_h / 2
    table.insert(list, {
      x = sx, y = sy, r = r, intensity = (l.intensity or 1) * Lighting.flicker(l.flicker, t, seed),
      color = { c[1] / 255, c[2] / 255, c[3] / 255 }, spot = spot, d2 = dx * dx + dy * dy,
    })
  end
  for i, l in ipairs(cfg and cfg.lights or {}) do
    if not (off and l.id and off[l.id]) then add(l, l.x, l.y, i) end
  end
  for i, b in ipairs(bodies or {}) do
    local l = b.light
    if l and not b.out and b.alive ~= false then
      add(l, b.x + b.w / 2 + (l.offset_x or 0), b.y + b.h / 2 + (l.offset_y or 0), 100 + i)
    end
  end
  table.sort(list, function(a, b) return a.d2 < b.d2 end)
  while #list > Lighting.MAX do table.remove(list) end
  return list
end

-- La fórmula del shader para un punto (x, y) de pantalla: el factor (r, g,
-- b) por el que se multiplica el color. (Para las pruebas y para que el
-- editor de niveles la copie: tools/levelmech.py.)
function Lighting.factor(ambient, strength, lights, x, y)
  local f = { ambient[1] * strength, ambient[2] * strength, ambient[3] * strength }
  for _, l in ipairs(lights) do
    local dx, dy = x - l.x, y - l.y
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist < l.r then
      local k = 1 - dist / l.r
      local fall = k * k
      if l.spot[3] > -1.5 and dist > 0.5 then
        local c = (dx * l.spot[1] + dy * l.spot[2]) / dist
        local inner = math.max(l.spot[3] + (1 - l.spot[3]) * l.spot[4], l.spot[3] + 0.0001)
        local e = util.clamp((c - l.spot[3]) / (inner - l.spot[3]), 0, 1)
        fall = fall * e * e * (3 - 2 * e)   -- smoothstep, como en GLSL
      end
      for i = 1, 3 do f[i] = f[i] + l.color[i] * l.intensity * fall end
    end
  end
  for i = 1, 3 do f[i] = math.min(1, f[i]) end
  return f
end

-- --- Aplicar (shader) ------------------------------------------------------

local active = false

-- El interfaz NO se oscurece. El shader es un postproceso (se aplica a la
-- imagen entera al final del fotograma), así que lo que dibuja el interfaz
-- (marcador, minimapa, avisos, tienda...) apunta su caja con Lighting.ui
-- mientras se dibuja, y Lighting.apply la manda al shader. Es una lista de
-- un solo fotograma (se vacía al aplicar), no estado del juego: por eso no
-- va en State.
local ui_rects = {}

-- Apunta una zona (en coordenadas de pantalla) que la luz no debe oscurecer.
-- Caben Lighting.MAX_UI; las que sobren, se juntan en la última.
function Lighting.ui(x, y, w, h)
  if w <= 0 or h <= 0 then return end
  local r = { x, y, w, h }
  if #ui_rects < Lighting.MAX_UI then
    table.insert(ui_rects, r)
  else
    local last = ui_rects[#ui_rects]
    local x0, y0 = math.min(last[1], x), math.min(last[2], y)
    local x1, y1 = math.max(last[1] + last[3], x + w), math.max(last[2] + last[4], y + h)
    ui_rects[#ui_rects] = { x0, y0, x1 - x0, y1 - y0 }
  end
end

-- Las zonas apuntadas en este fotograma (para las pruebas).
function Lighting.ui_rects()
  return ui_rects
end

-- Pone el shader y sus uniforms para este fotograma. Las zonas que no se
-- oscurecen: las de Lighting.ui y las de hud = { {x, y, w, h}, ... }.
function Lighting.apply(cfg, lights, hud, ambient_override)
  if not active then
    gfx.shader_set("core_lighting")
    active = true
  end
  local amb, strength = Lighting.ambient(ambient_override or cfg)
  gfx.shader_uniform("u_resolution", { usagi.GAME_W, usagi.GAME_H })
  gfx.shader_uniform("u_ambient", { amb[1], amb[2], amb[3], strength })
  for _, r in ipairs(hud or {}) do Lighting.ui(r[1], r[2], r[3], r[4]) end
  for i = 1, Lighting.MAX_UI do
    local r = ui_rects[i]
    gfx.shader_uniform("u_ui" .. (i - 1), r and { r[1], r[2], r[3], r[4] } or { 0, 0, 0, 0 })
  end
  ui_rects = {}
  for i = 0, Lighting.MAX - 1 do
    local l = lights[i + 1]
    if l then
      gfx.shader_uniform("u_light" .. i, { l.x, l.y, l.r, l.intensity })
      gfx.shader_uniform("u_color" .. i, l.color)
      gfx.shader_uniform("u_spot" .. i, l.spot)
    else
      gfx.shader_uniform("u_light" .. i, { 0, 0, 0, 0 })
    end
  end
end

-- Quita el shader (nivel sin iluminación, cinemáticas, menús...).
function Lighting.off()
  ui_rects = {}
  if active then
    gfx.shader_set(nil)
    active = false
  end
end

return Lighting
