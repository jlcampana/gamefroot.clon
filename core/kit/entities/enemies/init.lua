-- (core/kit: código de juego compartido por los juegos; ver docs/tecnica/kit.md.)
-- Registro de enemigos: crea instancias a partir de los PERSONAJES
-- (data/characters/<id>.json, hechos con tools/character-editor.py) y
-- despacha cada una al código de su comportamiento (IA) por `e.behavior`.
-- require("core.kit.entities.enemies") carga este archivo.
--
-- Para un enemigo nuevo con una IA que ya existe: créalo en el editor de
-- personajes (o un JSON en data/characters/ + su id en index.json) y ponlo
-- en un nivel. No hace falta código.
--
-- Para una IA nueva:
--   1. crea su archivo con class.new(Enemy) (o de otra IA), con sus stats,
--      physics, pose y métodos: en core/kit/entities/enemies/ si sirve a
--      todos los juegos, o en el juego si es solo suya;
--   2. regístrala: en la tabla `behaviors` de abajo (kit) o con
--      Enemies.register desde el main.lua del juego;
--   3. descríbela en assets/behaviors.json para que el editor la ofrezca.

local class = require("core.class")
local Camera = require("core.camera")
local Anim = require("core.anim")
local Characters = require("core.characters")
local Group = require("core.group")
local Difficulty = require("core.kit.game.difficulty")

local behaviors = {
  walker = require("core.kit.entities.enemies.walker"),
  flyer = require("core.kit.entities.enemies.flyer"),
  chaser = require("core.kit.entities.enemies.chaser"),
  guard = require("core.kit.entities.enemies.guard"),
  sentinel = require("core.kit.entities.enemies.sentinel"),
  path = require("core.kit.entities.enemies.path"),
  turret = require("core.kit.entities.enemies.turret"),
}

local Enemies = {}

-- Un juego puede añadir sus propias IA (o cambiar una) sin tocar el kit:
-- en su main.lua, Enemies.register("torreta", require("enemies.turret")).
function Enemies.register(name, cls)
  behaviors[name] = cls
end

function Enemies.class_of(e)
  return behaviors[e.behavior]
end

-- ¿Es `id` un personaje enemigo con una IA conocida?
function Enemies.is_enemy(id)
  local c = Characters.get(id)
  return c ~= nil and c.type == "enemy" and behaviors[c.behavior] ~= nil
end

-- Color de la caja sin sprite: "light_gray" -> gfx.COLOR_LIGHT_GRAY.
local function color_slot(name)
  return name and gfx["COLOR_" .. string.upper(name)] or gfx.COLOR_RED
end

-- Crea un enemigo. id = personaje; (x, y) = esquina superior izquierda de
-- la caja. opts: view ("side" por defecto), sprite (otro dibujo; sin él, el
-- del personaje) y lo que lea el init de la IA (ground_y, min_x, max_x, sight...).
function Enemies.spawn(id, x, y, opts)
  opts = opts or {}
  local c = Characters.require(id)
  local cls = behaviors[c.behavior]
  assert(cls, "unknown behavior '" .. tostring(c.behavior) .. "' in character " .. id)
  local view = opts.view or "side"
  assert(Characters.has_view(c, view), "character " .. id .. " cannot appear in a '" .. view .. "' level (views)")

  -- Valores de la IA, sobrescritos por los del personaje.
  local e = class.merged(cls, "stats")
  for k, v in pairs(c.stats) do e[k] = v end
  local defaults = (cls.physics or {})[view]
  for k, v in pairs(Characters.physics(id, view, defaults)) do e[k] = v end

  -- La dificultad escala los stats antes de init (que los usa, p. ej.
  -- vx = -speed) y lo que init fija después (sight).
  local d = Difficulty.current()
  Difficulty.scale_stats(e, d)
  e.kind = id
  e.behavior = c.behavior
  e.view = view
  e.x, e.y = x, y
  local sprite = Characters.sprite(c, opts.sprite)
  local size = Characters.size(c, sprite)
  e.w, e.h = size.w, size.h
  e.vx, e.vy = 0, 0
  e.facing = -1
  e.max_hp = e.hp
  e.hit_timer = 0
  e.alive = true
  e.color = color_slot(c.color)
  e.sprite = sprite
  e.anims = Characters.anims(c, sprite)   -- pose -> animación (solo con su dibujo)
  e.light = c.light
  e.phases = c.phases        -- jefes: cambios de stats al bajar la vida (Enemy.check_phases)
  -- Un jefe con presentación ("intro") espera quieto hasta que se ve: si no,
  -- con su visión larga, atacaría desde fuera de la pantalla antes de salir
  -- su cinemática (CutscenePlay.check_characters lo despierta).
  e.asleep = c.intro ~= nil or nil
  e.phase = 0
  cls.init(e, opts)
  Difficulty.scale_after_init(e, d)
  if sprite then
    e.anim = Anim.new(sprite, Anim.start(sprite, e.anims, cls.pose(e)))
  end
  return e
end

-- Crea todos los enemigos de una lista de spawns. Cada spawn:
-- { kind = <personaje>, x, y, ...opts }. `extra` se añade a las opts de todos.
function Enemies.spawn_all(spawns, extra)
  local list = {}
  for _, s in ipairs(spawns) do
    local opts = {}
    for k, v in pairs(extra or {}) do opts[k] = v end
    for k, v in pairs(s) do opts[k] = v end
    table.insert(list, Enemies.spawn(s.kind, s.x, s.y or 0, opts))
  end
  return list
end

-- Actualiza y anima los vivos, y quita los muertos. ctx.players = todos
-- los jugadores: cada enemigo recibe en ctx.player el activo más cercano (las
-- IA solo piensan en "el jugador"). Sin nadie activo, se quedan quietos.
function Enemies.update_all(list, ctx, dt)
  for _, e in ipairs(list) do
    if e.alive then
      local cls = Enemies.class_of(e)
      ctx.player = Group.nearest(ctx.players, e.x + e.w / 2, e.y + e.h / 2)
      if ctx.player and not e.asleep then
        cls.update(e, ctx, dt)
      end
      cls.animate(e, cls, e.anims or {}, dt)
    end
  end
  for i = #list, 1, -1 do
    if not list[i].alive then
      table.remove(list, i)
    end
  end
end

-- Devuelve true si el golpe lo mata.
function Enemies.hit(e, damage, ctx)
  return Enemies.class_of(e).on_hit(e, damage, ctx)
end

-- Zonas de visión de los enemigos vivos, para Debug.draw (cada uno, con
-- el jugador más cercano).
function Enemies.vision_shapes(list, players)
  local shapes = {}
  for _, e in ipairs(list) do
    local cls = Enemies.class_of(e)
    local player = Group.nearest(players, e.x + e.w / 2, e.y + e.h / 2)
    local shape = cls.vision and cls.vision(e, player)
    if shape then
      table.insert(shapes, shape)
    end
  end
  return shapes
end

function Enemies.draw_all(list, cam)
  for _, e in ipairs(list) do
    if Camera.is_visible(cam, e, 16) then
      Enemies.class_of(e).draw(e, cam)
    end
  end
end

return Enemies
