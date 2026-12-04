-- Cuerpo del jugador en el nivel: posición, física y estado de movimiento.
-- Las vidas y los puntos NO están aquí: van en State.stats
-- (game/player_stats.lua) porque se conservan entre niveles.
--
-- El jugador es una tabla plana (vive en State y sobrevive a la recarga en
-- vivo). Recibe una "intención" de game/controls.lua, nunca lee input.*.
--
-- Todo lo que lo distingue sale de su PERSONAJE (data/characters/<id>.json,
-- tools/character-editor.py) y de su DIBUJO (el del personaje u otro: el de
-- un enemigo, por ejemplo; la caja de colisión es la del dibujo si la tiene,
-- core/characters.lua): qué controles tiene (controls: move, jump, crouch,
-- shoot), stats (disparo, invulnerabilidad) y su física por vista
-- (data/physics/<id>.json: "side" para core/platformer.lua, "top" con speed).
--
-- Registro de movimientos, legible desde la escena (sonidos, animaciones...):
--   p.state   "idle" | "run" | "jump" | "fall" | "crouch" (lateral)
--             "idle" | "walk" (vista desde arriba)
--   p.facing  -1 izquierda, 1 derecha
--   p.aim_x, p.aim_y  dirección de disparo (vista desde arriba: 8 direcciones)
--   p.did     lo que pasó ESTE frame: jumped, landed, shot, hurt

local Bullet = require("core.kit.entities.bullet")
local Camera = require("core.camera")
local Anim = require("core.anim")
local Platformer = require("core.platformer")
local Debug = require("core.debug")
local Characters = require("core.characters")
local Tilemap = require("core.tilemap")
local WorldPlay = require("core.kit.game.world_play")
local Patterns = require("core.patterns")

local Player = {}

-- Valores por defecto de lo que el personaje no diga.
local STATS = {
  invuln_time = 1.5,      -- s invulnerable tras un golpe
  shoot_cooldown = 0.18,  -- s entre disparos
  bullet_speed = 440,
  bullet_damage = 1,
  shot_count = 1,         -- autoscroll: balas por disparo (en abanico)
  shot_spread = 12,       -- autoscroll: grados del abanico
}
local TOP_DEFAULTS = { speed = 160 }
-- Autoscroll (nave): velocidad normal y "despacio" (manteniendo saltar),
-- para esquivar con precisión.
local AUTOSCROLL_DEFAULTS = { speed = 240, focus_speed = 110 }
local HURT_POSE_TIME = 0.3 -- s que se ve la pose "hurt" tras un golpe

-- Física de cada personaje, por vista. Se guarda en una caché del módulo,
-- no en el jugador: al guardar data/physics/<id>.json con el juego en
-- `usagi dev`, el módulo se vuelve a ejecutar y se lee la nueva.
local tunings = {}

local function tuning(p, view)
  local key = p.kind .. "/" .. view
  if not tunings[key] then
    local defaults = view == "side" and Platformer.DEFAULTS or (view == "autoscroll" and AUTOSCROLL_DEFAULTS or TOP_DEFAULTS)
    tunings[key] = Characters.physics(p.kind, view, defaults)
  end
  return tunings[key]
end

local function char(p)
  return Characters.require(p.kind)
end

local function stat(p, name)
  return Characters.stat(char(p), name, STATS[name])
end

-- Crea el cuerpo del jugador con el personaje `id` (data/characters/<id>.json).
-- (x, y) = esquina superior izquierda de la caja; slot = número de jugador
-- (1..N, el de State.stats.players); sprite = otro dibujo (el de un enemigo,
-- p. ej.; sin él, el del personaje). p.out = true cuando se queda sin vidas.
function Player.new(x, y, id, slot, sprite)
  local c = Characters.require(id)
  assert(c.type == "player", "character " .. id .. " is not a player")
  sprite = Characters.sprite(c, sprite)
  local size = Characters.size(c, sprite)
  local anims = Characters.anims(c, sprite)
  return {
    kind = id,
    slot = slot or 1,
    light = c.light,   -- una luz que lleva encima (core/lighting.lua)
    out = false,
    sprite = sprite,
    anims = anims,     -- pose -> animación (solo con el dibujo del personaje)
    x = x, y = y, w = size.w, h = size.h,
    stand_h = size.h,
    crouch_h = size.crouch_h or size.h,
    vx = 0, vy = 0,
    facing = 1,
    aim_x = 1, aim_y = 0,
    state = "idle",
    on_ground = false,
    crouching = false,
    shoot_cooldown = 0,
    invuln = 0,
    did = { jumped = false, landed = false, shot = false, hurt = false, friendly_hit = false },
    anim = sprite and Anim.new(sprite, Anim.start(sprite, anims, "idle")) or nil,
  }
