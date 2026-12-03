---@diagnostic disable: need-check-nil
-- (Los estados que crean las pruebas no son nil: el aviso no aplica aquí.)
-- core/tilemap.lua (baldosas que cambian en vivo), core/mechanisms.lua
-- (puertas, grupos, pinchos, botones) y core/triggers.lua (condiciones,
-- retardos, "una vez", activar y desactivar).

local Tilemap = require("core.tilemap")
local Physics = require("core.physics")
local Mechanisms = require("core.mechanisms")
local Triggers = require("core.triggers")
local H = require("helpers")

local TS, DT = H.TS, H.DT

local function run_for(seconds, fn)
  for _ = 1, math.floor(seconds / DT + 0.5) do fn() end
end

test("tilemap: set y clear en vivo, con la colisión y el autotiling al día", function()
  local lv = H.map({
    "......",
    "......",
    "######",
  })
  local tm = lv.tilemap
  expect(Tilemap.get(tm, 2, 2).key == "grass:top", "hierba arriba")
  Tilemap.set(tm, 2, 1, { t = "grass" })
  expect(Tilemap.get(tm, 2, 1).key == "grass:top" and Tilemap.get(tm, 2, 2).key == "grass:fill",
    "al poner terreno encima, el de debajo pasa a relleno")
  expect(Tilemap.solid_at(tm, 2 * TS + 5, TS + 5), "la celda nueva choca")
  Tilemap.clear(tm, 2, 1)
  expect(Tilemap.get(tm, 2, 1) == nil and Tilemap.get(tm, 2, 2).key == "grass:top", "al quitarla, vuelve la hierba")
  Tilemap.set(tm, 99, 99, { t = "grass" })  -- fuera del mapa: nada
end)

test("mechanisms: una puerta cerrada choca; al abrirse deja pasar cuando termina", function()
  local lv = H.map({
    "......",
    "......",
    "......",
    "######",
  })
  local tm = lv.tilemap
  local defs = { { id = "puerta", type = "door", tiles = { { 3, 1 }, { 3, 2 } } } }
  local st = Mechanisms.init(defs, tm)
  expect(st.puerta.state == "closed" and Tilemap.get(tm, 3, 2).mech == "puerta", "cerrada: celdas sólidas del mecanismo")
  -- Un cuerpo que anda hacia la derecha se para en la puerta.
  local b = H.body(TS, 0, 20, 40)
  H.stand_on_row(b, 3)
  run_for(1, function() b.vx = 200; Physics.step(b, lv, DT) end)
  near(b.x + b.w, 3 * TS, 0.01, "parado en la puerta")
  expect(Mechanisms.apply(defs[1], st.puerta, tm, "open"), "abrir cambia el estado")
  Mechanisms.update(defs, st, tm, Mechanisms.DOOR_TIME / 2, {})
  expect(Tilemap.get(tm, 3, 2) ~= nil, "a medio abrir aún choca")
  Mechanisms.update(defs, st, tm, Mechanisms.DOOR_TIME, {})
  expect(Tilemap.get(tm, 3, 2) == nil, "abierta: ya no choca")
  run_for(1, function() b.vx = 200; Physics.step(b, lv, DT) end)
  expect(b.x > 3 * TS, "pasa por la puerta")
  expect(not Mechanisms.apply(defs[1], st.puerta, tm, "open"), "abrir una puerta abierta no cambia nada")
  Mechanisms.apply(defs[1], st.puerta, tm, "toggle")
  expect(st.puerta.state == "closed" and Tilemap.get(tm, 3, 1) ~= nil, "toggle la cierra al momento")
end)

test("mechanisms: un grupo de baldosas aparece y desaparece (un puente)", function()
  local lv = H.map({
    "......",
    "......",
    "##..##",
  })
  local tm = lv.tilemap
  local defs = { { id = "puente", type = "group", state = "hidden",
                   tiles = { { x = 2, y = 2, t = "wood" }, { x = 3, y = 2, t = "wood" } } } }
  local st = Mechanisms.init(defs, tm)
  expect(Tilemap.get(tm, 2, 2) == nil, "oculto al empezar")
  Mechanisms.apply(defs[1], st.puente, tm, "show")
  expect(Tilemap.get(tm, 2, 2).kind == "oneway" and Tilemap.get(tm, 3, 2).kind == "oneway", "aparece el puente")
  Mechanisms.apply(defs[1], st.puente, tm, "hide")
  expect(Tilemap.get(tm, 3, 2) == nil, "y desaparece")
end)

