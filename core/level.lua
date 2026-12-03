-- Niveles hechos con tools/level-editor.py: carga el JSON y dibuja fondo,
-- capas de parallax, decorados y baldosas. Ver docs/tecnica/niveles.md.
--
-- Formato de data/levels/<nombre>.json:
--   {
--     "name": "Nivel 1", "tile_size": 32, "width": 100, "height": 12,  (en baldosas)
--     "view": {"mode": "side"},               vista: "side" (lateral, con gravedad) o
--                                              "top" (desde arriba: suelos y paredes) o
--                                              "autoscroll" (matamarcianos: con "direction"
--                                              up|down|left|right y "speed" px/s)
--     "waves": [ {"at": 300, "enemy": "avispa", "count": 5, "path": "sine"} ],
--                                              (autoscroll) oleadas: core/waves.lua
--     "next": "demo_top",                      (opcional) nivel que viene después
--                                              de completarlo
--     "background": "BLUE",                    color de fondo (gfx.COLOR_<nombre>)
--     "tiles":   [ {"x": 0, "y": 11, "t": "grass"},                    terreno lleno
--                  {"x": 5, "y": 10, "t": "grass", "s": "slope_r"},    pendiente
--                  {"x": 8, "y": 7, "t": "wood"},                      plataforma o bloque
--                  {"x": 2, "y": 3, "t": "flagstone"} ],               suelo pisable (top)
--     "objects": [ {"type": "player", "character": "shaia", "x": 64, "y": 352},  x = centro, y = pies
--                  {"type": "caminante", "x": 600, "y": 352},    (id del personaje)
--                  {"type": "goal", "x": 2400, "y": 352} ]       meta (sin meta: se gana
--                                                                 eliminando a los enemigos)
--     "decor":   [ {"id": "barrel", "x": 300, "y": 300, "front": false} ], esquina sup. izq.
--     "parallax": [ {"name": "Lejos", "factor": 0.2, "repeat": 0,
--                    "items": [ {"id": "mountain", "x": 0, "y": 120} ]} ]
--   }
-- Los elementos (qué es "grass", dónde está su dibujo...) vienen de
-- data/elements.json, que genera tools/pack-sprites.py.
--
-- Uso:
--   local lv = Level.load("level1")
--   Physics.step(body, lv.physics, dt)   -- lv.physics = { world_w, world_h, tilemap }
--   Level.draw_background(lv, cam); Level.draw_decor(lv, cam, false)
--   Level.draw_tiles(lv, cam); ...entidades...; Level.draw_decor(lv, cam, true)

local Camera = require("core.camera")
local Tilemap = require("core.tilemap")

local Level = {}

local elements_cache = nil

function Level.elements()
  if elements_cache == nil then
    local ok, data = pcall(usagi.read_json, "elements.json")
    elements_cache = ok and data or false
    if not ok then
      print("[level] falta data/elements.json: ejecuta tools/pack-sprites.py")
    end
  end
  return elements_cache or nil
end

-- Vista del nivel: "side" | "top" | "autoscroll".
function Level.view(lv)
  return lv.data.view and lv.data.view.mode or "side"
end

-- Lista de niveles (data/levels/index.json, lo mantiene el editor).
function Level.list()
  local ok, data = pcall(usagi.read_json, "levels/index.json")
  return ok and data.levels or {}
end

function Level.load(name)
  local data = usagi.read_json("levels/" .. name .. ".json")
  local elements = Level.elements() or { tiles = {}, images = {}, terrains = {}, platforms = {}, blocks = {}, floors = {} }
  local tm = Tilemap.new(data, elements)
  local lv = {
    name = name,
    data = data,
    elements = elements,
    tilemap = tm,
    world_w = tm.w * tm.ts,
    world_h = tm.h * tm.ts,
    background = gfx["COLOR_" .. (data.background or "BLUE")] or gfx.COLOR_BLUE,
  }
  lv.physics = { world_w = lv.world_w, world_h = lv.world_h, tilemap = tm }
  return lv
end

-- Objetos de un tipo ("player", "goal" o el id de un personaje enemigo).
function Level.objects(lv, type_name)
  local out = {}
  for _, o in ipairs(lv.data.objects or {}) do
    if type_name == nil or o.type == type_name then
      table.insert(out, o)
    end
  end
  return out
end

local function draw_image(lv, id, x, y)
  local img = lv.elements.images and lv.elements.images[id]
  if img then
    gfx.sspr(img[1], img[2], img[3], img[4], util.round(x), util.round(y))
    return img[3]
  end
  gfx.rect(util.round(x), util.round(y), 32, 32, gfx.COLOR_PINK)
  return 32
end

-- Color de fondo y capas de parallax (de la más lejana a la más cercana).
-- Una capa se desplaza `factor` veces lo que la cámara (0 = quieta,
-- 1 = como el mundo). Con "repeat" > 0 sus elementos se repiten cada
-- "repeat" píxeles, para que el fondo no se acabe.
function Level.draw_background(lv, cam)
  gfx.clear(lv.background)
  for _, layer in ipairs(lv.data.parallax or {}) do
    local f = layer.factor or 0.5
    local ox, oy = -cam.x * f, -cam.y * f
    local rep = layer["repeat"] or 0
    for _, it in ipairs(layer.items or {}) do
      local img = lv.elements.images[it.id]
      local w = img and img[3] or 32
      local x = it.x + ox
      if rep > 0 then
        -- primera copia visible a la izquierda de la pantalla
        x = x - math.floor((x + w) / rep) * rep
        while x < usagi.GAME_W do
          draw_image(lv, it.id, x, it.y + oy)
          x = x + rep
        end
      elseif x + w >= 0 and x < usagi.GAME_W then
        draw_image(lv, it.id, x, it.y + oy)
      end
    end
  end
end

-- Decorados del mundo: front = false detrás de los personajes, true delante.
function Level.draw_decor(lv, cam, front)
  for _, d in ipairs(lv.data.decor or {}) do
    if (d.front or false) == front then
      local img = lv.elements.images[d.id]
      local w = img and img[3] or 32
      local h = img and img[4] or 32
      if Camera.is_visible(cam, { x = d.x, y = d.y, w = w, h = h }) then
        draw_image(lv, d.id, Camera.sx(cam, d.x), Camera.sy(cam, d.y))
      end
    end
  end
end

-- Objetos con dibujo (data/elements.json, "objects" con "decor": la meta,
-- el mapa, la brújula, el banco...), con los pies en (x, y). hidden[i] =
-- true no dibuja el objeto i (p. ej. uno ya recogido).
-- Un objeto ({type, x, y}: x centro, y pies) con el dibujo de su elemento.
function Level.draw_object(lv, o, cam)
  local def = (lv.elements.objects or {})[o.type]
  if not (def and def.decor) then return end
  local img = lv.elements.images[def.decor]
  local w = img and img[3] or 32
  local h = img and img[4] or 32
  local x, y = o.x - w / 2, o.y - h
  if Camera.is_visible(cam, { x = x, y = y, w = w, h = h }) then
    draw_image(lv, def.decor, Camera.sx(cam, x), Camera.sy(cam, y))
  end
end

function Level.draw_objects(lv, cam, hidden)
  for i, o in ipairs(lv.data.objects or {}) do
    if not (hidden and hidden[i]) then Level.draw_object(lv, o, cam) end
  end
end

function Level.draw_tiles(lv, cam)
  Tilemap.draw(lv.tilemap, cam, lv.elements)
end

return Level
