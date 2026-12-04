-- Pruebas de la librería core/ sin abrir el juego (física, mapas...).
--
-- Uso (desde la raíz del repo, con Lua 5.5: scripts/install-lua.sh):
--   lua tests/lua/run.lua            -- todas
--   lua tests/lua/run.lua slope      -- solo las que contengan "slope"
--
-- Los módulos de core/ usan globales del motor (util, usagi, gfx...). Aquí
-- se sustituyen por versiones mínimas en Lua puro (tests/lua/shim.lua),
-- suficientes para la lógica; el dibujo no se prueba aquí.

package.path = "./?.lua;./tests/lua/?.lua;" .. package.path
require("shim")

local filter = arg[1]
local passed, failed = 0, 0
local failures = {}

-- Registro de pruebas: test("nombre", function() ... end)
local tests = {}
function test(name, fn)
  table.insert(tests, { name = name, fn = fn })
end

-- Comprobaciones (lanzan un error con un mensaje claro si fallan).
function expect(cond, msg)
  if not cond then error(msg or "expect falló", 2) end
end

function near(a, b, tol, msg)
  if math.abs(a - b) > (tol or 0.01) then
    error(string.format("%s: esperado %.3f, obtenido %.3f (tolerancia %s)", msg or "near", b, a, tol or 0.01), 2)
  end
end

for _, file in ipairs({ "test_physics", "test_tilemap", "test_platformer", "test_characters", "test_shadow", "test_top", "test_group", "test_mechanisms", "test_solids", "test_camera", "test_map", "test_world", "test_stealth", "test_cutscene", "test_lighting", "test_autoscroll", "test_music", "test_text", "test_pathfind", "test_inventory", "test_view_anims", "test_score_chain", "test_phases", "test_shop", "test_level_title", "test_credits", "test_i18n", "test_sprites", "test_unlocks", "test_pause" }) do
  require(file)
end

for _, t in ipairs(tests) do
  if not filter or t.name:find(filter, 1, true) then
    local ok, err = pcall(t.fn)
    if ok then
      passed = passed + 1
      print("  ok     " .. t.name)
    else
      failed = failed + 1
      table.insert(failures, t.name)
      print("  FALLO  " .. t.name .. "\n         " .. tostring(err))
    end
  end
end

print(string.format("\n%d correctas, %d fallos", passed, failed))
os.exit(failed == 0 and 0 or 1)
