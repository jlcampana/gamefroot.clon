---@diagnostic disable: need-check-nil
-- (Lo que crean las pruebas no es nil: el aviso no aplica aquí.)
-- core/world.lua: salidas por borde y por zona, dónde se llega, y las
-- transiciones (fundido, desplazamiento, corte).

local World = require("core.world")

local W = { id = "w", start = { room = "a" },
            rooms = { a = { level = "a", exits = { { edge = "right", to = "b" }, { edge = "bottom", to = "c" } } },
                      b = { level = "b" } } }

local function body(x, y) return { x = x, y = y, w = 20, h = 40 } end

test("world: salidas por borde (tocándolo y yendo hacia fuera) y por zona", function()
  local level_data = { exits = { { zone = { 5, 2, 2, 2 }, to = "torre", entry = "abajo" } } }
  local exits = World.exits(W, "a", level_data)
  expect(#exits == 3, "las del mundo y las del nivel")
  local b = body(620, 100)
  expect(World.exit_hit(exits, b, { move_x = 0 }, 640, 360, 32) == nil, "en el borde pero sin empujar: no")
  expect(World.exit_hit(exits, b, { move_x = 1 }, 640, 360, 32).to == "b", "empujando hacia fuera: sale")
  local fall = body(100, 400)
  expect(World.exit_hit(exits, fall, {}, 640, 360, 32).to == "c", "cayéndose del mundo con salida abajo")
  local door = body(5 * 32 + 4, 2 * 32 + 4)
  expect(World.exit_hit(exits, door, {}, 640, 360, 32).to == "torre", "entrando en la zona")
end)

test("world: dónde se llega", function()
  local from = body(620, 260)  -- pies a 300
  local x, y = World.arrival({ edge = "right", to = "b" }, from, {}, 1280, 360)
  expect(x == 14 and y == 300, "por la izquierda de la nueva, a la misma altura: " .. x .. "," .. y)
  x, y = World.arrival({ edge = "top", to = "b" }, body(300, 0), {}, 640, 360)
  expect(x == 310 and y == 356, "por abajo, con la misma x")
  x, y = World.arrival({ zone = { 1, 1, 1, 1 }, entry = "e2" }, from,
    { entries = { { id = "e1", x = 1, y = 2 }, { id = "e2", x = 100, y = 200 } } }, 640, 360)
  expect(x == 100 and y == 200, "a la entrada con nombre")
end)

test("world: transiciones", function()
  local st = World.new_state(W)
  expect(st.room == "a" and st.visited.a, "empieza en la sala de inicio")
  World.start_transition(st, "fade", { edge = "right", to = "b" })
  local events = {}
  for _ = 1, 60 do
    local ev = World.update_transition(st, 1 / 60)
    if ev then table.insert(events, ev) end
  end
  expect(table.concat(events, ",") == "switch,done" and st.transition == nil, "fundido: cambia a mitad y termina")
  World.start_transition(st, "slide", { edge = "right", to = "b" })
  expect(World.update_transition(st, 1 / 60) == "switch", "desplazamiento: cambia al empezar")
  World.update_transition(st, 1 / 60)
  local k, dx = World.slide_progress(st.transition)
  expect(k > 0 and k < 1 and dx == 1, "y avanza hacia la derecha")
  World.start_transition(st, "cut", {})
  expect(World.update_transition(st, 1 / 60) == "switch" and World.update_transition(st, 1 / 60) == "done",
    "corte: al momento")
end)

test("world: la memoria recuerda mecanismos persistentes, objetos y enemigos muertos", function()
  local st = World.new_state(W)
  local defs = { { id = "puerta", type = "door", persistent = true }, { id = "pinchos", type = "spikes" } }
  local mech_st = { puerta = { state = "open" }, pinchos = { state = "out" } }
  World.remember(st, "a", defs, mech_st, { [3] = true }, { [5] = true })
  local m = World.memory(st, "a")
  expect(m.mech.puerta == "open" and m.mech.pinchos == nil, "solo los persistentes")
  expect(m.taken[3] and m.dead[5], "objetos cogidos y enemigos que no vuelven")
  World.remote_op(st, "b", "puerta_b", "open")
  expect(World.memory(st, "b").ops[1].op == "open", "una operación desde otra sala queda apuntada")
end)

test("world: habilidades bloqueadas hasta conseguirlas", function()
  local w = { locked = { "double_jump", "shoot" } }
  local st = World.new_state(W)
  expect(World.ability(w, st, "jump"), "lo no bloqueado, sí")
  expect(not World.ability(w, st, "double_jump"), "bloqueada")
  World.give(st, "double_jump")
  expect(World.ability(w, st, "double_jump"), "conseguida")
end)

test("world: guardar y cargar el estado del mundo", function()
  local st = World.new_state(W)
  World.give(st, "shoot")
  World.remember(st, "a", { { id = "p", persistent = true } }, { p = { state = "open" } }, { [2] = true }, {})
  st.visited.b = true
  local snap = World.snapshot(st)
  for k in pairs(snap.memory.a.taken) do expect(type(k) == "string", "claves de texto para usagi.save") end
  local back = World.restore(snap)
  expect(back.abilities.shoot and back.visited.b and back.memory.a.mech.p == "open" and back.memory.a.taken[2],
    "se recupera todo")
end)
