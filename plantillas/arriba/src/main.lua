-- Punto de entrada. Gestiona las escenas siguiendo el patrón del libro
-- (docs/tecnica/usagi/book/recipes/scenes.md): cada escena es un módulo en scenes/ con
-- update(dt) y draw(), y opcionalmente init() y close().

local Debug = require("core.debug")

local scenes = {
  title = require("core.kit.scenes.title"),
  join = require("core.kit.scenes.join"),
  level = require("core.kit.scenes.level"),
  game_over = require("core.kit.scenes.game_over"),
  credits = require("core.kit.scenes.credits"),
}

-- Cambia de escena en el siguiente _update para no hacerlo a mitad de frame.
function SwitchScene(key)
  assert(scenes[key], "scene not found: " .. key)
  State.pending_scene = key
end

function _init()
  State = {
    scene = nil,
    pending_scene = nil,
    save = usagi.load() or { best = 0 },
    stats = nil,   -- vidas y puntos de la partida en curso (game/player_stats.lua)
    result = nil,  -- "game_over" | "clear", lo lee la escena game_over
    difficulty = nil, -- "easy" | "normal" | "hard" (game/difficulty.lua)
  }
  State.difficulty = State.save.difficulty or "normal"

  -- Opciones de desarrollo: tools/dev.sh escribe data/dev.json con lo que se
  -- le pase (--debug, --level <nombre>) y lo borra al cerrar el juego.
  local dev = usagi.IS_DEV and Debug.dev_options() or {}
  -- "Probar" en el navegador (el editor web de gamefroot.clon): el servidor
  -- exporta el juego con data/probar.json = {"level": "<nivel>"} para empezar
  -- en el nivel que se está editando. Las exportaciones normales no lo llevan.
  if not usagi.IS_DEV then
    local ok, probar = pcall(usagi.read_json, "probar.json")
    if ok and type(probar) == "table" and probar.level then
      dev = { level = probar.level }
    end
  end
  State.debug = dev.debug or false
  Debug.apply_dev(dev)
  if dev.world then
    State.stats = nil
    State.members = nil
    require("core.kit.game.world_play").start(dev.world)
    SwitchScene("level")
  elseif dev.level then
    State.stats = nil -- la crea la escena con su personaje (PlayerStats.ensure)
    State.members = nil -- un jugador, con el personaje del nivel
    State.world = nil
    State.level_name = dev.level
    SwitchScene("level")
  else
    SwitchScene("title")
  end
end

function _update(dt)
  if State.pending_scene then
    local current = scenes[State.scene]
    if current and current.close then
      current.close()
    end

    State.scene = State.pending_scene
    State.pending_scene = nil

    if scenes[State.scene].init then
      scenes[State.scene].init()
    end
  end

  -- F1 (solo en desarrollo) enciende y apaga el modo debug; con el debug
  -- encendido, F2 abre su menú de opciones (core/debug.lua).
  if usagi.IS_DEV and input.key_pressed(input.KEY_F1) then
    State.debug = not State.debug
  end
  Debug.update()

  -- Cámara lenta del modo debug: todo el juego recibe un dt más pequeño.
  scenes[State.scene].update(dt * Debug.time_scale())
end

function _draw(_dt)
  gfx.clear(gfx.COLOR_BLACK)
  if State.scene then
    scenes[State.scene].draw()
  end
end
