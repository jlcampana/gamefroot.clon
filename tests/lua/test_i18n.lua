---@diagnostic disable: lowercase-global, missing-fields, duplicate-set-field, assign-type-mismatch
-- core/i18n.lua: el idioma, los textos del core y de los datos, y las
-- versiones por idioma de los recursos. (usagi.read_json lee de FILES.)

local Config = require("core.config")
local I18n = require("core.i18n")
local STRINGS = require("core.strings")

local FILES
local saved
local function fresh(files, state)
  FILES = files or {}
  saved = nil
  usagi.read_json = function(path)
    if FILES[path] == nil then error("no existe " .. path) end
    return FILES[path]
  end
  usagi.save = function(t) saved = t end
  Config._reset()
  I18n._reset()
  State = state or {}
end

local GAME = { languages = { default = "es", available = { "es", "en", "ja" } } }

test("i18n: sin \"languages\" en game.json, solo español", function()
  fresh()
  expect(I18n.lang() == "es" and #I18n.config().available == 1, "es")
end)

test("i18n: el idioma elegido, el guardado o el de partida (y uno que no está, el de partida)", function()
  fresh({ ["game.json"] = GAME })
  expect(I18n.lang() == "es", "de partida")
  State.save = { lang = "ja" }
  expect(I18n.lang() == "ja", "el guardado")
  State.lang = "en"
  expect(I18n.lang() == "en", "el elegido")
  State.lang = "fr"
  State.save = nil
  expect(I18n.lang() == "es", "fr no está: es")
end)

test("i18n: izquierda/derecha da la vuelta por los idiomas y lo guarda", function()
  fresh({ ["game.json"] = GAME }, { save = { best = 0 } })
  expect(I18n.step(1) == "en" and I18n.step(1) == "ja" and I18n.step(1) == "es", "es -> en -> ja -> es")
  expect(I18n.step(-1) == "ja" and saved and saved.lang == "ja", "y se guarda (usagi.save)")
end)

test("i18n: un texto de los datos, en el idioma o el de partida", function()
  fresh({ ["game.json"] = GAME }, { lang = "en" })
  expect(I18n.text("Hola") == "Hola", "texto tal cual")
  expect(I18n.text({ es = "Hola", en = "Hello" }) == "Hello", "en")
  State.lang = "ja"
  expect(I18n.text({ es = "Hola", en = "Hello" }) == "Hola", "sin ja: el de partida")
  expect(I18n.text({ en = "Hello" }) == "Hello", "sin ja ni es: el que haya")
  expect(I18n.text(nil) == nil, "nada")
end)

test("i18n: los textos del core, con {valores}; un juego puede cambiarlos (data/strings.json)", function()
  fresh({ ["game.json"] = GAME }, { lang = "en" })
  expect(I18n.t("best", { n = 7 }) == "Best: 7", I18n.t("best", { n = 7 }))
  expect(I18n.t("no_existe") == "no_existe", "una clave que no existe: la clave")
  fresh({ ["game.json"] = GAME, ["strings.json"] = { new_game = { en = "Let's go!" } } }, { lang = "en" })
  expect(I18n.t("new_game") == "Let's go!", "el del juego")
end)

test("i18n: todas las claves del core están en español, inglés y japonés", function()
  local missing = {}
  for key, v in pairs(STRINGS) do
    for _, l in ipairs({ "es", "en", "ja" }) do
      if type(v[l]) ~= "string" or v[l] == "" then table.insert(missing, key .. "." .. l) end
    end
  end
  expect(#missing == 0, "faltan: " .. table.concat(missing, ", "))
end)

test("i18n: versiones por idioma de imágenes y sonidos (si no hay, la de siempre)", function()
  fresh({ ["game.json"] = GAME, ["variants.json"] = { sfx = { "voz.en" }, music = {} } }, { lang = "en" })
  expect(I18n.asset("sfx", "voz") == "voz.en", "voz.en")
  expect(I18n.asset("sfx", "salto") == "salto", "sin versión: salto")
  State.lang = "ja"
  expect(I18n.asset("sfx", "voz") == "voz", "sin voz.ja: voz")
  local images = { logo = {}, ["logo.ja"] = {} }
  expect(I18n.variant("logo", function(n) return images[n] ~= nil end) == "logo.ja", "logo.ja")
end)
