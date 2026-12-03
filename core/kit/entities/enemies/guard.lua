-- Guardia: ejemplo de IA con MÁQUINA DE ESTADOS y física
-- (docs/tecnica/ia-enemigos.md). Solo para niveles laterales.
--
--             ve al jugador          pasa alert_time
--   patrol ─────────────────→ alert ─────────────────→ charge
--     ↑                                                   │
--     │        pasa recover_time                          │ pasa charge_time
--     └──────────────────────── recover ←─────────────────┘
--
--   patrol   camina entre min_x y max_x mirando al frente
--   alert    se para, se gira hacia el jugador y parpadea con un "!":
--            es el AVISO (telegraph) que da tiempo al jugador a reaccionar
--   charge   embiste muy rápido en la dirección fijada al empezar
--   recover  se queda aturdido, con un "?": la ventana para atacarle
--
-- Si le disparan mientras patrulla, también pasa a alert (reacciona al daño).
-- Con shot_rate > 0 (stats shot_*, Enemy.shoot) dispara mientras patrulla o
-- está aturdido; normalmente es 0, y un jefe lo cambia en una fase ("phases").
-- Los números salen del personaje (data/characters/<id>.json, "stats":
-- patrol, sight, sight_height, alert_time, charge_time, recover_time) y de su
-- física (data/physics/<id>.json, "side": speed, charge_speed, gravity,
-- max_fall). opts del nivel: ground_y, min_x, max_x, sight.
-- Dificultad: ctx.difficulty.reaction multiplica alert_time y recover_time
-- (más alto = reacciona más tarde y se recupera más despacio).

local class = require("core.class")
local Text = require("core.text")
local Camera = require("core.camera")
local Config = require("core.config")
local Anim = require("core.anim")
local Physics = require("core.physics")
local Enemy = require("core.kit.entities.enemies.base")

-- "!" y "?" encima de la cabeza: grandes y centrados.
local BIG = { size = "big", align = "center" }

local Guard = class.new(Enemy)

Guard.stats = {
  hp = 4,
  points = 400,
  patrol = 160,        -- px a cada lado de donde aparece
  sight = 300,         -- px por delante
  sight_height = 80,   -- diferencia vertical máxima para "verte"
  alert_time = 0.6,
  charge_time = 0.9,
  recover_time = 1.2,
}

Guard.physics = {
  side = { speed = 50, charge_speed = 300, gravity = 1200, max_fall = 600 },
}

function Guard.init(e, opts)
  Guard.super.init(e, opts)
  if opts.ground_y then
    e.y = opts.ground_y - e.h
  end
  e.min_x = opts.min_x or e.x - e.patrol
  e.max_x = opts.max_x or e.x + e.patrol
  e.sight = opts.sight or e.sight
  e.on_ground = false
  e.state = "patrol"
  e.state_t = 0       -- segundos en el estado actual
  e.charge_dir = 0
end

-- La pose es el estado de la máquina: patrol, alert, charge, recover.
function Guard.pose(e)
  return e.state
end

local function set_state(e, state)
  e.state = state
  e.state_t = 0
end

local function face_player(e, p)
  local dx = (p.x + p.w / 2) - (e.x + e.w / 2)
  e.facing = dx >= 0 and 1 or -1
end

-- Percepción: ¿el jugador está delante, cerca y a una altura parecida?
local function sees(e, p)
  local dx = (p.x + p.w / 2) - (e.x + e.w / 2)
  local dy = math.abs((p.y + p.h) - (e.y + e.h)) -- compara los pies
  local in_front = dx * e.facing > 0
  return in_front and math.abs(dx) < e.sight and dy < e.sight_height
end

function Guard.update(e, ctx, dt)
  local p = ctx.player
  local reaction = ctx.difficulty and ctx.difficulty.reaction or 1
  e.hit_timer = math.max(e.hit_timer - dt, 0)
  e.state_t = e.state_t + dt

  -- DECIDIR: cada estado fija la velocidad y comprueba si debe cambiar.
  if e.state == "patrol" then
    if e.x <= e.min_x then
      e.facing = 1
    elseif e.x >= e.max_x then
      e.facing = -1
    end
    if Enemy.ledge_ahead(e, ctx, e.facing) then
      e.facing = -e.facing
    end
    e.vx = e.facing * e.speed
    if sees(e, p) then
      set_state(e, "alert")
    end

  elseif e.state == "alert" then
    e.vx = 0
    face_player(e, p)
    if e.state_t >= e.alert_time * reaction then
      e.charge_dir = e.facing -- la dirección se fija aquí: luego no corrige
      set_state(e, "charge")
    end

  elseif e.state == "charge" then
    e.vx = e.charge_dir * e.charge_speed
    if e.state_t >= e.charge_time then
      set_state(e, "recover")
    end

  elseif e.state == "recover" then
    e.vx = 0
    if e.state_t >= e.recover_time * reaction then
      set_state(e, "patrol")
    end
  end

  -- Disparar (si tiene shot_rate): no mientras avisa o embiste.
  if e.state == "patrol" or e.state == "recover" then
    Enemy.shoot(e, ctx, dt)
  end

  -- ACTUAR: la misma física que el jugador (gravedad + plataformas).
  Physics.step(e, ctx.level, dt, { gravity = e.gravity, max_fall = e.max_fall })
end

-- Visión para el modo debug: la zona que comprueba sees(). Te ve si TUS PIES
-- están dentro: delante de él, hasta e.sight de distancia y a menos de
-- e.sight_height por encima o por debajo de sus pies.
function Guard.vision(e, player)
  local cx = e.x + e.w / 2
  local feet = e.y + e.h
  local x = e.facing > 0 and cx or (cx - e.sight)
  return {
    type = "rect", x = x, y = feet - e.sight_height, w = e.sight, h = e.sight_height * 2,
    active = player ~= nil and e.state == "patrol" and sees(e, player) or e.state == "alert",
  }
end

function Guard.on_hit(e, damage, ctx)
  local died = Guard.super.on_hit(e, damage, ctx)
  if not died and e.state == "patrol" then
    face_player(e, ctx.player)
    set_state(e, "alert")
  end
  return died
end

function Guard.draw(e, cam)
  Guard.super.draw(e, cam)
  -- Encima del dibujo (Anim.top), no de la caja, y con el alto de la letra.
  local x = Camera.sx(cam, e.x) + e.w / 2
  local y = Anim.top(e.anim, Camera.sy(cam, e.y), e.h) - Text.line_height(BIG) - Config.px(2)
  if e.state == "alert" then
    Text.draw("!", x, y, gfx.COLOR_YELLOW, BIG)
  elseif e.state == "recover" then
    Text.draw("?", x, y, gfx.COLOR_LIGHT_GRAY, BIG)
  end
end

-- Sin sprite: la caja de la base, que además parpadea en alerta.
function Guard.draw_box(e, x, y)
  Guard.super.draw_box(e, x, y)
  if e.state == "alert" and util.flash(e.state_t, 10) then
    gfx.rect_fill(x, y, e.w, e.h, gfx.COLOR_WHITE)
  end
end

return Guard
