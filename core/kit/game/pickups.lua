-- Objetos del nivel que se tocan (data/elements.json, "objects"):
--   pickup = "map"            el mapa del nivel o de la zona (game/level_map.lua)
--   pickup = "compass"        la brújula
--   pickup = "ability:<x>"    una mejora, una llave o una tarjeta (metroidvania,
--                             sigilo): double_jump, shoot, crouch, key_red,
--                             key_card1...; las puertas con "key": "card1"
--                             piden la tarjeta 1
--   pickup = "life"           una ración: una vida más
--   pickup = "power"          matamarcianos: sube el nivel del arma (hasta max_power)
--   pickup = "bomb"           matamarcianos: una bomba más
--   pickup = "coin"           monedas ("value", 1 por defecto): para la tienda
--   shop = true               un vendedor: encima, arriba = abrir su tienda (game/shop.lua)
--   rest = true               un banco: encima, arriba = descansar (apunta el mapa)
--   save = true               un punto de guardado: al tocarlo se guarda la
--                             partida (en un mundo de salas); en un nivel
--                             suelto es un PUNTO DE CONTROL: al caerse o
--                             perder una vida se vuelve ahí, no al principio
--                             (g.checkpoint = {x, y}, los pies)
-- Y las puertas con cerradura ("key": "red" en el mecanismo): se abren al
-- tocarlas con la llave de su color.
--
-- g.taken = { [i] = true }: objetos ya recogidos (índice en el nivel).
-- g.drops = { {type, x, y} }: los que han soltado los enemigos (Combat.killed).

local Map = require("core.map")
local Lighting = require("core.lighting")
local Level = require("core.level")
local Text = require("core.text")
local Config = require("core.config")
local Mechanisms = require("core.mechanisms")
local Group = require("core.group")
local LevelMap = require("core.kit.game.level_map")
local WorldPlay = require("core.kit.game.world_play")
local Inventory = require("core.kit.game.inventory")
local PlayerStats = require("core.kit.game.player_stats")
local I18n = require("core.i18n")

local Pickups = {}

local function box_of(o, def)
  return { x = o.x - (def.w or 32) / 2, y = o.y - (def.h or 32), w = def.w or 32, h = def.h or 32 }
end

-- Da lo que dice `pick` (el "pickup" de un objeto) al jugador que lo ha
-- cogido (g.picked_by) o, sin él, al jugador 1. Lo usan los objetos del
-- suelo y la tienda (game/shop.lua). label: el nombre para el aviso.
function Pickups.give(g, lv, pick, label, value)
  if pick == "coin" then
    PlayerStats.add_coins(State.stats, value or 1)
    sfx.play("coin")
    return
  elseif pick == "map" then
    g.map.has_map = true
    State.stats.maps[LevelMap.map_key(lv)] = true
    WorldPlay.give("map:" .. LevelMap.map_key(lv))
  elseif pick == "compass" then
    g.map.has_compass = true
    State.stats.compass = true
    WorldPlay.give("compass")
  elseif pick == "life" and Inventory.on() then
    -- Con inventario, la ración se guarda (se usa equipada: Inventory.absorb).
    Inventory.add_ration()
    g.notice = { text = I18n.t("notice_ration", { n = Inventory.rations() }), t = 2 }
  elseif pick == "life" then
    -- Ración: una vida más para quien la coge (sin pasar del máximo).
    local st = assert(State.stats)
    if st.shared_lives then
      st.shared.lives = math.min(st.shared.lives + 1, st.shared.max_lives)
    else
      local p = g.picked_by and st.players[g.picked_by.slot] or st.players[1]
      p.lives = math.min(p.lives + 1, p.max_lives)
    end
  elseif pick == "power" then
    local p = State.stats.players[g.picked_by and g.picked_by.slot or 1]
    p.power = math.min(p.power + 1, p.max_power)
    g.notice = { text = p.power >= p.max_power and I18n.t("notice_power_max") or I18n.t("notice_power", { n = p.power }), t = 1 }
  elseif pick == "bomb" then
    local p = State.stats.players[g.picked_by and g.picked_by.slot or 1]
    p.bombs = p.bombs + 1
    g.notice = { text = I18n.t("notice_bomb"), t = 1 }
  elseif pick:sub(1, 8) == "ability:" then
    WorldPlay.give(pick:sub(9))
    g.notice = { text = I18n.text(label) or pick, t = 2 }
  end
  sfx.play("pickup")
