---@diagnostic disable: lowercase-global, missing-fields
-- core/kit/game/music.lua: qué suena y cuándo empieza de nuevo.
-- (`music` es un sustituto que apunta lo que se le pide.)

local Music = require("core.kit.game.music")

local calls
local function fresh()
  State = {}
  calls = {}
  music = {
    loop = function(t) table.insert(calls, "loop " .. t) end,
    play = function(t) table.insert(calls, "play " .. t) end,
    play_ex = function(t, _vol, _pitch, _pan, looping) table.insert(calls, (looping and "loop " or "play ") .. t) end,
    mutate = function(vol) table.insert(calls, "volume " .. vol) end,
    stop = function() table.insert(calls, "stop") end,
  }
end

test("music: un nivel pone su pista y el siguiente con la misma no la vuelve a empezar", function()
  fresh()
  Music.for_level({ music = "tema" })
  Music.for_level({ music = "tema" })
  expect(#calls == 1 and calls[1] == "loop tema", "una sola vez: " .. table.concat(calls, ", "))
  expect(Music.current() == "tema", "suena tema")
end)

test("music: sin el campo sigue la que sonaba; \"none\" la para", function()
  fresh()
  Music.for_level({ music = "tema" })
  Music.for_level({})
  expect(#calls == 1 and Music.current() == "tema", "sigue tema")
  Music.for_level({ music = "none" })
  expect(calls[2] == "stop" and Music.current() == nil, "silencio")
end)

test("music: al acabar una cinemática vuelve la del nivel", function()
  fresh()
  Music.for_level({ music = "tema" })
  Music.play("drama", false)        -- la cinemática cambia la música
  Music.back_to_level()
  expect(table.concat(calls, ", ") == "loop tema, play drama, loop tema", table.concat(calls, ", "))
  -- Contraprueba: si la cinemática no la cambió, no se vuelve a empezar.
  fresh()
  Music.for_level({ music = "tema" })
  Music.back_to_level()
  expect(#calls == 1, "no la empieza otra vez")
end)

test("music: un disparador cambia la del nivel (la del jefe sigue tras una cinemática)", function()
  fresh()
  Music.for_level({ music = "tema" })
  Music.set_level("jefe")
  Music.play("drama")
  Music.back_to_level()
  expect(Music.current() == "jefe", "vuelve la del jefe, no la del principio")
end)
