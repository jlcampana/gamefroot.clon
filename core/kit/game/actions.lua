-- Las acciones de los disparadores (core/triggers.lua) en este juego:
-- Triggers.update las va pasando a Actions.run cuando llega su momento.
--
--   open close toggle show hide extend retract press release start stop drop
--                       operaciones de mecanismos (target = id)
--   spawn               aparece el personaje de un spawner (target = id)
--   reveal              enseña un mecanismo (target, mode, time):
--                       core/reveal.lua; con mode "map", lo marca en el mapa
--   sfx                 name
--   music               name: la nueva música del nivel ("none" = silencio)
--   shake               time, amount
--   flash               time
--   cutscene            reproduce una cinemática (name = su id): game/cutscene_play.lua
--   light               iluminación: preset (o ambient) cambia el ambiente;
--                       target + on enciende o apaga una luz del nivel
--   scroll              autoscroll: speed = nueva velocidad de la cámara (px/s;
--                       0 = se para, para un jefe)
--
-- g = State.level; lv = el nivel (scenes/level.lua, con mech_defs).

local Mechanisms = require("core.mechanisms")
local Reveal = require("core.reveal")
local Characters = require("core.characters")
local Level = require("core.level")
local Enemies = require("core.kit.entities.enemies")
local LevelMap = require("core.kit.game.level_map")
local WorldPlay = require("core.kit.game.world_play")
local CutscenePlay = require("core.kit.game.cutscene_play")
local Music = require("core.kit.game.music")
local I18n = require("core.i18n")

local Actions = {}

local MECH_OPS = {
  open = true, close = true, toggle = true, show = true, hide = true,
  extend = true, retract = true, press = true, release = true,
  start = true, stop = true, drop = true,
}

local function spawn(g, lv, def)
  if not def or def.type ~= "spawner" or not Enemies.is_enemy(def.character or "") then
    print("AVISO: spawn sin spawner válido: " .. tostring(def and def.id))
    return
  end
  local ts = lv.tilemap.ts
  local size = Characters.size(Characters.require(def.character), def.sprite)
  local feet = (def.y + 1) * ts
  local e = Enemies.spawn(def.character, (def.x + 0.5) * ts - size.w / 2, feet - size.h,
    { ground_y = feet, view = Level.view(lv), sprite = def.sprite })
  table.insert(g.enemies, e)
  sfx.play("spawn")
end

function Actions.run(g, lv, a)
  -- "sala:id": un mecanismo de otra sala del mundo (se aplica al entrar en ella).
  local remote, local_id = WorldPlay.remote(a.target, a.action)
  if remote then return end
  local def = a.target and lv.mech_by_id[local_id or a.target]
  if MECH_OPS[a.action] then
    if def then
      Mechanisms.apply(def, g.mech[def.id], lv.tilemap, a.action)
    else
      print("AVISO: no hay mecanismo '" .. tostring(a.target) .. "'")
    end
  elseif a.action == "spawn" then
    spawn(g, lv, def)
  elseif a.action == "reveal" and a.mode == "map" then
    -- Se marca en el mapa (sin mover la cámara).
    if def then
      local b = Mechanisms.bounds(def, lv.tilemap.ts)
      LevelMap.mark(g, b.x + b.w / 2, b.y + b.h / 2)
    end
  elseif a.action == "reveal" then
    if def then
      g.reveal = Reveal.start(g.camera, Mechanisms.bounds(def, lv.tilemap.ts), a.mode, a.time,
        usagi.GAME_W, usagi.GAME_H)
    end
  elseif a.action == "light" then
    -- Iluminación: cambiar el ambiente ("preset" o "ambient") y encender o
    -- apagar una luz del nivel por su id ("target", "on").
    if a.preset or a.ambient then
      g.ambient_override = { ambient = a.ambient or { preset = a.preset } }
    end
    if a.target then
      g.lights_off = g.lights_off or {}
      g.lights_off[a.target] = (a.on == false) or nil
    end
  elseif a.action == "scroll" then
    g.camera.scroll_speed = a.speed or 0
  elseif a.action == "cutscene" then
    CutscenePlay.start(g, a.name)
  elseif a.action == "sfx" then
    sfx.play(I18n.asset("sfx", a.name or ""))
  elseif a.action == "music" then
    Music.set_level(a.name)
  elseif a.action == "shake" then
    effect.screen_shake(a.time or 0.3, a.amount or 4)
  elseif a.action == "flash" then
    effect.flash(a.time or 0.1, gfx.COLOR_WHITE)
  else
    print("AVISO: acción '" .. tostring(a.action) .. "' todavía no existe")
  end
end

return Actions
