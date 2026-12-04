-- Configuración del juego: data/game.json. Lo que falta se completa con los
-- valores por defecto de DEFAULTS, así un juego sin archivo funciona igual.
--
--   {
--     "info": { "title": "USAGI CORE",     el título de la pantalla de inicio
--               "music": "tema",           y su música (src/music/, sin extensión)
--               "credits": "...",          créditos, abajo en pequeño (p. ej. el autor de una fuente)
--               "logo": "logo",            una imagen (data/images.json) en vez del título escrito
--               "start": "prado",          "Nueva partida": el primer nivel ("world:<mundo>" o
--                                          un nivel); sin él, no sale
--               "level_select": true },    la lista de niveles y mundos; false = solo "Nueva
--                                          partida" y "Continuar" (con el debug, F1, sale igual)
--     "languages": { "default": "es", "available": ["es", "en", "ja"] },
--                               los idiomas del juego (core/i18n.lua); sin "available", solo el
--                               de partida. Los textos de "info" pueden ir por idioma:
--                               "title": {"es": "...", "en": "..."}
--     "score": { "chain": false, "chain_time": 1.5, "max_multiplier": 8 },
--                               multiplicador de puntos por derribar seguido (matamarcianos)
--     "inventory": { "enabled": false },  objeto equipado (sigilo); el nivel puede
--                               cambiarlo: "inventory": true (core/kit/game/inventory.lua)
--     "font": { "file": "silver.ttf", "size": 18, "scale": 1, "fonts": {...}, "title": "titulo" },
--                               las fuentes (tools/fonts.py, core/text.lua, docs/tecnica/fuentes.md)
--     "players": {
--       "max": 4,               cuántos jugadores pueden unirse, de 1 a 4
--                               (Config.MAX_PLAYERS: el marcador tiene sitio
--                               para 4); 1 = sin pantalla de "unirse"
--       "friendly_fire": false, ¿las balas de un jugador hieren a los demás?
--                               (un nivel puede cambiarlo: "friendly_fire")
--       "shared_lives": false,  true = unas vidas para todo el grupo
--       "sprites": [            dibujos extra para elegir con qué se juega
--         {"sprite": "caminante", "unlock": "clear"}   sin "unlock", desde el
--       ]                       principio; "clear", al pasarse el juego
--                               (core/kit/game/unlocks.lua)
--     },
--     "screen": { "pixel_scale": 1 },
--                               cuántas veces más grande que un juego de 640x360 se
--                               dibuja todo lo que tiene un tamaño fijo (balas,
--                               marcador, minimapa, márgenes): 3 en un juego de
--                               1920x1080 (tools/new-game.py lo pone). Config.px(n)
--     "map": {                  el mapa del nivel (core/map.lua, docs/tecnica/mapa.md)
--       "enabled": true, "mode": "always", "update": "realtime",
--       "compass": "always", "minimap": "corner", "cell": 4,
--       "marks": true            el jugador pone sus marcas con el mapa abierto
--     }
--   }
--
-- Caché del módulo: al guardar el JSON con el juego abierto, se vuelve a leer.

local Config = {}

Config.DEFAULTS = {
  info = { title = "USAGI CORE", level_select = true },
  languages = { default = "es" },
  font = { scale = 2 },
  inventory = { enabled = false },
  score = { chain = false, chain_time = 1.5, max_multiplier = 8 },
  players = { max = 1, friendly_fire = false, shared_lives = false },
  screen = { pixel_scale = 1 },
  map = { enabled = true, mode = "always", update = "realtime", compass = "always", minimap = "corner", cell = 4,
          marks = true },
}

-- Máximo de jugadores a la vez: el marcador pone dos arriba y dos abajo.
Config.MAX_PLAYERS = 4

local cache = nil

-- Mezcla `over` sobre una copia de `base`, sección a sección.
local function merged(base, over)
  local out = {}
  for section, values in pairs(base) do
    out[section] = {}
    for k, v in pairs(values) do out[section][k] = v end
    local o = type(over) == "table" and over[section]
    if type(o) == "table" then
      for k, v in pairs(o) do out[section][k] = v end
    end
  end
  return out
end

Config.merged = merged

function Config.game()
  if not cache then
    local ok, data = pcall(usagi.read_json, "game.json")
    cache = merged(Config.DEFAULTS, ok and data or nil)
    cache.players.max = util.clamp(math.floor(tonumber(cache.players.max) or 1), 1, Config.MAX_PLAYERS)
  end
  return cache
end

-- ¿Hay inventario con objeto equipado en este nivel (core/kit/game/inventory.lua)?
-- El nivel manda si lo dice ("inventory": true / false).
-- Un tamaño fijo en píxeles (pensado para 640x360) a la escala del juego:
-- Config.px(4) = 12 con "pixel_scale": 3.
function Config.px(n)
  return n * (tonumber(Config.game().screen.pixel_scale) or 1)
end

function Config.inventory(level_data)
  if level_data and level_data.inventory ~= nil then
    return level_data.inventory == true
  end
  return Config.game().inventory.enabled == true
end

-- ¿Hay fuego amigo en este nivel? El nivel manda si lo dice.
function Config.friendly_fire(level_data)
  if level_data and level_data.friendly_fire ~= nil then
    return level_data.friendly_fire
  end
  return Config.game().players.friendly_fire
end

-- Mapa del nivel: el del juego con lo que cambie el nivel ("map").
function Config.map(level_data)
  local m = {}
  for k, v in pairs(Config.game().map) do m[k] = v end
  for k, v in pairs(level_data and level_data.map or {}) do m[k] = v end
  return m
end

-- Solo para las pruebas.
function Config._reset()
  cache = nil
end

return Config
