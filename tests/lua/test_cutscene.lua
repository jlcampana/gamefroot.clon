---@diagnostic disable: need-check-nil
-- (El estado que crean las pruebas no es nil: el aviso no aplica aquí.)
-- core/cutscene.lua: pasos en orden, texto letra a letra (con tildes),
-- esperar a un botón o pasar solo, fundidos, retratos y ganchos.

local Cutscene = require("core.cutscene")

local DT = 1 / 60

local function run(st, def, seconds, advance_at, hooks)
  local t = 0
  while t < seconds do
    local adv = advance_at and advance_at(t) or false
    if not Cutscene.update(st, def, DT, adv, hooks) then return false end
    t = t + DT
  end
  return true
end

test("cutscene: letra a letra contando tildes, y un botón la enseña entera", function()
  local def = { steps = { { ["do"] = "say", text = "¿Quién anda ahí?" }, { ["do"] = "end" } } }
  local st = Cutscene.start("x")
  Cutscene.update(st, def, 0.1, false)
  expect(Cutscene.visible_text(st) == "¿Qui", "4 letras en 0,1 s (40 por segundo): " .. Cutscene.visible_text(st))
  expect(Cutscene.length("¿Quién anda ahí?") == 16, "16 letras (no bytes)")
  Cutscene.update(st, def, DT, true)
  expect(Cutscene.visible_text(st) == "¿Quién anda ahí?", "un botón a mitad la enseña entera")
  expect(st.step == 1, "y sigue en ese paso")
  expect(Cutscene.update(st, def, DT, true) == false, "otro botón: siguiente paso (end)")
end)

test("cutscene: say con auto pasa solo; retratos, bandas, título y espera", function()
  local def = { steps = {
    { ["do"] = "letterbox", on = true },
    { ["do"] = "portrait", side = "left", image = "conejo", name = "Conejo" },
    { ["do"] = "say", text = "Hola", auto = 0.5 },
    { ["do"] = "title", text = "FIN", time = 1 },
    { ["do"] = "portrait", side = "left" },
    { ["do"] = "end" },
  } }
  local st = Cutscene.start("x")
  Cutscene.update(st, def, DT, false)
  expect(st.letterbox and st.portraits.left.name == "Conejo" and st.step == 3, "los pasos instantáneos, de golpe")
  run(st, def, 0.7)
  expect(st.step == 4 and st.title == "FIN", "auto: tras escribirlo y medio segundo, pasa solo")
  expect(run(st, def, 1.2) == false and st.portraits.left == nil, "el título dura 1 s; quitar el retrato; end")
end)

test("cutscene: fundidos y ganchos (cámara, mover, sonido)", function()
  local calls = {}
  local hooks = {
    sfx = function(n) table.insert(calls, "sfx:" .. n) end,
    camera = function(_, _, t) return t >= 0.5 end,
    move = function(s) table.insert(calls, "move:" .. s.who) return true end,
  }
  local def = { steps = {
    { ["do"] = "fade_out", time = 0.5 },
    { ["do"] = "sfx", name = "boom" },
    { ["do"] = "camera", target = "player" },
    { ["do"] = "move", who = "player", x = 100 },
    { ["do"] = "fade_in", time = 0.5 },
  } }
  local st = Cutscene.start("x")
  run(st, def, 0.25, nil, hooks)
  expect(st.fade > 0.4 and st.fade < 0.6, "a mitad del fundido a negro: " .. st.fade)
  run(st, def, 0.3, nil, hooks)
  expect(st.fade == 1 and calls[1] == "sfx:boom", "negro del todo y el sonido")
  expect(st.step == 3, "esperando a la cámara")
  expect(run(st, def, 2, nil, hooks) == false and st.fade == 0 and calls[2] == "move:player",
    "la cámara termina, se mueve el personaje, se aclara y acaba (sin end: al acabarse los pasos)")
end)

test("cutscene: un botón cierra una frase pero no enseña entera la siguiente", function()
  local def = { steps = { { ["do"] = "say", text = "Uno" }, { ["do"] = "say", text = "Dos y tres" }, { ["do"] = "end" } } }
  local st = Cutscene.start("x")
  Cutscene.update(st, def, 1, false)
  Cutscene.update(st, def, DT, true)
  expect(st.step == 2 and Cutscene.visible_text(st) ~= "Dos y tres", "la segunda empieza letra a letra")
end)