end

-- Quita de la intención lo que este personaje no sabe hacer (controls) y,
-- en un mundo de salas, lo que todavía no ha conseguido (WorldPlay.can:
-- habilidades bloqueadas con "locked" hasta coger su mejora).
local function filter(p, intent)
  local ctl = char(p).controls or {}
  local out = {}
  for k, v in pairs(intent) do out[k] = v end
  if ctl.move == false or not WorldPlay.can("move") then out.move_x, out.move_y = 0, 0 end
  if ctl.jump == false or not WorldPlay.can("jump") then out.jump, out.jump_held = false, false end
  if ctl.crouch == false or not WorldPlay.can("crouch") then out.crouch = false end
  if ctl.shoot == false or not WorldPlay.can("shoot") then out.shoot = false end
  return out
end

-- Física lateral con el doble salto de las mejoras: si el mundo lo bloquea,
-- sin él hasta conseguirlo; conseguido, al menos un salto en el aire.
local function side_tuning(p)
  local t = tuning(p, "side")
  if not WorldPlay.locked("double_jump") then return t end
  local air = WorldPlay.can("double_jump") and math.max(t.air_jumps, 1) or 0
  if air == t.air_jumps then return t end
  local copy = {}
  for k, v in pairs(t) do copy[k] = v end
  copy.air_jumps = air
  return copy
end

local function begin_frame(p, dt)
  p.did.jumped = false
  p.did.landed = false
  p.did.shot = false
  p.did.hurt = false
  p.did.friendly_hit = false
  p.shoot_cooldown = math.max(p.shoot_cooldown - dt, 0)
  p.invuln = math.max(p.invuln - dt, 0)
end

local function try_shoot(p, intent, bullets, dir_x, dir_y)
  if not intent.shoot or p.shoot_cooldown > 0 then return end
  local cx = p.x + p.w / 2 + dir_x * p.w / 2
  -- En lateral sale a la altura de la mano (60 % del cuerpo), así los
  -- enemigos bajos también reciben; agachada y en vista cenital, del centro.
  local cy = p.y + p.h * 0.6
  if dir_y ~= 0 or p.crouching then
    cy = p.y + p.h / 2 + dir_y * p.h / 2
  end
  table.insert(bullets, Bullet.new(cx, cy, dir_x, dir_y, "player", stat(p, "bullet_speed"), stat(p, "bullet_damage"), p.slot))
  p.shoot_cooldown = stat(p, "shoot_cooldown")
  p.did.shot = true
  sfx.play("shoot")
end

local function set_crouch(p, crouch)
  if crouch == p.crouching then return end
  local diff = p.stand_h - p.crouch_h
  if crouch then
    p.y = p.y + diff
    p.h = p.crouch_h
  else
    p.y = p.y - diff
    p.h = p.stand_h
  end
  p.crouching = crouch
end

