-- Personajes hechos con tools/character-editor.py: jugadores y enemigos
-- descritos con datos, no con código.
--
-- Un personaje es el "script" (comportamiento, stats, física, controles); el
-- DIBUJO va aparte (data/anims/<sprite>.json, core/anim.lua) y se puede
-- cambiar: cada objeto del nivel puede llevar el suyo ("sprite") y un
-- jugador puede jugar con el dibujo de un enemigo. El del personaje es solo
-- el dibujo por defecto. La caja de colisión es la del dibujo (su "size") o,
-- si no tiene, la del personaje.
--
--   data/characters/index.json   { "characters": ["shaia", "esqueleto", ...] }
--                                (lo mantiene el editor: Lua no puede listar
--                                carpetas)
--   data/characters/<id>.json    un personaje:
--     name       nombre para mostrar
--     type       "player" | "enemy"
--     behavior   qué código lo mueve: "player" o una IA ("walker", "guard"...)
--     views      vistas en las que puede aparecer: "side", "top"
--     sprite     dibujo por defecto (data/anims/<sprite>.json); sin él, una caja
--     color      color de la caja sin sprite: nombre de gfx.COLOR_* en
--                minúsculas ("orange", "light_gray"...)
--     size       caja de colisión { w, h } (el jugador, además, crouch_h) si
--                el dibujo no tiene la suya
--     anims      pose -> animación de SU dibujo ({ "patrol": "walk" }); con
--                otro dibujo no se usa (valen los nombres comunes de anim.lua)
--     stats      números del comportamiento (vida, puntos, visión...)
--     jugador:   controls { move, jump, crouch, shoot }, lives { easy, normal, hard }
--     enemigo:   respawn (por defecto true; false = en un mundo de salas no
--                reaparece al volver a la sala: un jefe); intro / defeat
--                (cinemáticas al aparecer en pantalla y al morir)
--     light      una luz que lleva encima (core/lighting.lua): radius, color,
--                intensity, flicker, offset_x, offset_y
--   data/physics/<id>.json       física, por vista: { "side": {...}, "top": {...} }
--
-- Los valores que faltan los pone el código que usa el personaje (las
-- clases de IA y entities/player.lua tienen sus valores por defecto).
--
-- Caché: los datos se leen una vez. Al guardar un JSON con el juego en
-- `usagi dev`, los módulos se vuelven a ejecutar y la caché se vacía.

local Anim = require("core.anim")

local Characters = {}

---@class CharacterSize
---@field w number
---@field h number
---@field crouch_h? number

---@class Character
---@field id string
---@field name string
---@field type "player"|"enemy"
---@field behavior string
---@field views string[]
---@field sprite? string
---@field color? string
---@field size CharacterSize
---@field anims table<string, string>
---@field stats table<string, any>
---@field controls? table<string, boolean>
---@field lives? table<string, number>
---@field respawn? boolean
---@field intro? string
---@field defeat? string
---@field light? table
---@field phases? {at: number, stats: table, delay?: number}[]   jefes: cambios de stats al bajar la vida

local cache = {}      -- id -> definición, o false si no existe
local index = nil

---@return table<string, any>|nil
local function read(path)
  local ok, data = pcall(usagi.read_json, path)
  if ok and type(data) == "table" then return data end
  return nil
end

-- Lista de ids, en el orden del índice.
function Characters.list()
  if index == nil then
    local data = read("characters/index.json")
    index = data and data.characters or {}
  end
  return index
end

-- Definición de un personaje, o nil si no existe.
---@return Character|nil
function Characters.get(id)
  if cache[id] == nil then
    local c = read("characters/" .. tostring(id) .. ".json")
    if c then
      c.id = id
      c.anims = c.anims or {}
      c.stats = c.stats or {}
      c.views = c.views or { "side" }
      c.size = c.size or { w = 32, h = 32 }
    end
    cache[id] = c or false
  end
  return cache[id] or nil
end

-- Como get, pero falla con un mensaje claro.
---@return Character
function Characters.require(id)
  return assert(Characters.get(id), "no character: data/characters/" .. tostring(id) .. ".json")
end

-- Ids de un tipo ("player" | "enemy"), en el orden del índice.
function Characters.of_type(kind)
  local out = {}
  for _, id in ipairs(Characters.list()) do
    local c = Characters.get(id)
    if c and c.type == kind then
      table.insert(out, id)
    end
  end
  return out
end

-- ¿Puede aparecer en esa vista?
function Characters.has_view(c, view)
  for _, v in ipairs(c.views) do
    if v == view then return true end
  end
  return false
end

-- Animación del sprite para una pose del comportamiento.
function Characters.anim_for(c, pose)
  return c.anims[pose] or pose
end

-- El dibujo con el que sale: el que se pide (el del objeto del nivel o el
-- elegido) o el suyo por defecto. Puede ser nil (una caja de color).
function Characters.sprite(c, sprite)
  if sprite and sprite ~= "" then return sprite end
  return c.sprite
end

-- Caja de colisión con ese dibujo: la del dibujo o, si no tiene, la suya.
---@return CharacterSize
function Characters.size(c, sprite)
  return Anim.size(Characters.sprite(c, sprite)) or c.size
end

-- Mapa pose -> animación para ese dibujo: el del personaje solo vale con
-- su dibujo por defecto (los nombres de otro dibujo no tienen por qué coincidir).
function Characters.anims(c, sprite)
  if Characters.sprite(c, sprite) == c.sprite then return c.anims end
  return {}
end

-- Física del personaje en una vista, completada con `defaults` (los valores
-- por defecto de quien lo mueve, p. ej. Platformer.DEFAULTS).
---@param id string
---@param view string
---@param defaults? table<string, number>
---@return table<string, number>
function Characters.physics(id, view, defaults)
  local file = read("physics/" .. tostring(id) .. ".json") or {}
  local data = file[view]
  if type(data) ~= "table" then data = {} end
  local t = {}
  for k, v in pairs(defaults or {}) do t[k] = v end
  for k, v in pairs(data) do t[k] = v end
  return t
end

-- Un número del personaje (stats), con valor por defecto.
function Characters.stat(c, name, default)
  local v = c.stats[name]
  if v == nil then return default end
  return v
end

-- Vidas al empezar con una dificultad ("easy" | "normal" | "hard").
function Characters.lives(c, difficulty)
  local lives = c.lives or {}
  return lives[difficulty] or lives.normal or 3
end

-- Solo para las pruebas: vacía la caché.
function Characters._reset()
  cache, index = {}, nil
end

return Characters
