-- Clase base de todos los comportamientos (IA) de enemigos.
--
-- Un ENEMIGO concreto (esqueleto, arpía...) no es una clase: es un personaje
-- de data/characters/<id>.json que dice qué IA usa ("behavior"), con qué
-- números (stats), qué sprite y qué animación va con cada pose. Ver
-- core/characters.lua y entities/enemies/init.lua.
--
-- Cada IA hereda con class.new(Enemy) y:
--   - declara sus valores por defecto: `stats` (combate: vida, puntos,
--     visión...) y `physics` por vista (movimiento: velocidad, gravedad...).
--     El personaje los sobrescribe; se fusionan con los de la base;
--   - dice su pose actual con pose(e) ("walk", "alert"...). La base anima el
--     sprite con la animación de esa pose y lo dibuja;
--   - sobrescribe los métodos que necesite (init, update, on_hit, draw),
--     y puede llamar a la base con Subclase.super.metodo(e, ...).
--
-- Métodos (e = instancia, tabla plana con `kind` = id del personaje y
-- `behavior` = id de la IA):
--   init(e, opts)          al crearse; opts viene del nivel
--   update(e, ctx, dt)     ctx = { player, level, mode, difficulty, cam, bullets }
--   pose(e)                pose actual (la base añade "hurt" al recibir un golpe)
--   on_hit(e, damage, ctx) devuelve true si muere
--   draw(e, cam)

local class = require("core.class")
local Camera = require("core.camera")
local Tilemap = require("core.tilemap")
local Anim = require("core.anim")
local Physics = require("core.physics")
local Patterns = require("core.patterns")
local Bullet = require("core.kit.entities.bullet")
local Config = require("core.config")

local Enemy = class.new()

Enemy.stats = {
  hp = 1,
  points = 100,        -- puntos al matarlo
  damage = 1,          -- vidas que quita al tocar al jugador
  -- Disparo (Enemy.shoot; core/patterns.lua). shot_rate = 0: no dispara.
  shot_rate = 0,       -- s entre ráfagas
  shot_delay = 0.8,    -- s antes de la primera (al aparecer en pantalla)
  shot_pattern = "aimed",
  shot_count = 1,
  shot_spread = 30,    -- grados
  shot_angle = 90,     -- grados (fan, ring, spiral): 90 = abajo
  shot_spin = 90,      -- grados/s (spiral)
  shot_speed = 160,    -- px/s
}

-- Física por vista. Las subclases ponen la suya.
Enemy.physics = {}

function Enemy.init(_e, _opts)
end

function Enemy.update(e, _ctx, dt)
  e.x = e.x + e.vx * dt
  e.y = e.y + e.vy * dt
  e.hit_timer = math.max(e.hit_timer - dt, 0)
end

function Enemy.pose(_e)
  return "idle"
end

-- Percepción del terreno (solo en niveles con mapa de baldosas): ¿se acaba
-- el suelo justo delante, en la dirección `dir`? Sirve para darse la vuelta
-- en los bordes en vez de caerse.
function Enemy.ledge_ahead(e, ctx, dir)
  local tm = ctx.level and ctx.level.tilemap
  if not tm or not e.on_ground then return false end
  local ahead_x = dir > 0 and (e.x + e.w + 2) or (e.x - 2)
  local feet = e.y + e.h
  -- También cuentan las plataformas que se mueven y los bloques que caen.
  return Tilemap.ground_below(tm, ahead_x, feet, tm.ts * 0.75) == nil
    and Physics.solid_below(ctx.level.solids, ahead_x, feet, tm.ts * 0.75) == nil
end

-- Zona de visión para el modo debug (core/debug.lua). Por defecto, un
-- círculo de radio e.sight alrededor del centro, si el enemigo tiene sight.
-- active = el jugador está dentro. Las subclases pueden cambiar la forma.
function Enemy.vision(e, player)
  if not e.sight then return nil end
  local cx, cy = e.x + e.w / 2, e.y + e.h / 2
  local active = false
  if player then
    local dx, dy = player.x + player.w / 2 - cx, player.y + player.h / 2 - cy
    active = dx * dx + dy * dy < e.sight * e.sight
  end
  return { type = "circle", x = cx, y = cy, r = e.sight, active = active }
end