end

local function collect(g, lv, i, def)
  if i then g.taken[i] = true end
  Pickups.give(g, lv, def.pickup, def.label, def.value)
end

function Pickups.update(g, lv, intents, dt)
  local defs = lv.elements.objects or {}
  local active = Group.active(g.players)
  g.rest_hint = false
  g.touching_save = g.touching_save or {}
  if g.notice then
    g.notice.t = g.notice.t - dt
    if g.notice.t <= 0 then g.notice = nil end
  end
  for i, o in ipairs(lv.data.objects or {}) do
    local def = defs[o.type]
    if def and (def.pickup or def.rest or def.save) and not g.taken[i] then
      local box = box_of(o, def)
      local touching = false
      for _, p in ipairs(active) do
        if util.rect_overlap(p, box) then
          touching = true
          if def.pickup then
            g.picked_by = p
            collect(g, lv, i, def)
            break
          elseif def.rest then
            g.rest_hint = true
            local intent = intents[p.slot]
            if intent and intent.up_pressed then
              Map.rest(g.map)
              g.rest_flash = 0.6
              sfx.play("rest")
            end
          end
        end
      end
      -- Punto de guardado: se guarda al empezar a tocarlo (no en cada fotograma).
      if def.save then
        if touching and not g.touching_save[i] then
          if WorldPlay.active() then
            WorldPlay.save(o.x, o.y)
            g.notice = { text = I18n.t("notice_saved"), t = 1.5 }
            sfx.play("save")
          elseif not (g.checkpoint and g.checkpoint.x == o.x and g.checkpoint.y == o.y) then
            g.checkpoint = { x = o.x, y = o.y }
            g.notice = { text = I18n.t("notice_checkpoint"), t = 1.5 }
            sfx.play("save")
          end
        end
        g.touching_save[i] = touching
      end
    end
  end

  -- Lo que sueltan los enemigos (no son del nivel: se borran al cogerlos).
  for k = #(g.drops or {}), 1, -1 do
    local o = g.drops[k]
    local def = defs[o.type]
    if def and def.pickup then
      for _, p in ipairs(active) do
        if util.rect_overlap(p, box_of(o, def)) then
          g.picked_by = p
          collect(g, lv, nil, def)
          table.remove(g.drops, k)
          break
        end
      end
    end
  end

  -- Puertas con cerradura: se abren al tocarlas con su llave (con
  -- inventario, equipada; si la llevas sin equipar, lo avisa).
  local ts = lv.tilemap.ts
  for _, d in ipairs(lv.mech_defs) do
    if d.type == "door" and d.key and g.mech[d.id].state == "closed" and WorldPlay.has("key_" .. d.key) then
      local b = Mechanisms.bounds(d, ts)
      local near = { x = b.x - 4, y = b.y - 4, w = b.w + 8, h = b.h + 8 }
      for _, p in ipairs(active) do
        if util.rect_overlap(p, near) then
          if Inventory.can_open(d.key) then
            Mechanisms.apply(d, g.mech[d.id], lv.tilemap, "open")
            sfx.play("door")
          elseif not g.notice then
            g.notice = { text = I18n.t("notice_equip", { name = Inventory.label("key_" .. d.key, lv.elements) }), t = 1.5 }
          end
          break
        end
      end
    end
  end
end

-- Lo que han soltado los enemigos (en el mundo, con la cámara).
function Pickups.draw_drops(g, lv, cam)
  for _, o in ipairs(g.drops or {}) do
    Level.draw_object(lv, o, cam)
  end
end

-- Avisos en pantalla (mejora conseguida, partida guardada).
function Pickups.draw(g)
  if g.notice then
    local w, h = Text.measure(g.notice.text)
    local y = math.floor(usagi.GAME_H * 0.15)
    local px = Config.px
    gfx.rect_fill((usagi.GAME_W - w) / 2 - px(8), y - px(4), w + px(16), h + px(8), gfx.COLOR_BLACK, 0.7)
    Lighting.ui((usagi.GAME_W - w) / 2 - px(8), y - px(4), w + px(16), h + px(8))
    Text.centered(g.notice.text, y, gfx.COLOR_YELLOW)
  end
end

return Pickups
