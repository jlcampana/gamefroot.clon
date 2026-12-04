---@diagnostic disable: lowercase-global, missing-fields, duplicate-set-field, assign-type-mismatch
-- core/kit/game/pause.lua: el menú de pausa propio (lo que hace cada fila).

local Config = require("core.config")
local I18n = require("core.i18n")
local Pause = require("core.kit.game.pause")

local function fresh(langs)
  usagi.read_json = function(path)
    if path == "game.json" then return { languages = { default = "es", available = langs or { "es" } } } end
    error("no existe " .. path)
  end
  usagi.save = function() end
  music = { mutate = function() end }
  Config._reset()
  I18n._reset()
  State = { save = {}, music = { current = "tema" } }
end

test("pause: las filas (con Idioma solo si hay varios)", function()
  fresh()
  local ids = {}
  for _, it in ipairs(Pause.items()) do table.insert(ids, it.id) end
  expect(table.concat(ids, ",") == "continue,music,title", table.concat(ids, ","))
  fresh({ "es", "en" })
  ids = {}
  for _, it in ipairs(Pause.items()) do table.insert(ids, it.id) end
  expect(table.concat(ids, ",") == "continue,music,language,title", table.concat(ids, ","))
end)

test("pause: el volumen de la música va de 0 a 10 y se guarda", function()
  fresh()
  expect(State.save.music_volume == nil, "por defecto, 10 (sin guardar)")
  Pause.act("music", -1, false)
  expect(State.save.music_volume == 9, "izquierda: 9")
  for _ = 1, 20 do Pause.act("music", -1, false) end
  expect(State.save.music_volume == 0, "no baja de 0")
  for _ = 1, 20 do Pause.act("music", 1, false) end
  expect(State.save.music_volume == 10, "ni sube de 10")
end)

test("pause: continuar cierra; volver al título; el idioma cambia", function()
  fresh({ "es", "en" })
  expect(Pause.act("continue", 0, true) == "close", "continuar")
  expect(Pause.act("title", 0, true) == "title", "volver al título")
  expect(Pause.act("continue", 0, false) == nil, "sin aceptar, nada")
  Pause.act("language", 1, false)
  expect(I18n.lang() == "en", "derecha en Idioma: el siguiente")
end)

test("pause: Controles solo sale si Usagi puede cambiar los controles", function()
  fresh()
  input = { set_key_overrides = function() end }
  local ids = {}
  for _, it in ipairs(Pause.items()) do table.insert(ids, it.id) end
  input = nil
  expect(table.concat(ids, ",") == "continue,music,controls,title", table.concat(ids, ","))
end)

test("pause: capturar las teclas, una acción tras otra", function()
  fresh()
  local cap = Pause.capture_new("keys")
  local keys = { "A", "D", "W", "S", "K", "L", "M" }
  local result
  for i, k in ipairs(keys) do
    if i == 2 then
      expect(Pause.capture_feed(cap, "A") == nil and cap.taken, "una tecla ya puesta no vale")
      expect(cap.i == 2, "y se sigue esperando la misma acción")
    end
    result = Pause.capture_feed(cap, k)
  end
  expect(result == "done", "al acabar, done")
  expect(cap.staging.LEFT == "A" and cap.staging.BTN1 == "K" and cap.staging.BTN3 == "M", "cada acción con su tecla")
  local c2 = Pause.capture_new("keys")
  expect(Pause.capture_feed(c2, "P") == nil and c2.i == 1, "la P (pausa) no vale")
  expect(Pause.capture_feed(c2, nil) == nil and c2.i == 1, "sin tecla, nada")
end)

test("pause: capturar los botones del mando (solo los tres botones)", function()
  fresh()
  local cap = Pause.capture_new("pad")
  expect(Pause.capture_feed(cap, "FaceRight") == nil, "uno")
  expect(Pause.capture_feed(cap, "FaceDown") == nil, "dos")
  expect(Pause.capture_feed(cap, "R1") == "done", "y tres")
  expect(cap.staging.BTN1 == "FaceRight" and cap.staging.BTN2 == "FaceDown" and cap.staging.BTN3 == "R1", "los botones")
end)
