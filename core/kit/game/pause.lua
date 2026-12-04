-- (core/kit: código de juego compartido por los juegos; ver docs/tecnica/kit.md.)
-- El menú de pausa propio, con la letra del juego y en su idioma. El de Usagi
-- (pause_menu = true en usagi.conf) siempre usa su letra de serie, muy
-- pequeña en un juego a 1080p o vertical en una consola apaisada.
--
-- Solo sale si el de Usagi está desactivado: con él, Usagi se queda las
-- teclas de pausa y Controls.pause_pressed nunca es true. tools/export.py lo
-- desactiva en la web y en el APK de Android, que la lleva dentro (en la RG,
-- Start = Enter y Select = Esc); en el PC y la Steam Deck sigue el de Usagi,
-- con sus opciones (las teclas, el mando, girar la pantalla). El Start del
-- mando lo abre con nuestro parche (input.start_pressed, game/controls.lua).
--
-- Opciones: Continuar, Música (volumen 0-10), Idioma (si hay varios),
-- Controles y Volver al título. Arriba/abajo eligen, izquierda/derecha
-- cambian, BTN1 acepta y BTN2 o la tecla de pausa cierran.
--
-- Controles: cambiar las teclas y los botones del mando, como en el menú de
-- Usagi (y en los mismos archivos: keymap.json y pad_map.json, o el
-- localStorage en la web). Lo hace con lo que añade nuestro parche del fork
-- (input.set_key_overrides, input.captured_key...); con un Usagi sin él, no
-- sale. Se pregunta una acción tras otra; Esc (o Start) cancela.
--
-- Estado: State.pause = { sel, view, csel, capture } mientras está abierto
-- (nil = cerrado). view = "main" | "controls"; capture = la captura en
-- marcha (Pause.capture_new).

local Config = require("core.config")
local I18n = require("core.i18n")
local Lighting = require("core.lighting")
local Music = require("core.kit.game.music")
local Text = require("core.text")

local Pause = {}

-- Lo que añade nuestro parche (no está en los stubs del Usagi oficial). Se
-- busca al usarlo: en las pruebas de Lua no hay input.
local function raw() return input --[[@as any]] or {} end

-- Las acciones de Usagi, en el orden en que se preguntan.
Pause.KEY_ACTIONS = { "LEFT", "RIGHT", "UP", "DOWN", "BTN1", "BTN2", "BTN3" }
Pause.PAD_ACTIONS = { "BTN1", "BTN2", "BTN3" }

-- ¿Puede este Usagi cambiar los controles? (y el mando: si hay alguno)
function Pause.can_remap()
  return raw().set_key_overrides ~= nil
end

local function has_pads()
  return raw().captured_button ~= nil and raw().gamepads ~= nil and #raw().gamepads() > 0
end

-- Las filas del menú: { id, label }.
function Pause.items()
  local list = {
    { id = "continue", label = I18n.t("pause_continue") },
    { id = "music", label = I18n.t("pause_music", { n = math.floor(Music.volume() * 10 + 0.5) }) },
  }
  if #I18n.config().available > 1 then
    table.insert(list, { id = "language", label = I18n.t("language", { name = I18n.name(I18n.lang()) }) })
  end
  if Pause.can_remap() then
    table.insert(list, { id = "controls", label = I18n.t("pause_controls") })
  end
  table.insert(list, { id = "title", label = I18n.t("pause_to_title") })
  return list
end

-- Las filas de la vista Controles.
function Pause.control_items()
  local list = { { id = "keys", label = I18n.t("remap_keys") } }
  if has_pads() then
    table.insert(list, { id = "pad", label = I18n.t("remap_pad") })
  end
  table.insert(list, { id = "reset", label = I18n.t("remap_reset") })
  table.insert(list, { id = "back", label = I18n.t("remap_back") })
  return list
end

-- Una captura nueva: kind = "keys" | "pad". Empieza esperando un fotograma
-- (la tecla con la que se ha elegido no cuenta como la primera).
function Pause.capture_new(kind)
  return { kind = kind, i = 1, staging = {}, wait = true, taken = false }
end

function Pause.capture_actions(cap)
  return cap.kind == "keys" and Pause.KEY_ACTIONS or Pause.PAD_ACTIONS
end

-- Lo pulsado (una etiqueta o nil) para la acción que toca. Lógica pura:
-- la usan las pruebas. Devuelve "done" al acabar (cap.staging = { ACCIÓN =
-- etiqueta }), o nil. Una tecla ya puesta en otra acción no vale (taken);
-- tampoco la P, que abre y cierra la pausa.
function Pause.capture_feed(cap, label)
  if not label or (cap.kind == "keys" and label == "P") then return nil end
  for _, used in pairs(cap.staging) do
    if used == label then
      cap.taken = true
      return nil
    end
  end
  local actions = Pause.capture_actions(cap)
  cap.staging[actions[cap.i]] = label
  cap.i = cap.i + 1
  cap.taken = false
  if cap.i > #actions then return "done" end
  return nil
end

-- Lo de cada fila de Controles al aceptarla. Devuelve "back" o nil.
function Pause.control_act(id)
  local p = State.pause
  if id == "keys" or id == "pad" then
    p.capture = Pause.capture_new(id)
  elseif id == "reset" then
    raw().set_key_overrides({})
    if raw().set_pad_overrides then raw().set_pad_overrides({}) end
  elseif id == "back" then
    return "back"
  end
  return nil
