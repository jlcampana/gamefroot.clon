-- Idiomas (localización): el juego en español, inglés, japonés... Ver
-- docs/tecnica/idiomas.md.
--
-- data/game.json:
--   "languages": { "default": "es", "available": ["es", "en", "ja"] }
-- Sin él, solo "es". El jugador elige en el título; se guarda en
-- State.save.lang y está en State.lang.
--
-- Tres cosas:
--   I18n.t("best", { n = 100 })   un texto del core (core/strings.lua; un
--                                 juego puede cambiarlo en data/strings.json)
--   I18n.text(valor)              un texto de los datos del juego (nombre de
--                                 un nivel, una línea de una cinemática...):
--                                 "Hola" (el mismo en todos) o
--                                 {"es": "Hola", "en": "Hello"} (si falta el
--                                 idioma, el de partida; si no, el primero)
--   I18n.variant(nombre, existe)  un recurso con versión por idioma:
--                                 "logo.en" si existe(“logo.en”); si no, "logo"

local Config = require("core.config")
local STRINGS = require("core.strings")

local I18n = {}

-- Cómo se llama cada idioma, en su idioma (el selector del título).
I18n.LANG_NAMES = { es = "Español", en = "English", ja = "日本語", fr = "Français", de = "Deutsch",
                    it = "Italiano", pt = "Português", ca = "Català", eu = "Euskara", gl = "Galego" }

function I18n.config()
  local l = Config.game().languages or {}
  local default = l.default or "es"
  return { default = default, available = l.available or { default } }
end

-- El idioma actual (State.lang; si no hay State, el de partida).
function I18n.lang()
  local cfg = I18n.config()
  local cur = State and (State.lang or (State.save and State.save.lang))
  for _, l in ipairs(cfg.available) do
    if l == cur then return cur end
  end
  return cfg.default
end

-- Cambia de idioma (y lo guarda con la partida). dir = -1 | 1: el anterior o
-- el siguiente de "available".
function I18n.step(dir)
  local list = I18n.config().available
  local i = 1
  for k, l in ipairs(list) do
    if l == I18n.lang() then i = k end
  end
  State.lang = list[(i - 1 + dir) % #list + 1]
  if State.save then
    State.save.lang = State.lang
    usagi.save(State.save)
  end
  return State.lang
end

function I18n.name(lang)
  return I18n.LANG_NAMES[lang] or lang
end

-- {nombre} -> vars.nombre
local function fill(s, vars)
  if not vars then return s end
  return (s:gsub("{(%w+)}", function(k)
    local v = vars[k]
    return v ~= nil and tostring(v) or "{" .. k .. "}"
  end))
end

-- Un valor de los datos: texto, o tabla {idioma = texto}.
function I18n.text(v, vars)
  if type(v) ~= "table" then return v ~= nil and fill(tostring(v), vars) or v end
  local s = v[I18n.lang()] or v[I18n.config().default]
  if s == nil then
    for _, l in ipairs({ "es", "en", "ja" }) do s = s or v[l] end
    if s == nil then s = select(2, next(v)) end
  end
  return s ~= nil and fill(s, vars) or nil
end

-- Caché del módulo: los textos del juego (data/strings.json).
local game_strings = nil

local function overrides()
  if game_strings == nil then
    local ok, data = pcall(usagi.read_json, "strings.json")
    game_strings = ok and type(data) == "table" and data or {}
  end
  return game_strings
end

-- Un texto del core por su clave. Si no existe, la clave (así se ve qué falta).
function I18n.t(key, vars)
  local v = overrides()[key] or STRINGS[key]
  if v == nil then return key end
  return I18n.text(v, vars)
end

-- Un recurso con versión por idioma: "<nombre>.<idioma>" si exists(eso);
-- si no, el nombre tal cual.
function I18n.variant(name, exists)
  if not name then return name end
  local v = name .. "." .. I18n.lang()
  if exists(v) then return v end
  return name
end

-- Las versiones por idioma de los sonidos y la música (data/variants.json,
-- lo escribe el empaquetador: tools/spritelib.py, write_variants).
local variants = nil

local function variant_set(kind)
  if variants == nil then
    local ok, data = pcall(usagi.read_json, "variants.json")
    variants = {}
    for k, list in pairs(ok and type(data) == "table" and data or {}) do
      variants[k] = {}
      if type(list) == "table" then
        ---@cast list table
        for _, n in ipairs(list) do variants[k][n] = true end
      end
    end
  end
  return variants[kind] or {}
end

-- Un sonido ("sfx") o una pista ("music") en el idioma del juego.
function I18n.asset(kind, name)
  local set = variant_set(kind)
  return I18n.variant(name, function(v) return set[v] == true end)
end

-- Solo para las pruebas.
function I18n._reset()
  game_strings = nil
  variants = nil
end

return I18n