-- Elige la pose según el estado y pone la animación que el personaje
-- tiene para ella (anims). Se llama al final de update_side y update_top.
-- Solo afecta al dibujo.
local function animate(p, dt, side)
  if not p.anim then return end
  local pose
  if p.invuln > stat(p, "invuln_time") - HURT_POSE_TIME then
    pose = "hurt"
  elseif side and p.crouching then
    pose = "crouch"
  elseif side and not p.on_ground then
    pose = p.vy < 0 and "jump" or "fall"
  elseif p.shoot_cooldown > 0 then
    pose = "attack"
  elseif p.state == "run" or p.state == "walk" then
    pose = "run"
  elseif p.did.landed or (p.pose == "land" and not Anim.finished(p.anim)) then
    pose = "land"
  else
    pose = "idle"
  end
  p.pose = pose
  -- En la vista desde arriba, mirando arriba o abajo: "run_up", "idle_down"...
  -- Si el dibujo no la tiene, una parecida (Anim.resolve) o sigue la que había.
  local name = Anim.resolve(p.sprite, p.anims, pose, not side and Anim.dir_of(p.aim_x, p.aim_y) or nil)
  if name then
    -- Cada disparo reinicia el golpe aunque ya se estuviera atacando.
    Anim.play(p.anim, name, p.did.shot and pose == "attack")
  end
  Anim.update(p.anim, dt)
end

-- Scroll lateral: core/platformer.lua mueve (aceleración, salto variable,
-- coyote time, jump buffer) y core/physics.lua aplica gravedad y suelo. Aquí
-- solo queda lo propio del jugador: agacharse, disparar y animarse.
-- level = { world_w, world_h, platforms = {rects} } o con tilemap.
function Player.update_side(p, intent, level, dt, bullets)
  begin_frame(p, dt)
  intent = filter(p, intent)

  set_crouch(p, intent.crouch and p.on_ground)

  if intent.move_x ~= 0 then
    p.facing = intent.move_x
  end

  local ev = Platformer.move(p, intent, side_tuning(p), level, dt,
    { can_move = not p.crouching, can_jump = not p.crouching })
  p.did.jumped = ev.jumped
  p.did.landed = ev.landed
  if ev.jumped then
    sfx.play("jump")
  end

  try_shoot(p, intent, bullets, p.facing, 0)

  if p.crouching then
    p.state = "crouch"
  elseif not p.on_ground then
    p.state = p.vy < 0 and "jump" or "fall"
  elseif intent.move_x ~= 0 or math.abs(p.vx) > 40 then
    p.state = "run"
  else
    p.state = "idle"
  end

  animate(p, dt, true)
end

-- Vista desde arriba: movimiento en 8 direcciones y disparo hacia donde
-- se mira. level = { world_w, world_h } o, en los niveles del editor, con
-- tilemap: entonces las paredes lo paran por los pies (Tilemap.move_top).
function Player.update_top(p, intent, level, dt, bullets)
  begin_frame(p, dt)
  intent = filter(p, intent)

  local moving = intent.move_x ~= 0 or intent.move_y ~= 0
  if moving then
    p.aim_x, p.aim_y = intent.move_x, intent.move_y
    if intent.move_x ~= 0 then
      p.facing = intent.move_x
    end
  end

  local dir = util.vec_normalize({ x = intent.move_x, y = intent.move_y })
  local speed = tuning(p, "top").speed
  p.vx, p.vy = dir.x * speed, dir.y * speed
  if level.tilemap then
    Tilemap.move_top(p, level.tilemap, dt)
  else
    p.x = util.clamp(p.x + p.vx * dt, 0, level.world_w - p.w)
    p.y = util.clamp(p.y + p.vy * dt, 0, level.world_h - p.h)
  end

  try_shoot(p, intent, bullets, p.aim_x, p.aim_y)

  p.state = moving and "walk" or "idle"

  animate(p, dt, false)
end

