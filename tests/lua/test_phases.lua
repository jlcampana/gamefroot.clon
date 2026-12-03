---@diagnostic disable: lowercase-global
-- core/kit/entities/enemies/base.lua: fases de un jefe (Enemy.check_phases).

local Enemy = require("core.kit.entities.enemies.base")

local function boss()
  effect = { screen_shake = function() end }
  sfx = { play = function() end }
  return { hp = 10, max_hp = 10, hit_timer = 0, phase = 0, shot_pattern = "aimed", shot_rate = 1,
           phases = { { at = 0.6, stats = { shot_pattern = "ring", shot_count = 12 } },
                      { at = 0.3, stats = { shot_pattern = "spiral", shot_rate = 0.2 } } } }
end

test("phases: al bajar la vida cambia de patrón, una vez por fase", function()
  local e = boss()
  Enemy.on_hit(e, 3, {})
  expect(e.phase == 0 and e.shot_pattern == "aimed", "con 7/10 sigue igual")
  Enemy.on_hit(e, 1, {})
  expect(e.phase == 1 and e.shot_pattern == "ring" and e.shot_count == 12, "con 6/10: fase 1 (anillo)")
  e.shot_count = 5
  Enemy.on_hit(e, 1, {})
  expect(e.shot_count == 5, "la fase 1 no se vuelve a aplicar")
  Enemy.on_hit(e, 2, {})
  expect(e.phase == 2 and e.shot_pattern == "spiral" and e.shot_rate == 0.2, "con 3/10: fase 2 (espiral)")
end)

test("phases: un golpe muy fuerte salta varias fases de una vez", function()
  local e = boss()
  Enemy.on_hit(e, 8, {})
  expect(e.phase == 2 and e.shot_pattern == "spiral" and e.shot_count == 12, "las dos, en orden")
end)
