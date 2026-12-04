-- Personajes para elegir y desbloquear.
--
-- Como el dibujo y el comportamiento van por separado (core/anim.lua), el
-- jugador puede jugar con otros dibujos: los de data/game.json, en
--   "players": { "sprites": [ {"sprite": "caminante", "unlock": "clear"},
--                             {"sprite": "robot"} ] }
-- Sin "unlock", se puede elegir desde el principio; con "unlock": "clear",
-- al pasarse el juego (terminar el último nivel, o los créditos). Si el juego
-- tiene "Nueva partida" (info.start), hay que haber empezado por ella: no
-- vale jugar el último nivel suelto desde el menú.
--
-- Lo desbloqueado se guarda en la partida guardada: save.unlocked[sprite].
-- El script (personaje) con el que se juega un dibujo extra es el del inicio
-- del nivel (o el primer jugador): solo cambia el dibujo.
--
-- La pantalla de elegir es core/kit/scenes/join.lua; el aviso del
-- desbloqueo, core/kit/scenes/game_over.lua.

local Anim = require("core.anim")
local Config = require("core.config")

local Unlocks = {}


-- Los dibujos extra de game.json que existen ({ sprite, unlock? }).
function Unlocks.entries(list)
  list = list or Config.game().players.sprites
  local out = {}
  for _, e in ipairs(type(list) == "table" and list or {}) do
    if type(e) == "string" then e = { sprite = e } end
    if type(e) == "table" and e.sprite and Anim.exists(e.sprite) then
      table.insert(out, e)
    end
  end
  return out
end

-- ¿Se puede elegir ya?
function Unlocks.is_unlocked(entry, save)
  if not entry.unlock then return true end
  return save ~= nil and save.unlocked ~= nil and save.unlocked[entry.sprite] == true
end

-- Las opciones de la pantalla de elegir: primero los personajes jugadores
-- (con su dibujo), luego los dibujos extra, bloqueados o no.
-- Cada una: { character = id | nil, sprite = id | nil, locked = bool }.
function Unlocks.options(chars, entries, save)
  local list = {}
  for _, id in ipairs(chars) do
    table.insert(list, { character = id })
  end
  for _, e in ipairs(entries) do
    table.insert(list, { sprite = e.sprite, locked = not Unlocks.is_unlocked(e, save) })
  end
  return list
end

-- ¿Cuenta este final como "pasarse el juego"? started_new = la partida
-- empezó por "Nueva partida" (title.lua: State.new_game).
function Unlocks.counts(result, info, started_new)
  if result ~= "clear" then return false end
  return not info.start or started_new == true
end

-- Desbloquea lo que se gana al pasarse el juego. Devuelve los dibujos
-- nuevos (los ya desbloqueados no se repiten) y cambia save.unlocked.
function Unlocks.on_clear(entries, save)
  local new = {}
  for _, e in ipairs(entries) do
    if e.unlock == "clear" and not Unlocks.is_unlocked(e, save) then
      save.unlocked = save.unlocked or {}
      save.unlocked[e.sprite] = true
      table.insert(new, e.sprite)
    end
  end
  return new
end

return Unlocks