-- Autoscroll (matamarcianos): 8 direcciones sin inercia, "despacio"
-- manteniendo saltar, y disparo hacia delante (hacia donde avanza la
-- cámara) en abanico (stats shot_count / shot_spread). La escena ya lo ha
-- llevado con la cámara; aquí se mueve él y se queda dentro de la pantalla.
-- Con mapa, las paredes lo paran (la caja entera: vuela).
function Player.update_autoscroll(p, intent, level, cam, dt, bullets)
  begin_frame(p, dt)
  intent = filter(p, intent)
  local t = tuning(p, "autoscroll")
  local moving = intent.move_x ~= 0 or intent.move_y ~= 0
  local dir = util.vec_normalize({ x = intent.move_x, y = intent.move_y })
  local speed = intent.jump_held and t.focus_speed or t.speed
  p.vx, p.vy = dir.x * speed, dir.y * speed
  if level.tilemap then
    Tilemap.move_top(p, level.tilemap, dt, p.h)
  else
    p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
  end
  Camera.keep_inside(cam, p)

  local fx, fy = Camera.scroll_vector(cam)
  p.aim_x, p.aim_y = fx, fy
  if fx ~= 0 then p.facing = fx end
  if intent.shoot and p.shoot_cooldown <= 0 then
    local cx, cy = p.x + p.w / 2 + fx * p.w / 2, p.y + p.h / 2 + fy * p.h / 2
    -- El nivel del arma (mejoras "power"): +2 balas y un abanico más
    -- abierto por cada nivel.
    local power = State.stats and State.stats.players[p.slot] and State.stats.players[p.slot].power or 1
    local count = stat(p, "shot_count") + (power - 1) * 2
    local spread = stat(p, "shot_spread") + (power - 1) * 8
    local dirs = Patterns.directions({ pattern = "fan", count = count, spread = spread,
                                       angle = Patterns.angle_of(fx, fy) }, cx, cy, nil, 0)
    for _, d in ipairs(dirs) do
      table.insert(bullets, Bullet.new(cx, cy, d.x, d.y, "player", stat(p, "bullet_speed"), stat(p, "bullet_damage"),
                                       p.slot, 4))
    end
    p.shoot_cooldown = stat(p, "shoot_cooldown")
    p.did.shot = true
    sfx.play("shoot")
  end

  p.state = moving and "walk" or "idle"
  -- Inclinarse: pose "left" / "right" si el sprite la tiene (si no, la de siempre).
  animate(p, dt, false)
  local lean = intent.move_x < 0 and "left" or (intent.move_x > 0 and "right" or nil)
  if lean and p.anim and fy ~= 0 then
    local name = Anim.resolve(p.sprite, p.anims, lean)
    if name then Anim.play(p.anim, name) end
  end
end

-- ¿Ha quedado aplastado contra una pared? (Autoscroll: el borde de la
-- pantalla lo empuja dentro de algo sólido.)
function Player.crushed(p, level)
  local tm = level.tilemap
  if not tm then return false end
  local cx, cy = p.x + p.w / 2, p.y + p.h / 2
  return Tilemap.solid_at(tm, cx, cy)
end

-- Aplica un golpe si no es invulnerable. Devuelve true si le ha dolido; la
-- escena decide entonces qué hacer con las vidas (PlayerStats.lose_life).
function Player.hurt(p)
  if p.invuln > 0 then return false end
  if Debug.option("god") then return false end  -- modo debug: invencible
  p.invuln = stat(p, "invuln_time")
  p.did.hurt = true
  effect.screen_shake(0.25, 3)
  effect.flash(0.08, gfx.COLOR_RED)
  sfx.play("hurt")
  return true
end

function Player.respawn(p, x, y)
  set_crouch(p, false)
  p.x, p.y = x, y
  p.vx, p.vy = 0, 0
  p.invuln = stat(p, "invuln_time")
end

function Player.draw(p, cam)
  if p.invuln > 0 and p.invuln < stat(p, "invuln_time") - HURT_POSE_TIME and util.flash(p.invuln, 12) then return end

  local x, y = Camera.sx(cam, p.x), Camera.sy(cam, p.y)

  if p.anim and Anim.available(p.sprite) and Anim.has(p.sprite, p.anim.name) then
    Anim.draw(p.anim, x, y, p.w, p.h, p.facing < 0)
    return
  end

  -- Sin sprites.png: rectángulo con un "ojo" hacia donde mira / apunta.
  gfx.rect_fill(x, y, p.w, p.h, gfx.COLOR_PINK)
  local ex = x + p.w / 2 - 1 + p.aim_x * 3
  local ey = y + 4 + p.aim_y * 3
  if p.aim_y == 0 or cam.view == "side" then
    ex = x + (p.facing > 0 and p.w - 4 or 2)
    ey = y + 6
  end
  gfx.rect_fill(ex, ey, 2, 2, gfx.COLOR_WHITE)
end

return Player
