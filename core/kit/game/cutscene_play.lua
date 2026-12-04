-- Cinemáticas en la escena de juego (core/cutscene.lua hace el trabajo).
-- Ver docs/tecnica/cinematicas.md.
--
-- Cuándo empiezan:
--   - la acción "cutscene" de un disparador ({"action": "cutscene", "name": id});
--   - el nivel: "on_start" (al empezar) y "on_finish" (al completarlo, antes
--     del resultado o del nivel siguiente);
--   - un personaje enemigo: "intro" (la primera vez que sale en pantalla) y
--     "defeat" (al morir). Para los jefes.
-- Mientras dura, el juego se para: los jugadores no se mueven y los
-- enemigos esperan. Saltar o disparar hacen avanzar el texto.
--
-- Estado en State.level: cutscene (core/cutscene.lua), intro_done, defeat_done.

local Cutscene = require("core.cutscene")
local Camera = require("core.camera")
local Characters = require("core.characters")
local Group = require("core.group")
local Music = require("core.kit.game.music")
local I18n = require("core.i18n")

local CutscenePlay = {}

local images_cache = nil

-- Las posiciones de las imágenes en sprites.png (data/images.json): las
-- usan las cinemáticas y el logotipo del título.
local function images()
  if images_cache == nil then
    local ok, data = pcall(usagi.read_json, "images.json")
    images_cache = ok and data or {}
  end
  return images_cache
end

CutscenePlay.images = images

function CutscenePlay.start(g, id)
  if not Cutscene.load(id) then
    print("AVISO: no hay cinemática '" .. tostring(id) .. "' (data/cutscenes/" .. tostring(id) .. ".json)")
    return
  end
  g.cutscene = Cutscene.start(id)
end

function CutscenePlay.active(g)
  return g.cutscene ~= nil
end

-- ¿Quién? "player" (el jugador 1) o el id de un personaje enemigo.
local function who(g, name)
  if name == "player" or name == nil then return Group.active(g.players)[1] or g.players[1] end
  for _, e in ipairs(g.enemies) do
    if e.kind == name then return e end
  end
  return nil
end

local function hooks(g)
  return {
    sfx = function(name) sfx.play(I18n.asset("sfx", name or "")) end,   -- con versión por idioma, esa
    music = function(track, loop) Music.play(track, loop) end,
    shake = function(time, intensity) effect.screen_shake(time, intensity) end,
    flash = function(time) effect.flash(time, gfx.COLOR_WHITE) end,
    face = function(s)
      local b = who(g, s.who)
      if b then b.facing = s.dir or 1 end
    end,
    -- La cámara viaja a un punto (o a un personaje) en `time` s.
    camera = function(s, _dt, t)
      local cam = g.camera
      local st = g.cutscene
      if not st.cam_from then st.cam_from = { x = cam.x, y = cam.y } end
      local tx, ty
      local target = s.target and who(g, s.target)
      if target then
        tx, ty = target.x + target.w / 2 - usagi.GAME_W / 2, target.y + target.h / 2 - usagi.GAME_H / 2
      else
        tx, ty = (s.x or cam.x) - usagi.GAME_W / 2, (s.y or cam.y) - usagi.GAME_H / 2
      end
      tx = util.clamp(tx, 0, math.max(0, cam.world_w - usagi.GAME_W))
      ty = util.clamp(ty, 0, math.max(0, cam.world_h - usagi.GAME_H))
      local k = math.min(1, t / (s.time or 1))
      cam.x = util.lerp(st.cam_from.x, tx, k)
      cam.y = util.lerp(st.cam_from.y, ty, k)
      if k >= 1 then st.cam_from = nil end
      return k >= 1
    end,
    -- Un personaje anda hasta la x (px) en `time` s.
    move = function(s, dt, t)
      local b = who(g, s.who)
      if not b then return true end
      local st = g.cutscene
      if not st.move_from then st.move_from = b.x end
      local tx = (s.x or b.x) - b.w / 2
      local k = math.min(1, t / (s.time or 1))
      local nx = util.lerp(st.move_from, tx, k)
      if nx ~= b.x then b.facing = nx > b.x and 1 or -1 end
      b.vx = (nx - b.x) / math.max(dt, 0.001)
      b.x = nx
      if k >= 1 then
        st.move_from = nil
        b.vx = 0
      end
      return k >= 1
    end,
  }
end

-- Avanza la cinemática. Devuelve true mientras dure (el juego se para).
function CutscenePlay.update(g, intents, dt)
  if not g.cutscene then return false end
  local advance = false
  for _, it in pairs(intents) do
    if it.jump or it.shoot_pressed then advance = true end
  end
  local def = Cutscene.load(g.cutscene.id)
  if not def or not Cutscene.update(g.cutscene, def, dt, advance, hooks(g)) then
    g.cutscene = nil
    Music.back_to_level()  -- si la cinemática cambió la música, vuelve la del nivel
    return false
  end
  return true
end

-- Jefes: "intro" la primera vez que salen en pantalla; "defeat" al morir.
function CutscenePlay.check_characters(g)
  g.intro_done = g.intro_done or {}
  g.defeat_done = g.defeat_done or {}
  local alive = {}
  for _, e in ipairs(g.enemies) do
    alive[e.obj_index or -1] = true
    local c = Characters.get(e.kind)
    local key = e.obj_index or e.kind
    if c and c.intro and not g.intro_done[key] and Camera.is_visible(g.camera, e) then
      g.intro_done[key] = true
      e.asleep = nil   -- ya puede actuar (core/kit/entities/enemies/init.lua)
      CutscenePlay.start(g, c.intro)
      return
    end
  end
  for i, kind in pairs(g.spawned or {}) do
    local c = Characters.get(kind)
    if c and c.defeat and not alive[i] and not g.defeat_done[i] then
      g.defeat_done[i] = true
      CutscenePlay.start(g, c.defeat)
      return
    end
  end
end

function CutscenePlay.draw(g)
  if g.cutscene then
    Cutscene.draw(g.cutscene, images())
  end
end

return CutscenePlay
