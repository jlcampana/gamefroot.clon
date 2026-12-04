-- (core/kit: la entrada por defecto de los juegos. El punto de enganche es
-- game/controls.lua de cada juego, que la devuelve tal cual o la cambia; las
-- pruebas del juego lo sustituyen por un bot. Ver docs/tecnica/kit.md.)
-- Traduce la entrada (teclado/gamepad) a una "intención" del jugador.
-- El jugador nunca lee input.* directamente: recibe esta tabla. Así la
-- lógica no depende del dispositivo y una IA, una demo o un replay pueden
-- generar intenciones igual que el mando.
--
-- Cada jugador lee de una FUENTE (source):
--   "any"    acciones de Usagi: cualquier teclado o mando (remapeable desde el
--            menú de pausa). Es la de un solo jugador.
--              flechas / WASD / stick -> mover;  BTN1 (Z / A) -> saltar
--              BTN2 (X / B) -> disparar (mantener = automático);  abajo -> agacharse
--              BTN3 (C / Y) -> abrir y cerrar el mapa;  arriba (pulsar) -> descansar en un banco
--   "keys1"  teclado, lado derecho: flechas; saltar "."; disparar "-"
--   "keys2"  teclado, lado izquierdo: W A S D; saltar F; disparar G
--   "pad:N"  el mando N. Solo con nuestro Usagi parcheado
--            (patches/usagi/v*/0002-input-per-gamepad.patch: input.gamepads() e
--            input.held(acción, N)); el Usagi oficial junta todos los mandos en "any".
--
-- Usagi junta todos los mandos y el teclado en las mismas acciones, así que
-- para varios jugadores en un ordenador cada uno necesita su fuente: dos
-- mitades del teclado (teclas directas, input.key_*: no se pueden remapear)
-- o un mando cada uno (con el parche).

local I18n = require("core.i18n")

local Controls = {}

-- Lo que añade nuestro parche de Usagi (input.gamepads y el número de mando
-- en input.held / pressed / released) no está en los stubs del Usagi oficial
-- (meta/usagi.lua): se usa a través de `raw` para que el LSP no avise.
local raw = input --[[@as any]]

local KEYSETS = {
  keys1 = {
    left = "KEY_LEFT", right = "KEY_RIGHT", up = "KEY_UP", down = "KEY_DOWN",
    jump = "KEY_PERIOD", shoot = "KEY_SLASH", map = "KEY_COMMA",
    label = "controls_keys1",   -- clave de core/strings.lua
  },
  keys2 = {
    left = "KEY_A", right = "KEY_D", up = "KEY_W", down = "KEY_S",
    jump = "KEY_F", shoot = "KEY_G", map = "KEY_H",
    label = "controls_keys2",
  },
}

-- ¿Puede este Usagi leer cada mando por separado? (patches/usagi/)
function Controls.has_pads()
  return raw.gamepads ~= nil
end

local function pad_of(source)
  return tonumber(source:match("^pad:(%d+)$"))
end

-- Fuentes con las que alguien se puede unir a la partida.
function Controls.sources()
  local list = { "keys1", "keys2" }
  if Controls.has_pads() then
    for _, n in ipairs(raw.gamepads()) do
      table.insert(list, "pad:" .. n)
    end
  end
  return list
end

function Controls.label(source)
  if KEYSETS[source] then return I18n.t(KEYSETS[source].label) end
  local n = pad_of(source)
  if n then return I18n.t("controls_pad", { n = n }) end
  return I18n.t("controls_any")
end

local function keyset_intent(k)
  local function held(name) return input.key_held(input[k[name]]) end
  local move_x, move_y = 0, 0
  if held("left") then move_x = move_x - 1 end
  if held("right") then move_x = move_x + 1 end
  if held("up") then move_y = move_y - 1 end
  if held("down") then move_y = move_y + 1 end
  return {
    move_x = move_x,
    move_y = move_y,
    jump = input.key_pressed(input[k.jump]),
    jump_held = held("jump"),
    shoot = held("shoot"),
    crouch = held("down"),
    -- Para menús (pantalla de unirse): pulsaciones de este frame.
    left_pressed = input.key_pressed(input[k.left]),
    right_pressed = input.key_pressed(input[k.right]),
    shoot_pressed = input.key_pressed(input[k.shoot]),
    up_pressed = input.key_pressed(input[k.up]),
    down_pressed = input.key_pressed(input[k.down]),
    map_pressed = input.key_pressed(input[k.map]),
  }
end

-- Acciones de Usagi; pad = nil (todos) o el número de mando (con el parche).
local function action_intent(pad)
  local function held(a) return raw.held(a, pad) end
  local function pressed(a) return raw.pressed(a, pad) end
  local move_x, move_y = 0, 0
  if held(input.LEFT) then move_x = move_x - 1 end
  if held(input.RIGHT) then move_x = move_x + 1 end
  if held(input.UP) then move_y = move_y - 1 end
  if held(input.DOWN) then move_y = move_y + 1 end
  return {
    move_x = move_x,
    move_y = move_y,
    jump = pressed(input.BTN1),
    jump_held = held(input.BTN1),
    shoot = held(input.BTN2),
    crouch = held(input.DOWN),
    left_pressed = pressed(input.LEFT),
    right_pressed = pressed(input.RIGHT),
    shoot_pressed = pressed(input.BTN2),
    up_pressed = pressed(input.UP),
    down_pressed = pressed(input.DOWN),
    map_pressed = pressed(input.BTN3),
  }
end

-- Intención de la fuente (por defecto "any").
function Controls.read(source)
  source = source or "any"
  if KEYSETS[source] then
    return keyset_intent(KEYSETS[source])
  end
  local n = pad_of(source)
  if n and Controls.has_pads() then
    return action_intent(n)
  end
  return action_intent(nil)
end

-- ¿Se ha pulsado pausa? Esc, P o Enter, o Start en un mando (con nuestro
-- parche: input.start_pressed; en el APK de Android, Start y Select/Atrás
-- llegan como Enter y Esc: tools/android/). Con el menú de pausa
-- de Usagi (pause_menu = true, lo normal) estas teclas se las queda Usagi y
-- esto nunca es true; el menú propio (game/pause.lua) solo sale cuando está
-- desactivado, como en la web y el APK (tools/export.py).
function Controls.pause_pressed()
  return input.key_pressed(input.KEY_ESCAPE) or input.key_pressed(input.KEY_P)
    or input.key_pressed(input.KEY_ENTER)
    or (raw.start_pressed ~= nil and raw.start_pressed())
end

-- Intención vacía (cinemáticas, jugador muerto, pausa propia...).
function Controls.none()
  return {
    move_x = 0, move_y = 0,
    jump = false, jump_held = false, shoot = false, crouch = false,
    left_pressed = false, right_pressed = false, shoot_pressed = false,
    up_pressed = false, down_pressed = false, map_pressed = false,
  }
end

return Controls
