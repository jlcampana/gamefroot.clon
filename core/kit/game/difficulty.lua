-- Niveles de dificultad. Cada preset es una lista de MULTIPLICADORES sobre
-- los valores base de los enemigos: el código de la IA no cambia, solo sus
-- parámetros (docs/tecnica/ia-enemigos.md, sección 6). Las vidas no están aquí: son
-- del personaje jugador, una por dificultad (game/player_stats.lua).
--
-- El nombre que se ve, en cada idioma: "diff_<nombre>" en core/strings.lua.
-- El nombre que se ve, en cada idioma: "diff_<nombre>" (core/strings.lua).
-- State.difficulty guarda solo el nombre ("easy" | "normal" | "hard"); los
-- presets son constantes de este módulo, así que se pueden retocar con el
-- juego en marcha (recarga en vivo).

local Difficulty = {}

Difficulty.ORDER = { "easy", "normal", "hard" }

local PRESETS = {
  easy = {
    enemy_speed = 0.75,    -- x velocidad de los enemigos
    enemy_hp = 0.5,        -- x vida de los enemigos (mínimo 1)
    sight = 0.7,           -- x alcance de visión
    reaction = 1.6,        -- x tiempo que tardan en reaccionar (más = más lentos)
    score = 0.5,           -- x puntos por enemigo
    shot_rate = 1.5,       -- x tiempo entre ráfagas (más = disparan menos)
    shot_speed = 0.8,      -- x velocidad de sus balas
  },
  normal = {
    enemy_speed = 1.0,
    enemy_hp = 1.0,
    sight = 1.0,
    reaction = 1.0,
    score = 1.0,
    shot_rate = 1.0,
    shot_speed = 1.0,
  },
  hard = {
    enemy_speed = 1.3,
    enemy_hp = 1.5,
    sight = 1.3,
    reaction = 0.6,
    score = 1.5,
    shot_rate = 0.7,
    shot_speed = 1.2,
  },
}

function Difficulty.get(name)
  return PRESETS[name] or PRESETS.normal
end

-- Preset de la partida actual.
function Difficulty.current()
  return Difficulty.get(State and State.difficulty)
end

-- Siguiente / anterior nombre de la lista (dir = 1 o -1), sin dar la vuelta.
function Difficulty.step(name, dir)
  for i, n in ipairs(Difficulty.ORDER) do
    if n == name then
      local j = util.clamp(i + dir, 1, #Difficulty.ORDER)
      return Difficulty.ORDER[j]
    end
  end
  return "normal"
end

-- Aplica el preset a un enemigo recién creado. Se llama desde
-- Enemies.spawn: antes de init (stats) y después de init (lo que init fija).
function Difficulty.scale_stats(e, d)
  e.speed = (e.speed or 0) * d.enemy_speed
  if e.shot_rate then e.shot_rate = e.shot_rate * d.shot_rate end
  if e.shot_speed then e.shot_speed = e.shot_speed * d.shot_speed end
  e.hp = math.max(1, math.ceil(e.hp * d.enemy_hp))
  e.points = math.floor(e.points * d.score)
end

function Difficulty.scale_after_init(e, d)
  if e.sight then
    e.sight = e.sight * d.sight
  end
end

return Difficulty