end

-- Un fotograma de captura.
local function update_capture(p)
  local cap = p.capture
  if cap.wait then
    cap.wait = false
    return
  end
  if input.key_pressed(input.KEY_ESCAPE) or (raw().start_pressed and raw().start_pressed()) then
    p.capture = nil
    return
  end
  local label
  if cap.kind == "keys" then label = raw().captured_key() else label = raw().captured_button() end
  if Pause.capture_feed(cap, label) == "done" then
    if cap.kind == "keys" then raw().set_key_overrides(cap.staging) else raw().set_pad_overrides(cap.staging) end
    p.capture = nil
    sfx.play("select")
  end
end

local function move_sel(sel, n)
  if input.pressed(input.UP) then sel = (sel - 2) % n + 1 end
  if input.pressed(input.DOWN) then sel = sel % n + 1 end
  return math.max(1, math.min(n, sel))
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
  elseif accept and id == "controls" then
    return "controls"
  end
  return nil
end

-- Cada fotograma, antes que el juego. Devuelve true si está en pausa (el
-- juego no se actualiza).
function Pause.update()
  local key = require("game.controls").pause_pressed()   -- (al usarlo: así las pruebas de Lua no lo necesitan)
  if not State.pause then
    if key then
      State.pause = { sel = 1, view = "main" }
      sfx.play("select")
    end
    return State.pause ~= nil
  end
  local p = State.pause
  if p.capture then
    update_capture(p)
    return true
  end
  if p.view == "controls" then
    local items = Pause.control_items()
    if key or input.pressed(input.BTN2) then
      p.view = "main"
      return true
    end
    p.csel = move_sel(p.csel or 1, #items)
    if input.pressed(input.BTN1) and Pause.control_act(items[p.csel].id) == "back" then
      p.view = "main"
    end
    return true
  end
  if key or input.pressed(input.BTN2) then
    State.pause = nil
    return true
  end
  local items = Pause.items()
  p.sel = move_sel(p.sel, #items)
  local dir = input.pressed(input.LEFT) and -1 or (input.pressed(input.RIGHT) and 1 or 0)
  local result = Pause.act(items[p.sel].id, dir, input.pressed(input.BTN1))
  if result == "close" then
    State.pause = nil
  elseif result == "title" then
    State.pause = nil
    SwitchScene("title")
  elseif result == "controls" then
    p.view, p.csel = "controls", 1
  end
  return true
end

-- La ayuda de abajo, partida en líneas si no cabe (en un juego vertical,
-- estrecho).
local function draw_help(text)
  local w, h = usagi.GAME_W, usagi.GAME_H
  local small = { size = "small" }
  local lines = Text.wrap(text, w - Config.px(16), small)
  local lh = Text.line_height(small)
  for i, line in ipairs(lines) do
    Text.centered(line, h - Config.px(8) - (#lines - i + 1) * lh, gfx.COLOR_LIGHT_GRAY, small)
  end
end

local function draw_rows(col, items, sel)
  for i, it in ipairs(items) do
    local selected = i == sel
    col(selected and ("> " .. it.label .. " <") or it.label, selected and gfx.COLOR_WHITE or gfx.COLOR_LIGHT_GRAY, nil, 6)
  end
end

-- Vista Controles: las filas y, debajo, qué hace cada acción ahora.
local function draw_controls(p)
  local h = usagi.GAME_H
  local small = { size = "small" }
  local col, skip = Text.column(math.floor(h * 0.08))
  col(I18n.t("remap_title"), gfx.COLOR_YELLOW, { size = "big" }, 10)
  local cap = p.capture
  if cap then
    local action = Pause.capture_actions(cap)[cap.i]
    col(I18n.t(cap.kind == "keys" and "remap_press_key" or "remap_press_button"), gfx.COLOR_WHITE, nil, 4)
    col(I18n.t("remap_action_" .. action), gfx.COLOR_PEACH, { size = "big" }, 6)
    col(cap.taken and I18n.t("remap_taken") or nil, gfx.COLOR_YELLOW, small, 6)
    draw_help(I18n.t("remap_cancel"))
    return
  end
  draw_rows(col, Pause.control_items(), p.csel or 1)
  skip(6)
  local b = raw().bindings and raw().bindings() or {}
  for _, action in ipairs(Pause.KEY_ACTIONS) do
    local row = b[action] or {}
    local line = I18n.t("remap_action_" .. action) .. ": " .. (row.keys or "?")
    if row.pad and row.pad ~= "" and action:match("^BTN") then
      line = line .. "  /  " .. row.pad
    end
    col(line, gfx.COLOR_LIGHT_GRAY, small, 1)
  end
  draw_help(I18n.t("pause_help"))
end

function Pause.draw()
  if not State.pause then return end
  local w, h = usagi.GAME_W, usagi.GAME_H
  gfx.rect_fill(0, 0, w, h, gfx.COLOR_BLACK, 0.75)
  Lighting.ui(0, 0, w, h)
  if State.pause.view == "controls" then
    return draw_controls(State.pause)
  end
  local col = Text.column(math.floor(h * 0.25))
  col(I18n.t("pause_title"), gfx.COLOR_YELLOW, { size = "title" }, 16)
  draw_rows(col, Pause.items(), State.pause.sel)
  draw_help(I18n.t("pause_help"))
end

return Pause