test("mechanisms: los pinchos solo hacen daño fuera, y con ciclo salen y entran solos", function()
  local tm = H.map({ "....", "####" }).tilemap
  local defs = { { id = "p", type = "spikes", x = 1, y = 0, length = 2, cycle = { out = 1, hidden = 2 } } }
  local st = Mechanisms.init(defs, tm)
  expect(#Mechanisms.hazards(defs, st, TS) == 0, "escondidos: sin daño")
  Mechanisms.update(defs, st, tm, 2.01, {})
  Mechanisms.update(defs, st, tm, 0.2, {})
  local hz = Mechanisms.hazards(defs, st, TS)
  expect(st.p.state == "out" and #hz == 1, "tras 2 s salen")
  expect(hz[1].x >= TS and hz[1].x + hz[1].w <= 3 * TS and hz[1].y + hz[1].h == TS, "zona de daño sobre su fila")
  Mechanisms.update(defs, st, tm, 1.0, {})
  expect(st.p.state == "hidden", "tras 1 s fuera, se esconden")
end)

test("mechanisms: un botón se pulsa al pisarlo o al dispararle (según press)", function()
  local tm = H.map({ "....", "####" }).tilemap
  local defs = {
    { id = "b1", type = "button", x = 1, y = 0 },
    { id = "b2", type = "button", x = 3, y = 0, press = "step" },
  }
  local st = Mechanisms.init(defs, tm)
  local p = H.body(TS + 6, TS - 40, 20, 40)
  local pressed = Mechanisms.update(defs, st, tm, DT, { players = { p } })
  expect(#pressed == 1 and pressed[1] == "b1" and st.b1.state == "down", "pisado")
  expect(#Mechanisms.update(defs, st, tm, DT, { players = { p } }) == 0, "pulsado solo una vez")
  local bullet = { x = 3 * TS + TS / 2, y = TS - 4, r = 4, alive = true, from = "player" }
  Mechanisms.update(defs, st, tm, DT, { bullets = { bullet } })
  expect(st.b2.state == "up" and bullet.alive, "el de solo pisar no se pulsa a tiros")
end)

test("triggers: al entrar en la zona, una vez, con retardo y en orden", function()
  local defs = { { id = "t1", when = "player_enters", zone = { 2, 0, 2, 2 },
                   ["do"] = { { action = "b", delay = 0.5 }, { action = "a" }, { action = "c", delay = 0.5 } } } }
  local st = Triggers.init(defs)
  local done = {}
  local function run(a) table.insert(done, a.action) end
  local p = H.body(0, 0, 20, 40)
  local world = { players = { p }, enemies = {}, pressed = {}, ts = TS }
  Triggers.update(defs, st, DT, world, run)
  expect(#done == 0, "fuera de la zona: nada")
  p.x = 2 * TS + 4
  local fired = Triggers.update(defs, st, DT, world, run)
  expect(fired[1] == "t1" and done[1] == "a" and #done == 1, "salta y hace la acción sin retardo")
  run_for(0.6, function() Triggers.update(defs, st, DT, world, run) end)
  expect(table.concat(done, ",") == "a,b,c", "las de 0.5 s después, en su orden: " .. table.concat(done, ","))
  p.x = 0
  Triggers.update(defs, st, DT, world, run)
  p.x = 2 * TS + 4
  Triggers.update(defs, st, DT, world, run)
  expect(#done == 3, "once: no vuelve a saltar")
end)

test("triggers: cada vez (once = false), botón, enemigos muertos, temporizador y activar", function()
  local defs = {
    { id = "cada", when = "player_enters", zone = { 0, 0, 1, 1 }, once = false, ["do"] = { { action = "x" } } },
    { id = "boton", when = "button", button = "b1", ["do"] = { { action = "enable", target = "reloj" } } },
    { id = "reloj", when = "timer", seconds = 1, enabled = false, ["do"] = { { action = "tic" } } },
    { id = "limpio", when = "enemies_dead", ["do"] = { { action = "fin" } } },
  }
  local st = Triggers.init(defs)
  local done = {}
  local function run(a) table.insert(done, a.action) end
  local p = H.body(4, 4, 10, 10)
  local enemy = { x = 100, y = 0, w = 10, h = 10, alive = true }
  local world = { players = { p }, enemies = { enemy }, pressed = {}, ts = TS }
  Triggers.update(defs, st, DT, world, run)
  p.x = 100
  Triggers.update(defs, st, DT, world, run)
  p.x = 4
  Triggers.update(defs, st, DT, world, run)
  expect(table.concat(done, ",") == "x,x", "cada vez que entra: " .. table.concat(done, ","))
  run_for(2, function() Triggers.update(defs, st, DT, world, run) end)
  expect(#done == 2, "el temporizador desactivado no cuenta")
  world.pressed = { b1 = true }
  Triggers.update(defs, st, DT, world, run)
  world.pressed = {}
  run_for(1.1, function() Triggers.update(defs, st, DT, world, run) end)
  expect(done[#done] == "tic", "el botón activa el temporizador y salta al segundo")
  enemy.alive = false
  Triggers.update(defs, st, DT, world, run)
  expect(done[#done] == "fin", "sin enemigos vivos")
end)

test("reveal: auto elige pan cerca y flecha lejos; pan va, se queda y vuelve", function()
  local Reveal = require("core.reveal")
  local cam = { x = 0, y = 0, world_w = 6400, world_h = 360 }
  local near_t = { x = 900, y = 200, w = 32, h = 64 }
  local far_t = { x = 5000, y = 200, w = 32, h = 64 }
  expect(Reveal.resolve_mode("auto", cam, near_t, 640, 360) == "pan", "cerca: pan")
  expect(Reveal.resolve_mode("auto", cam, far_t, 640, 360) == "indicator", "lejos: flecha")
  expect(Reveal.start(cam, near_t, "none", 1, 640, 360) == nil, "none: nada")
  local r = Reveal.start(cam, near_t, "pan", 1, 640, 360)
  expect(Reveal.pauses(r), "pan pausa el juego")
  local guard = 0
  while Reveal.update(r, cam, DT) and guard < 1000 do
    guard = guard + 1
    if r.t > Reveal.TRAVEL + 0.1 and r.t < Reveal.TRAVEL + 0.9 then
      near(cam.x, r.to_x, 0.01, "mirando el sitio")
    end
  end
  near(cam.x, 0, 0.01, "vuelve a donde estaba")
  local ind = Reveal.start(cam, far_t, "indicator", 1, 640, 360)
  expect(not Reveal.pauses(ind), "la flecha no pausa")
  local x, y = Reveal.indicator(ind, cam, 640, 360)
  expect(x > 600 and y > 0 and y < 360, "la flecha está en el borde derecho")
end)

test("triggers: requires (lleva una tarjeta) y la fase de la alarma", function()
  local defs = {
    { id = "puerta", when = "player_enters", zone = { 0, 0, 1, 1 }, requires = "key_card1", once = false,
      ["do"] = { { action = "abre" } } },
    { id = "refuerzos", when = "alarm", ["do"] = { { action = "llama" } } },
  }
  local st = Triggers.init(defs)
  local done = {}
  local owned = {}
  local world = { players = { H.body(4, 4, 10, 10) }, enemies = {}, pressed = {}, ts = TS, alarm = "normal",
                  has = function(n) return owned[n] end }
  local function run(a) table.insert(done, a.action) end
  Triggers.update(defs, st, DT, world, run)
  expect(#done == 0, "sin la tarjeta, no")
  world.players[1].x = 100
  Triggers.update(defs, st, DT, world, run)
  owned.key_card1 = true
  world.players[1].x = 4
  Triggers.update(defs, st, DT, world, run)
  expect(done[1] == "abre", "con la tarjeta, sí")
  world.alarm = "alert"
  Triggers.update(defs, st, DT, world, run)
  Triggers.update(defs, st, DT, world, run)
  expect(done[2] == "llama" and #done == 2, "al entrar en alerta, una vez")
end)
