-- Modo debug: dibuja encima del juego las cajas de colisión, coordenadas,
-- velocidades y estados de los personajes, la visión de los enemigos y la
-- geometría del nivel; y permite ocultar capas, ser invencible y cámara lenta.
--
-- Se activa:
--   - al lanzar el juego con   tools/dev.sh <juego> --debug   (más opciones:
--     --god invencible, --slow 0.5 cámara lenta)
--   - con F1 durante el juego (solo en modo desarrollo)
-- Con el debug activo, F2 abre el menú de opciones y las teclas 0-9, S y L las
-- cambian. Todo se guarda en State.debug / State.debug_opts (sobrevive a la
-- recarga en vivo).
--
-- Uso en una escena:
--   - en update (lo hace main.lua):  Debug.update(); dt = dt * Debug.time_scale()
--   - al dibujar capas que se pueden ocultar:  if Debug.show("tiles") then ... end
--   - al final de draw:
--       if State.debug then
--         Debug.draw(cam, { players = list, enemies = list, bullets = list,
--                           platforms = rects, tilemap = tm, vision = shapes,
--                           zones = {{x, y, w, h, label, kind = "trigger"|"mechanism", done}},
--                           info = {"texto extra"} })
--       end
--   - para la invencibilidad:  if Debug.option("god") then ... end
--
-- De cada entidad muestra lo que tenga de: kind, state, x, y, vx, vy,
-- on_ground, hp/max_hp, facing, anim. No hace falta registrar nada.

local Camera = require("core.camera")

local Debug = {}

local COLORS = {
  player = gfx.COLOR_GREEN,
  enemy = gfx.COLOR_RED,
  bullet = gfx.COLOR_YELLOW,
  vision = gfx.COLOR_ORANGE,
  solid = gfx.COLOR_WHITE,
  oneway = gfx.COLOR_YELLOW,
  slope = gfx.COLOR_PEACH,
  trigger = gfx.COLOR_BLUE,
  trigger_done = gfx.COLOR_DARK_GRAY,
  mechanism = gfx.COLOR_PINK,
  text = gfx.COLOR_WHITE,
  menu_on = gfx.COLOR_GREEN,
  menu_off = gfx.COLOR_DARK_GRAY,
}

-- Opciones del menú (F2). key: tecla numérica. kind: "flag" (sí/no) o
-- "cycle" (recorre values). Los valores por defecto están en `default`.
Debug.OPTIONS = {
  { id = "boxes", key = 1, label = "Cajas de colision", kind = "flag", default = true },
  { id = "labels", key = 2, label = "Datos de personajes", kind = "flag", default = true },
  { id = "vision", key = 3, label = "Vision de enemigos", kind = "flag", default = true },
  { id = "geometry", key = 4, label = "Geometria del mapa", kind = "flag", default = true },
  { id = "layer_background", key = 5, label = "Capa: fondo y parallax", kind = "flag", default = true },
  { id = "layer_decor", key = 6, label = "Capa: decorados", kind = "flag", default = true },
  { id = "layer_tiles", key = 7, label = "Capa: baldosas", kind = "flag", default = true },
  { id = "layer_shadows", key = "S", label = "Capa: sombras", kind = "flag", default = true },
  { id = "layer_lighting", key = "L", label = "Iluminacion", kind = "flag", default = true },
  { id = "god", key = 8, label = "Invencible", kind = "flag", default = false },
  { id = "slow", key = 9, label = "Velocidad", kind = "cycle", values = { 1, 0.5, 0.25, 0.1 }, default = 1 },
  { id = "panel", key = 0, label = "Panel de informacion", kind = "flag", default = true },
}

local KEYS = {}
for _, o in ipairs(Debug.OPTIONS) do
  KEYS[o.id] = input["KEY_" .. o.key]
end

-- Lee data/dev.json (lo escribe tools/dev.sh). Sin archivo, tabla vacía.
function Debug.dev_options()
  local ok, data = pcall(usagi.read_json, "dev.json")
  return ok and data or {}
