-- (core/kit: código de juego compartido por los juegos; ver docs/tecnica/kit.md.)
-- El menú de pausa propio, con la letra del juego y en su idioma. El de Usagi
-- (pause_menu = true en usagi.conf) siempre usa su letra de serie, muy
-- pequeña en un juego a 1080p o vertical en una consola apaisada.
--
-- Solo sale si el de Usagi está desactivado: con él, Usagi se queda las
-- teclas de pausa y Controls.pause_pressed nunca es true. tools/export.py lo
-- desactiva en el APK de Android (en la RG, Start = Enter y Select = Esc);
-- en el PC, la web y la Steam Deck sigue el de Usagi, con sus opciones (las
-- teclas, el mando, girar la pantalla) y el Start del mando, que el juego no
-- puede leer.
--
-- Opciones: Continuar, Música (volumen 0-10), Idioma (si hay varios) y
-- Volver al título. Arriba/abajo eligen, izquierda/derecha cambian, BTN1
-- acepta y BTN2 o la tecla de pausa cierran.
--
-- Estado: State.pause = { sel } mientras está abierto (nil = cerrado).

local Config = require("core.config")
local I18n = require("core.i18n")
local Lighting = require("core.lighting")
local Music = require("core.kit.game.music")
local Text = require("core.text")

local Pause = {}

-- Las filas del menú: { id, label }.
function Pause.items()
  local list = {
    { id = "continue", label = I18n.t("pause_continue") },
    { id = "music", label = I18n.t("pause_music", { n = math.floor(Music.volume() * 10 + 0.5) }) },
  }
  if #I18n.config().available > 1 then
    table.insert(list, { id = "language", label = I18n.t("language", { name = I18n.name(I18n.lang()) }) })
  end
  table.insert(list, { id = "title", label = I18n.t("pause_to_title") })
  return list
end

function Pause.is_open()
  return State.pause ~= nil
end

-- Una fila elegida y lo que se pulsa: dir (-1, 0, 1) a izquierda/derecha y
-- accept (BTN1). Lógica pura: la usan las pruebas. Devuelve "close",
-- "title" o nil.
function Pause.act(id, dir, accept)
  if id == "music" and dir ~= 0 then
    Music.set_volume(math.floor(Music.volume() * 10 + 0.5) + dir)
  elseif id == "language" and dir ~= 0 then
    I18n.step(dir)
  elseif accept and id == "continue" then
    return "close"
  elseif accept and id == "title" then
    return "title"
  end
  return nil
end

-- Cada fotograma, antes que el juego. Devuelve true si está en pausa (el
-- juego no se actualiza).
function Pause.update()
  local key = require("game.controls").pause_pressed()   -- (al usarlo: así las pruebas de Lua no lo necesitan)
  if not State.pause then
    if key then
      State.pause = { sel = 1 }
      sfx.play("select")
    end
    return State.pause ~= nil
  end
  if key or input.pressed(input.BTN2) then
    State.pause = nil
    return true
  end
  local items = Pause.items()
  local p = State.pause
  if input.pressed(input.UP) then p.sel = (p.sel - 2) % #items + 1 end
  if input.pressed(input.DOWN) then p.sel = p.sel % #items + 1 end
  p.sel = math.max(1, math.min(#items, p.sel))
  local dir = input.pressed(input.LEFT) and -1 or (input.pressed(input.RIGHT) and 1 or 0)
  local result = Pause.act(items[p.sel].id, dir, input.pressed(input.BTN1))
  if result == "close" then
    State.pause = nil
  elseif result == "title" then
    State.pause = nil
    SwitchScene("title")
  end
  return true
end

function Pause.draw()
  if not State.pause then return end
  local w, h = usagi.GAME_W, usagi.GAME_H
  gfx.rect_fill(0, 0, w, h, gfx.COLOR_BLACK, 0.75)
  Lighting.ui(0, 0, w, h)
  local items = Pause.items()
  local col = Text.column(math.floor(h * 0.25))
  col(I18n.t("pause_title"), gfx.COLOR_YELLOW, { size = "title" }, 16)
  for i, it in ipairs(items) do
    local selected = i == State.pause.sel
    col(selected and ("> " .. it.label .. " <") or it.label, selected and gfx.COLOR_WHITE or gfx.COLOR_LIGHT_GRAY, nil, 6)
  end
  -- La ayuda, abajo; partida en líneas si no cabe (en un juego vertical, estrecho).
  local small = { size = "small" }
  local lines = Text.wrap(I18n.t("pause_help"), w - Config.px(16), small)
  local lh = Text.line_height(small)
  for i, line in ipairs(lines) do
    Text.centered(line, h - Config.px(8) - (#lines - i + 1) * lh, gfx.COLOR_LIGHT_GRAY, small)
  end
end

return Pause
