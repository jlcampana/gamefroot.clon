-- Animaciones de sprites. Cada personaje tiene su archivo
-- data/anims/<personaje>.json (lo genera tools/pack-sprites.py a partir de
-- games/<juego>/assets/anims/<personaje>.json) con:
--   cell               tamaño de celda (= sprite_size de usagi.conf)
--   anchor_x, foot_y   punto del sprite que se alinea con la caja de colisión
--                      (centro del cuerpo y pies)
--   top_y              primera fila con dibujo (de todos sus fotogramas): Anim.top
--   footprint          { side, top }: ancho en px de la "huella" del dibujo
--                      (pies / cuerpo), para la sombra automática (core/shadow.lua)
--   name               nombre para mostrar (opcional)
--   size               caja de colisión { w, h, crouch_h? } (opcional): la del
--                      DIBUJO, la use quien la use (Characters.size)
--   anims              nombre -> { frames, fps, loop }; `frames` es la lista
--                      de índices de gfx.spr en sprites.png, en orden (un
--                      índice repetido = ese dibujo se mantiene más tiempo)
--
-- Dibujo y comportamiento van por separado: cualquier dibujo sirve con
-- cualquier comportamiento (un enemigo puede ser jugable). Para eso, las
-- animaciones tienen NOMBRES COMUNES (Anim.COMMON) y, si a un dibujo le falta
-- una, se usa otra parecida (Anim.resolve). Solo `idle` hace falta.
--
-- El estado de reproducción de cada entidad es solo datos y vive en ella:
--   { char = "shaia", name = "idle", t = 0 }

local Anim = {}

---@class AnimInfo
---@field frames integer[]
---@field fps number
---@field loop boolean

---@class AnimCharacter
---@field cell integer
---@field anchor_x number
---@field foot_y number
---@field top_y number|nil
---@field anims table<string, AnimInfo>

-- Datos de cada personaje, leídos la primera vez que se piden.
-- false = no hay archivo para ese personaje.
local characters = {}

---@return AnimCharacter|nil
local function character(char)
  if characters[char] == nil then
    local ok, data = pcall(usagi.read_json, "anims/" .. char .. ".json")
    characters[char] = ok and data or false
  end
  return characters[char] or nil
end

-- ¿Hay hoja de sprites cargada? Si sprites.png no existe (no se ha ejecutado
-- pack-sprites.py), gfx.get_spr_px devuelve nil y el juego dibuja rectángulos.
-- Se comprueba la primera vez que se pregunta: gfx.* no está disponible
-- mientras se cargan los módulos, solo dentro de los callbacks.
local has_sheet = nil

-- Se mira el primer fotograma del primer sprite que se pregunta.
local function detect_sheet(c)
  local _, a = next(c.anims)
  if not a or not a.frames[1] then return false end
  for y = 0, c.cell - 1, 4 do
    for x = 0, c.cell - 1, 4 do
      if gfx.get_spr_px(a.frames[1], x, y) then return true end
    end
  end
  return false
end

-- true si hay sprites.png y datos de ese sprite.
function Anim.available(char)
  local c = character(char)
  if not c then return false end
  if has_sheet == nil then
    has_sheet = detect_sheet(c)
  end
  return has_sheet
end

-- ¿Hay datos de ese dibujo (data/anims/<sprite>.json)?
function Anim.exists(char)
  return char ~= nil and character(char) ~= nil
end

-- ¿Tiene el sprite esa animación?
function Anim.has(char, name)
  local c = character(char)
  return c ~= nil and c.anims[name] ~= nil
end

-- Crea el estado de reproducción para una entidad.
function Anim.new(char, name)
  return { char = char, name = name, t = 0 }
end

-- Como character(), pero falla con un mensaje claro si no hay datos.
---@return AnimCharacter
local function require_character(char)
  return assert(character(char), "no animation data: data/anims/" .. tostring(char) .. ".json")
end

local function anim_of(state)
  return require_character(state.char).anims[state.name]
end

-- Cambia de animación reiniciando su tiempo solo si es otra distinta.
-- restart = true la reinicia aunque sea la misma (p. ej. otro golpe).
function Anim.play(state, name, restart)
  if state.name ~= name or restart then
    state.name = name
    state.t = 0
  end
end

function Anim.update(state, dt)
  state.t = state.t + dt
end

-- Índice de gfx.spr del fotograma actual.
function Anim.frame(state)
  local a = anim_of(state)
  local count = #a.frames
  local i = math.floor(state.t * a.fps)
  if a.loop then
    i = i % count
  else
    i = math.min(i, count - 1)
  end
  return a.frames[i + 1] -- las listas de Lua empiezan en 1
end

-- ¿Ha terminado una animación sin bucle? (Sin datos, se da por terminada.)
function Anim.finished(state)
  if not character(state.char) then return true end
  local a = anim_of(state)
  return not a.loop and state.t * a.fps >= #a.frames
end

-- Caja de colisión del dibujo ({ w, h, crouch_h? }) o nil si no la tiene.
function Anim.size(char)
  local c = char and character(char)
  local s = c and c.size
  if type(s) == "table" and s.w and s.h then return s end
  return nil
end

-- Nombre para mostrar del dibujo (o su id).
function Anim.name(char)
  local c = char and character(char)
  return c and c.name or char
end

-- Dibuja el fotograma actual alineado con una caja de colisión en pantalla
-- (x, y, w, h): el centro del cuerpo del sprite con el centro de la caja y
-- sus pies con la base. Los sprites miran a la derecha; flip los voltea.
-- tint (opcional): el color por el que se multiplica (negro = silueta).
function Anim.draw(state, x, y, w, h, flip, tint)
  local c = require_character(state.char)
  local ax = flip and (c.cell - c.anchor_x) or c.anchor_x
  local dx = x + w / 2 - ax
  local dy = y + h - c.foot_y
  gfx.spr_ex(Anim.frame(state), dx, dy, flip, false, 0, tint or gfx.COLOR_TRUE_WHITE, 1.0)
