-- Reglas de combate comunes a todos los modos: balas contra enemigos y
-- jugadores, y enemigos contra jugadores.
-- g = estado de la escena { players, enemies, bullets }.
-- ctx.friendly_fire: ¿las balas de un jugador hieren a los demás?

local Bullet = require("core.kit.entities.bullet")
local Enemies = require("core.kit.entities.enemies")
local Player = require("core.kit.entities.player")
local PlayerStats = require("core.kit.game.player_stats")
local Tilemap = require("core.tilemap")
local Group = require("core.group")
local Camera = require("core.camera")
local Inventory = require("core.kit.game.inventory")

local Combat = {}

local function out_of_world(b, level)
  return b.x < -16 or b.y < -16 or b.x > level.world_w + 16 or b.y > level.world_h + 16
end

function Combat.update_bullets(g, level, dt)
  -- En un autoscroll, lo que sale de la pantalla ya no vuelve.
  local cam = g.camera and g.camera.mode == "autoscroll" and g.camera or nil
  for _, b in ipairs(g.bullets) do
    Bullet.update(b, dt)
    -- Las balas se paran en las paredes y el terreno (niveles con mapa).
    if out_of_world(b, level) or (level.tilemap and Tilemap.solid_at(level.tilemap, b.x, b.y))
      or (cam and not Camera.is_visible(cam, { x = b.x - b.r, y = b.y - b.r, w = b.r * 2, h = b.r * 2 }, 16)) then
      b.alive = false
    end
  end
end

-- Un golpe a un jugador (balas, enemigos, pinchos...). Devuelve true si la
-- partida se ha acabado (nadie sigue jugando).
function Combat.hurt_player(p, damage, stats)
  if not Player.hurt(p) then return false end
  -- Una ración equipada (inventario) se gasta en vez de la vida.
  if Inventory.absorb() then return false end
  PlayerStats.on_hurt(stats, p.slot)   -- pierde el multiplicador y el nivel del arma
  for _ = 1, damage do
    if PlayerStats.lose_life(stats, p.slot) then
      p.out = true
      break
    end
  end
  return PlayerStats.game_over(stats)
end

-- Un enemigo derribado por el jugador `slot`: sus puntos (con el
-- multiplicador) y, si su personaje lo dice (stat "drop"), suelta un objeto
-- (una mejora de arma, una bomba...: los recoge game/pickups.lua).
function Combat.killed(g, stats, e, slot)
  PlayerStats.add_kill(stats, slot, e.points)
  if e.drop and e.drop ~= "" then
    g.drops = g.drops or {}
    table.insert(g.drops, { type = e.drop, x = e.x + e.w / 2, y = e.y + e.h })
  end
  effect.hitstop(0.04)
  sfx.play("explode")
end

-- Resuelve impactos. Devuelve true si la partida se ha acabado.
function Combat.resolve(g, stats, ctx)
  for _, b in ipairs(g.bullets) do
    if b.alive and b.from == "player" then
      for _, e in ipairs(g.enemies) do
        if e.alive and util.circ_rect_overlap(b, e) then
          b.alive = false
          if Enemies.hit(e, b.damage, ctx) then
            Combat.killed(g, stats, e, b.owner or 1)
          else
            sfx.play("hit")
          end
          break
        end
      end
    end
    -- Balas contra jugadores: las de los enemigos siempre; las de otro
    -- jugador, solo con fuego amigo (Group.can_hurt).
    if b.alive then
      for _, p in ipairs(g.players) do
        local owner = b.from == "player" and b.owner or nil
        if not p.out and Group.can_hurt(owner, p.slot, ctx.friendly_fire) and util.circ_rect_overlap(b, p) then
          b.alive = false
          if owner then p.did.friendly_hit = true end
          if Combat.hurt_player(p, b.damage, stats) then return true end
          break
        end
      end
    end
  end

  for i = #g.bullets, 1, -1 do
    if not g.bullets[i].alive then
      table.remove(g.bullets, i)
    end
  end

  for _, e in ipairs(g.enemies) do
    for _, p in ipairs(g.players) do
      if e.alive and not p.out and util.rect_overlap(e, p) then
        if Combat.hurt_player(p, e.damage, stats) then return true end
      end
    end
  end
  return false
end

return Combat