end

-- Opciones actuales (las crea con sus valores por defecto la primera vez).
function Debug.options()
  if not State.debug_opts then
    State.debug_opts = {}
    for _, o in ipairs(Debug.OPTIONS) do
      State.debug_opts[o.id] = o.default
    end
  end
  return State.debug_opts
end

-- Valor de una opción. Con el debug apagado, el juego se comporta como
-- siempre: capas visibles, velocidad normal y sin invencibilidad.
local NORMAL = { slow = 1, god = false }

function Debug.option(id)
  if not State.debug then
    if NORMAL[id] ~= nil then return NORMAL[id] end
    if id:sub(1, 6) == "layer_" then return true end
  end
  return Debug.options()[id]
end

-- ¿Se dibuja esta capa? name: "background" | "decor" | "tiles" | "shadows" | "lighting".
function Debug.show(name)
  return Debug.option("layer_" .. name) ~= false
end

-- Factor por el que se multiplica dt (cámara lenta).
function Debug.time_scale()
  return Debug.option("slow") or 1
end

-- Aplica opciones que vienen de tools/dev.sh (data/dev.json).
function Debug.apply_dev(dev)
  local opts = Debug.options()
  if dev.god then opts.god = true end
  if dev.slow then opts.slow = dev.slow end
end

-- Teclas: F2 abre/cierra el menú; con el menú abierto, 0-9 y S cambian opciones.
-- Lo llama main.lua en cada _update (solo hace algo con el debug activo).
function Debug.update()
  if not State.debug then return end
  local opts = Debug.options()
  if input.key_pressed(input.KEY_F2) then
    State.debug_menu = not State.debug_menu
  end
  if not State.debug_menu then return end
  for _, o in ipairs(Debug.OPTIONS) do
    if KEYS[o.id] and input.key_pressed(KEYS[o.id]) then
      if o.kind == "flag" then
        opts[o.id] = not opts[o.id]
      else
        local i = 1
        for j, v in ipairs(o.values) do
          if v == opts[o.id] then i = j end
        end
        opts[o.id] = o.values[i % #o.values + 1]
      end
    end
  end
end

local function fmt(n)
  return string.format("%.0f", n or 0)
end

-- Texto pequeño con fondo semitransparente para que se lea sobre cualquier cosa.
local function label(lines, x, y, color)
  local w = 0
  for _, l in ipairs(lines) do
    w = math.max(w, usagi.measure_text(l))
  end
  local h = #lines * 9 + 2
  y = y - h
  gfx.rect_fill(x - 1, y - 1, w + 4, h + 1, gfx.COLOR_BLACK, 0.65)
  for i, l in ipairs(lines) do
    gfx.text(l, x + 1, y + (i - 1) * 9, color)
  end
end

local function describe(e, cam)
  local lines = {}
  local title = e.kind or "player"
  if e.slot then  -- un jugador: "J1 shaia"
    title = "J" .. e.slot .. " " .. title
  end
  if e.state then
    title = title .. " · " .. tostring(e.state)
  end
  table.insert(lines, title)
  table.insert(lines, "x " .. fmt(e.x) .. "  y " .. fmt(e.y))
  if e.vx or e.vy then
    table.insert(lines, "vx " .. fmt(e.vx) .. "  vy " .. fmt(e.vy))
  end
  local flags = {}
  if e.on_ground ~= nil and cam.view ~= "top" then  -- en vista cenital no hay suelo
    table.insert(flags, e.on_ground and "suelo" or "aire")
  end
  if e.facing then
    table.insert(flags, e.facing > 0 and "->" or "<-")
  end
  if e.hp then
    table.insert(flags, "hp " .. e.hp .. "/" .. (e.max_hp or e.hp))
  end
  if e.anim and e.anim.name then
    table.insert(flags, "anim " .. e.anim.name)
  end
  if #flags > 0 then
    table.insert(lines, table.concat(flags, "  "))
  end
  return lines
end

-- Caja de colisión, punto de los pies y etiqueta de una entidad.
function Debug.body(e, cam, color)
  local opts = Debug.options()
  local x, y = Camera.sx(cam, e.x), Camera.sy(cam, e.y)
  if opts.boxes then
    gfx.rect(x, y, e.w, e.h, color)
    local fx, fy = x + e.w / 2, y + e.h
    gfx.line(fx - 3, fy, fx + 3, fy, color)
    gfx.line(fx, fy - 3, fx, fy, color)
  end
  if opts.labels then
    label(describe(e, cam), x, y - 2, color)
  end
end

-- Zona de visión de un enemigo. shape (lo da la clase del enemigo):
--   { type = "circle", x, y, r }   o   { type = "rect", x, y, w, h }  (mundo)
--   o { type = "cone", x, y, dir = {x, y}, r, fov }  (centinelas)
-- active = true si ahora mismo ve al jugador (se dibuja más marcada).
local function draw_vision(shape, cam)
  local alpha = shape.active and 0.35 or 0.15
  if shape.type == "cone" then
    -- Cono (centinelas): un abanico de triángulos desde el ojo.
    local x, y = Camera.sx(cam, shape.x), Camera.sy(cam, shape.y)
    local a0 = math.atan(shape.dir.y, shape.dir.x)
    local half = math.rad(shape.fov / 2)
    local n = 8
    for i = 0, n - 1 do
      local a1 = a0 - half + 2 * half * i / n
      local a2 = a0 - half + 2 * half * (i + 1) / n
      gfx.tri_fill(x, y, x + math.cos(a1) * shape.r, y + math.sin(a1) * shape.r,
        x + math.cos(a2) * shape.r, y + math.sin(a2) * shape.r, COLORS.vision, alpha)
    end
    gfx.line(x, y, x + math.cos(a0 - half) * shape.r, y + math.sin(a0 - half) * shape.r, COLORS.vision, 0.8)
    gfx.line(x, y, x + math.cos(a0 + half) * shape.r, y + math.sin(a0 + half) * shape.r, COLORS.vision, 0.8)
    return
  end
  if shape.type == "circle" then
    local x, y = Camera.sx(cam, shape.x), Camera.sy(cam, shape.y)
    gfx.circ_fill(x, y, shape.r, COLORS.vision, alpha)
    gfx.circ(x, y, shape.r, COLORS.vision, 0.8)
  else
    local x, y = Camera.sx(cam, shape.x), Camera.sy(cam, shape.y)
    gfx.rect_fill(x, y, shape.w, shape.h, COLORS.vision, alpha)
    gfx.rect(x, y, shape.w, shape.h, COLORS.vision, 0.8)
  end
end

-- Geometría del mapa de baldosas visible: contorno de cada celda según su tipo.
local function draw_tilemap(tm, cam)
  local ts = tm.ts
  local x0 = math.max(0, math.floor(cam.x / ts))
  local y0 = math.max(0, math.floor(cam.y / ts))
  local x1 = math.min(tm.w - 1, math.floor((cam.x + usagi.GAME_W) / ts))
  local y1 = math.min(tm.h - 1, math.floor((cam.y + usagi.GAME_H) / ts))
  for ty = y0, y1 do
    for tx = x0, x1 do
      local cell = tm.cells[ty * tm.w + tx + 1]
      if cell then
        local sx, sy = Camera.sx(cam, tx * ts), Camera.sy(cam, ty * ts)
        if cell.kind == "slope" then
          gfx.line(sx, sy + ts - cell.h0, sx + ts, sy + ts - cell.h1, COLORS.slope)
        elseif cell.kind == "oneway" then
          gfx.line(sx, sy, sx + ts - 1, sy, COLORS.oneway)
        elseif cell.kind == "floor" then  -- suelo pisable: no choca, no se marca
        else
          gfx.rect(sx, sy, ts, ts, COLORS.solid, 0.35)
        end
      end
    end
  end
end

-- Zonas de los disparadores (azul; gris si ya saltaron) y cajas de los
-- mecanismos (rosa), con su nombre y estado.
local function draw_zones(zones, cam)
  for _, z in ipairs(zones) do
    local x, y = Camera.sx(cam, z.x), Camera.sy(cam, z.y)
    local c = z.kind == "mechanism" and COLORS.mechanism or (z.done and COLORS.trigger_done or COLORS.trigger)
    if z.kind ~= "mechanism" then
      gfx.rect_fill(x, y, z.w, z.h, c, 0.15)
    end
    gfx.rect(x, y, z.w, z.h, c, 0.9)
    gfx.text(z.label or "", x + 2, y + 2, c)
  end
end

local function option_value_text(o, v)
  if o.kind == "flag" then
    return v and "SI" or "no"
  end
  return "x" .. tostring(v)
end

local function draw_menu()
  local opts = Debug.options()
  local x, y = usagi.GAME_W - 236, 32
  local h = #Debug.OPTIONS * 11 + 22
  gfx.rect_fill(x - 4, y - 4, 232, h, gfx.COLOR_BLACK, 0.8)
  gfx.rect(x - 4, y - 4, 232, h, gfx.COLOR_WHITE, 0.6)
  gfx.text("OPCIONES DE DEBUG (F2 cierra)", x, y, gfx.COLOR_WHITE)
  for i, o in ipairs(Debug.OPTIONS) do
    local v = opts[o.id]
    local on = (o.kind == "flag" and v) or (o.kind == "cycle" and v ~= o.default)
    local line = string.format("%s  %-24s %s", tostring(o.key), o.label, option_value_text(o, v))
    gfx.text(line, x, y + 6 + i * 11, on and COLORS.menu_on or COLORS.menu_off)
  end
end

function Debug.draw(cam, world)
  local opts = Debug.options()
  if opts.geometry then
    if world.tilemap then
      draw_tilemap(world.tilemap, cam)
    end
    for _, p in ipairs(world.platforms or {}) do
      gfx.rect(Camera.sx(cam, p.x), Camera.sy(cam, p.y), p.w, p.h, COLORS.solid, 0.5)
    end
    draw_zones(world.zones or {}, cam)
  end
  if opts.vision then
    for _, shape in ipairs(world.vision or {}) do
      draw_vision(shape, cam)
    end
  end
  if opts.boxes then
    for _, b in ipairs(world.bullets or {}) do
      gfx.circ(Camera.sx(cam, b.x), Camera.sy(cam, b.y), b.r, COLORS.bullet)
    end
  end
  for _, e in ipairs(world.enemies or {}) do
    Debug.body(e, cam, COLORS.enemy)
  end
  for _, p in ipairs(world.players or {}) do
    Debug.body(p, cam, COLORS.player)
  end

  if opts.panel then
    -- Panel con datos generales, debajo del marcador.
    local extras = {}
    if opts.god then table.insert(extras, "INVENCIBLE") end
    if opts.slow ~= 1 then table.insert(extras, "velocidad x" .. tostring(opts.slow)) end
    local lines = {
      "DEBUG (F1)  opciones: F2  escena " .. tostring(State.scene),
      "camara " .. fmt(cam.x) .. ", " .. fmt(cam.y) .. "  modo " .. tostring(cam.mode) .. " / " .. tostring(cam.view),
      "enemigos " .. #(world.enemies or {}) .. "  balas " .. #(world.bullets or {}),
    }
    if #extras > 0 then
      table.insert(lines, table.concat(extras, "  "))
    end
    for _, l in ipairs(world.info or {}) do
      table.insert(lines, l)
    end
    label(lines, 6, 32 + #lines * 9 + 2, COLORS.text)
  end

  if State.debug_menu then
    draw_menu()
  end
end

return Debug