end

-- La y en pantalla de la parte de arriba del DIBUJO de una caja dibujada en
-- (y, h) (Anim.draw): para poner algo encima de la cabeza. El dibujo puede
-- sobresalir de la caja (en la vista desde arriba, la caja solo cubre los
-- pies). Sin datos del sprite, la parte de arriba de la caja.
function Anim.top(state, y, h)
  local c = state and character(state.char)
  if not (c and c.top_y) then return y end
  return math.min(y, y + h - c.foot_y + c.top_y)
end

-- --- Animaciones por dirección (vista desde arriba) -------------------------
--
-- En la vista desde arriba, un personaje puede tener la misma pose mirando
-- hacia arriba y hacia abajo: "run_up", "run_down", "idle_up"... (y la de
-- lado es la de siempre, "run", volteada para la izquierda). Si no las
-- tiene, se usa la de siempre: los personajes que ya había no cambian.

-- Dirección de (dx, dy) para elegir la animación: "up", "down" o nil (de
-- lado, o quieto sin dirección).
function Anim.dir_of(dx, dy)
  dx, dy = dx or 0, dy or 0
  if math.abs(dy) > math.abs(dx) then
    return dy < 0 and "up" or "down"
  end
  return nil
end

-- --- Nombres comunes y sustitutos -----------------------------------------
--
-- Las animaciones de un dibujo se llaman igual sea cual sea su comportamiento:
--   idle    quieto (la única que hace falta: basta un fotograma)
--   move    andar, correr, volar, patrullar, perseguir
--   jump    subiendo          fall     cayendo          land    aterrizar
--   attack  disparar, embestir                          hurt    golpeado
--   crouch  agachado          alert    alerta           stun    aturdido
--   left / right   inclinarse (naves)
-- y, en la vista desde arriba, <nombre>_up / <nombre>_down ("move_up"...).
--
-- Cada comportamiento pide sus poses ("walk", "chase", "charge"...): POSE_OF
-- dice a qué nombre común corresponde cada una. Los dibujos de antes, con
-- los nombres de las poses ("run", "walk"...), siguen valiendo.

Anim.COMMON = { "idle", "move", "jump", "fall", "land", "attack", "hurt", "crouch", "alert", "stun", "left", "right" }

-- Pose de un comportamiento -> nombre común.
local POSE_OF = {
  run = "move", walk = "move", fly = "move", chase = "move", patrol = "move",
  charge = "attack", shoot = "attack", recover = "stun",
}

-- Nombre común -> nombres de antes (en orden fijo).
local OLD_NAMES = {}
for old, common in pairs(POSE_OF) do
  OLD_NAMES[common] = OLD_NAMES[common] or {}
  table.insert(OLD_NAMES[common], old)
end
for _, list in pairs(OLD_NAMES) do table.sort(list) end

-- Si falta, la siguiente que se prueba. Las que no están aquí (attack, hurt,
-- crouch, land, left, right) no se sustituyen: sigue la animación que había
-- (golpeado: con el parpadeo de siempre; disparar: corriendo o quieto).
local FALLBACK = { move = "idle", jump = "fall", fall = "jump", alert = "idle", stun = "hurt" }

-- Nombres que se prueban para una pose, en orden (sin repetir).
local function candidates(pose)
  local list, seen = {}, {}
  local function add(n)
    if n and not seen[n] then seen[n] = true; table.insert(list, n) end
  end
  add(pose)
  local name = POSE_OF[pose] or pose
  local visited = {}   -- los pasos de la cadena (jump -> fall -> jump se para)
  while name and not visited[name] do
    visited[name] = true
    add(name)
    -- Los nombres de antes del nombre común ("run" para "move").
    for _, old in ipairs(OLD_NAMES[name] or {}) do add(old) end
    name = FALLBACK[name]
  end
  return list
end

-- La animación del dibujo para una pose: la primera que tenga de sus
-- candidatas (con dirección, "move_up", si la hay) o nil si no tiene
-- ninguna. anims = el mapa pose -> animación (el "anims" del personaje,
-- solo con su dibujo por defecto).
function Anim.resolve(sprite, anims, pose, dir)
  anims = anims or {}
  for _, n in ipairs(candidates(pose)) do
    if dir then
      local key = n .. "_" .. dir
      local name = anims[key] or key
      if Anim.has(sprite, name) then return name end
    end
    local name = anims[n] or n
    if Anim.has(sprite, name) then return name end
  end
  return nil
end

-- Como resolve, pero si no hay ninguna devuelve la de la pose (como antes:
-- quien la use mira Anim.has).
function Anim.pick(sprite, anims, pose, dir)
  return Anim.resolve(sprite, anims, pose, dir) or (anims or {})[pose] or pose
end

-- Animación para empezar: la de la pose, la de "idle" o la primera que haya.
function Anim.start(sprite, anims, pose)
  local name = Anim.resolve(sprite, anims, pose) or Anim.resolve(sprite, anims, "idle")
  if name then return name end
  local c = sprite and character(sprite)
  if c then
    local first = nil
    for n in pairs(c.anims) do
      if not first or n < first then first = n end
    end
    if first then return first end
  end
  return pose
end

-- Solo para las pruebas: vacía la caché de datos.
function Anim._reset()
  characters = {}
  has_sheet = nil
end

return Anim
