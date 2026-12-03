---@diagnostic disable: duplicate-set-field
-- core/kit/game/player_stats.lua: multiplicador de puntos, nivel del arma
-- (matamarcianos).

local PlayerStats = require("core.kit.game.player_stats")
local Config = require("core.config")

local function stats()
  return { players = { { score = 0, lives = 3, max_lives = 9, next_extra_life = math.huge, extra_life_every = 0,
                         power = 3, max_power = 4, bombs = 2, chain = 1, chain_t = 0 } } }
end

local function with_game(game, fn)
  local real = usagi.read_json
  ---@return table
  usagi.read_json = function(path)
    if path == "game.json" then return game end
    error("no existe " .. path)
  end
  Config._reset()
  local ok, err = pcall(fn)
  usagi.read_json = real
  Config._reset()
  if not ok then error(err, 0) end
end

test("score chain: derribar seguido multiplica; si pasa el tiempo, vuelve a x1", function()
  with_game({ score = { chain = true, chain_time = 1, max_multiplier = 3 } }, function()
    local s = stats()
    PlayerStats.add_kill(s, 1, 100)
    PlayerStats.add_kill(s, 1, 100)
    PlayerStats.add_kill(s, 1, 100)
    PlayerStats.add_kill(s, 1, 100)
    expect(s.players[1].score == 100 + 200 + 300 + 300, "x1, x2, x3 y como mucho x3: " .. s.players[1].score)
    PlayerStats.update(s, 1.1)
    expect(s.players[1].chain == 1, "pasado el tiempo, x1")
    PlayerStats.add_kill(s, 1, 100)
    expect(s.players[1].score == 1000, "el siguiente vale x1")
  end)
end)

test("score chain: sin \"chain\" en el juego, los puntos son los de siempre", function()
  with_game({}, function()
    local s = stats()
    PlayerStats.add_kill(s, 1, 100)
    PlayerStats.add_kill(s, 1, 100)
    expect(s.players[1].score == 200 and s.players[1].chain == 1, "sin multiplicador")
  end)
end)

test("score chain: un golpe quita el multiplicador y el nivel del arma (no las bombas)", function()
  with_game({ score = { chain = true } }, function()
    local s = stats()
    PlayerStats.add_kill(s, 1, 100)
    PlayerStats.add_kill(s, 1, 100)
    PlayerStats.on_hurt(s, 1)
    local p = s.players[1]
    expect(p.chain == 1 and p.chain_t == 0 and p.power == 1 and p.bombs == 2, "x1, arma 1, bombas igual")
  end)
end)
