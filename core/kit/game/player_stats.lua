-- Datos de la partida: vidas y puntos de cada jugador. Viven en State.stats
-- y se conservan entre escenas y niveles (los cuerpos de los jugadores, en
-- cambio, se crean de nuevo en cada nivel: ver entities/player.lua).
--
--   State.stats = {
--     players = { [slot] = { character, source, lives, score, max_lives,
--                            extra_life_every, next_extra_life, out,
--                            power, max_power, bombs, chain, chain_t } },
--     shared_lives = false,   -- true: las vidas son del grupo (shared)
--     coins = 0,              -- monedas del grupo (game/shop.lua)
--     shared = { lives, max_lives },
--   }
--
-- Las vidas son del PERSONAJE y dependen de la dificultad
-- (data/characters/<id>.json: "lives": {"easy": 5, "normal": 3, "hard": 2};
-- stats.extra_life_every y stats.max_lives). Se editan en
-- tools/character-editor.py, pestaña Controles. Con vidas compartidas, el
-- grupo empieza con las del primer jugador.
--
-- Matamarcianos (docs/tecnica/autoscroll.md): power = nivel del arma (1..max_power,
-- stat "max_power"; sube con la mejora "power", vuelve a 1 al perder una
-- vida), bombs = bombas que le quedan (stat "bombs") y el MULTIPLICADOR de
-- puntos (chain, chain_t; "score": {"chain": true} en data/game.json).

local Characters = require("core.characters")
local Config = require("core.config")

local PlayerStats = {}

local DEFAULT_EXTRA_LIFE_EVERY = 5000 -- puntos para ganar una vida extra (0 = nunca)
local DEFAULT_MAX_LIVES = 9

-- Un jugador. id: personaje jugador; difficulty: "easy" | "normal" | "hard";
-- sprite: con qué dibujo juega (nil = el del personaje).
function PlayerStats.new(id, difficulty, source, sprite)
  local c = Characters.require(id)
  local every = Characters.stat(c, "extra_life_every", DEFAULT_EXTRA_LIFE_EVERY)
  return {
    character = id,
    sprite = sprite,
    source = source or "any",
    lives = Characters.lives(c, difficulty or "normal"),
    max_lives = Characters.stat(c, "max_lives", DEFAULT_MAX_LIVES),
    score = 0,
    extra_life_every = every,
    next_extra_life = every > 0 and every or math.huge,
    out = false,
    power = 1,
    max_power = Characters.stat(c, "max_power", 1),
    bombs = Characters.stat(c, "bombs", 0),
    chain = 1,      -- multiplicador de puntos
    chain_t = 0,    -- s que le quedan para derribar otro y que siga
  }
end

-- Crea State.stats si aún no hay partida. members = lista de { character,
-- source, sprite? } (la pantalla de unirse, o un solo jugador con el
-- personaje del nivel).
---@return table
function PlayerStats.ensure(members)
  if not State.stats then
    local shared = Config.game().players.shared_lives
    -- maps: niveles cuyo objeto "mapa" se ha cogido; compass: la brújula.
    local s = { players = {}, shared_lives = shared, maps = {}, compass = false, coins = 0 }
    for i, m in ipairs(members) do
      s.players[i] = PlayerStats.new(m.character, State.difficulty, m.source, m.sprite)
    end
    if shared then
      s.shared = { lives = s.players[1].lives, max_lives = s.players[1].max_lives }
    end
    State.stats = s
  end
  return State.stats
end

-- Vidas de un jugador (o del grupo, si son compartidas).
function PlayerStats.lives(s, slot)
  return s.shared_lives and s.shared.lives or s.players[slot].lives
end

function PlayerStats.add_score(s, slot, points)
  local p = s.players[slot]
  p.score = p.score + points
  if p.score >= p.next_extra_life then
    p.next_extra_life = p.next_extra_life + p.extra_life_every
    if s.shared_lives then
      s.shared.lives = math.min(s.shared.lives + 1, s.shared.max_lives)
    else
      p.lives = math.min(p.lives + 1, p.max_lives)
    end
  end
end

-- Un enemigo derribado por el jugador `slot`: sus puntos, por el
-- multiplicador si el juego lo tiene ("score": {"chain": true, "chain_time":
-- 1.5, "max_multiplier": 8}). Derribar otro antes de chain_time s lo sube;
-- si no, vuelve a x1. Devuelve los puntos sumados.
function PlayerStats.add_kill(s, slot, points)
  local cfg = Config.game().score
  local p = s.players[slot]
  if cfg.chain then
    p.chain = p.chain_t > 0 and math.min(p.chain + 1, cfg.max_multiplier) or 1
    p.chain_t = cfg.chain_time
    points = points * p.chain
  end
  PlayerStats.add_score(s, slot, points)
  return points
end

-- El tiempo del multiplicador corre (cada fotograma).
function PlayerStats.update(s, dt)
  for _, p in ipairs(s.players) do
    if p.chain_t > 0 then
      p.chain_t = p.chain_t - dt
      if p.chain_t <= 0 then p.chain, p.chain_t = 1, 0 end
    end
  end
end

-- Un golpe: se pierde el multiplicador y el nivel del arma.
function PlayerStats.on_hurt(s, slot)
  local p = s.players[slot]
  p.chain, p.chain_t = 1, 0
  p.power = 1
end

-- Monedas (del grupo): ganar y gastar. spend devuelve false si no llega.
function PlayerStats.add_coins(s, n)
  s.coins = (s.coins or 0) + n
end

function PlayerStats.spend_coins(s, n)
  if (s.coins or 0) < n then return false end
  s.coins = s.coins - n
  return true
end

-- Resta una vida al jugador `slot`. Devuelve true si ese jugador se queda
-- fuera (sin vidas). Con vidas compartidas, se quedan fuera todos a la vez.
function PlayerStats.lose_life(s, slot)
  if s.shared_lives then
    s.shared.lives = math.max(s.shared.lives - 1, 0)
    if s.shared.lives == 0 then
      for _, p in ipairs(s.players) do p.out = true end
    end
  else
    local p = s.players[slot]
    p.lives = math.max(p.lives - 1, 0)
    p.out = p.lives == 0
  end
  return s.players[slot].out
end

-- ¿Se acabó la partida? (Nadie sigue jugando.)
function PlayerStats.game_over(s)
  for _, p in ipairs(s.players) do
    if not p.out then return false end
  end
  return true
end

-- Puntos de todo el grupo (el récord es del grupo).
function PlayerStats.total_score(s)
  local total = 0
  for _, p in ipairs(s.players) do total = total + p.score end
  return total
end

return PlayerStats