-- Dispara ráfagas con su patrón (stats shot_*) hacia el jugador, desde el
-- centro. Solo mientras se ve en pantalla (ctx.cam) y si hay dónde poner
-- las balas (ctx.bullets). La llaman las IA que disparan.
function Enemy.shoot(e, ctx, dt)
  if (e.shot_rate or 0) <= 0 or not ctx.bullets then return end
  if ctx.cam and not Camera.is_visible(ctx.cam, e) then
    e.shot_timer = nil
    return
  end
  e.shot_time = (e.shot_time or 0) + dt
  e.shot_timer = (e.shot_timer or e.shot_delay) - dt
  if e.shot_timer > 0 then return end
  e.shot_timer = e.shot_rate
  local cx, cy = e.x + e.w / 2, e.y + e.h / 2
  local p = ctx.player
  local target = p and { x = p.x + p.w / 2, y = p.y + p.h / 2 } or nil
  local dirs = Patterns.directions({ pattern = e.shot_pattern, count = e.shot_count, spread = e.shot_spread,
                                     angle = e.shot_angle, spin = e.shot_spin }, cx, cy, target, e.shot_time)
  for _, d in ipairs(dirs) do
    table.insert(ctx.bullets, Bullet.new(cx, cy, d.x, d.y, "enemy", e.shot_speed, 1, nil, 8, Config.px(5)))
  end
  sfx.play("enemy_shoot")
end

-- Fases (jefes): el personaje puede tener "phases": [{"at": 0.66, "stats":
-- {...}}, ...]. Cuando su vida baja de esa fracción, cambia esos números
-- (otro patrón de disparo, más rápido...) y parpadea un momento. Sirve para
-- cualquier IA: lo que cambia son sus stats.
function Enemy.check_phases(e)
  for i, ph in ipairs(e.phases or {}) do
    if i > (e.phase or 0) and e.hp / e.max_hp <= (ph.at or 0) then
      e.phase = i
      for k, v in pairs(ph.stats or {}) do e[k] = v end
      e.hit_timer = 0.5
      e.shot_timer = ph.delay or 0.6
      effect.screen_shake(0.4, 4)
      sfx.play("phase")
    end
  end
end

function Enemy.on_hit(e, damage, _ctx)
  e.hp = e.hp - damage
  e.hit_timer = 0.1
  if e.hp <= 0 then
    e.alive = false
    return true
  end
  Enemy.check_phases(e)
  return false
end

-- Elige la animación de la pose (anims: pose -> animación, del personaje con
-- su dibujo). La llama el registro después de update. Si el dibujo no la
-- tiene, una parecida (Anim.resolve: "walk" -> "move" -> "idle") o, si
-- tampoco, sigue con la que tenía.
function Enemy.animate(e, cls, anims, dt)
  if not e.anim then return end
  local pose = e.hit_timer > 0 and "hurt" or cls.pose(e)
  -- En la vista desde arriba, hacia donde mira (e.dir) o se mueve: "walk_up"...
  local dir = nil
  if e.view == "top" then
    dir = e.dir and Anim.dir_of(e.dir.x, e.dir.y) or Anim.dir_of(e.vx, e.vy)
  end
  local name = Anim.resolve(e.sprite, anims, pose, dir)
  if name then
    Anim.play(e.anim, name)
  end
  Anim.update(e.anim, dt)
end

-- Cuerpo: el sprite del personaje o, sin él, la caja de color.
function Enemy.draw(e, cam)
  local x, y = Camera.sx(cam, e.x), Camera.sy(cam, e.y)
  if e.anim and Anim.available(e.sprite) and Anim.has(e.sprite, e.anim.name) then
    Anim.draw(e.anim, x, y, e.w, e.h, e.facing < 0)
  else
    local cls = require("core.kit.entities.enemies").class_of(e)
    cls.draw_box(e, x, y)
  end
end

-- Sin sprite: rectángulo del color del personaje (blanco al recibir un golpe)
-- con un "ojo" hacia donde mira.
function Enemy.draw_box(e, x, y)
  local color = e.hit_timer > 0 and gfx.COLOR_WHITE or e.color
  gfx.rect_fill(x, y, e.w, e.h, color)
  local ex = e.facing > 0 and x + e.w - 12 or x + 4
  gfx.rect_fill(ex, y + 8, 8, 8, gfx.COLOR_YELLOW)
end

return Enemy
