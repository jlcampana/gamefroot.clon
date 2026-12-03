-- El mapa en la escena de juego (core/map.lua hace el trabajo): qué se ha
-- visto, el minimapa y el mapa completo. Ver docs/tecnica/mapa.md. Los objetos
-- mapa y brújula y los bancos los recoge game/pickups.lua.
--
-- Estado en State.level: map (core/map.lua), taken = {[i] = true} (objetos
-- recogidos, por su índice en el nivel), map_open, map_cx/map_cy (centro
-- del mapa completo, en celdas), rest_hint (el jugador está en un banco).
--
-- Marcas del jugador ("marks": true en el mapa de game.json, por defecto):
-- con el mapa completo abierto, SALTAR pone una marca en la cruz del centro
-- (o quita la que haya cerca) y DISPARAR cambia el color de la próxima. Son
-- de la partida y de cada mapa (el del nivel o, en un mundo, el de la zona):
-- State.stats.map_marks[map_key] = { {x, y, color} }.

local Map = require("core.map")
local Lighting = require("core.lighting")
local Text = require("core.text")
local Config = require("core.config")
local Group = require("core.group")
local World = require("core.world")
local I18n = require("core.i18n")

local SMALL = { size = "small" }

local LevelMap = {}

local PAN_SPEED = 30      -- celdas por segundo al mover el mapa completo
local MARK_COLORS = { "COLOR_RED", "COLOR_YELLOW", "COLOR_GREEN", "COLOR_BLUE" }
local MAX_MARKS = 20
local MINI = { w = 128, h = 72, scale = 2 }  -- a 640x360; x Config.px

function LevelMap.cfg(lv)
  return Config.map(lv.data)
end

-- De qué es el objeto "mapa": del nivel o, en un mundo, de la zona de la
-- sala (sin zona, de la sala).
local function map_key(lv)
  if State.world then
    local room = World.load(State.world.name).rooms[State.world.room] or {}
    return "zone:" .. (room.zone or State.world.room)
  end
  return lv.name
end

function LevelMap.init(g, lv)
  g.map = Map.new_state()
  -- En un mundo también se guardan con la partida (como "habilidades").
  local abilities = State.world and State.world.abilities or {}
  g.map.has_map = State.stats.maps[map_key(lv)] == true or abilities["map:" .. map_key(lv)] == true
  g.map.has_compass = State.stats.compass == true or abilities.compass == true
  g.taken = {}
  g.map_open = false
end

-- Marcas del mapa: jugadores (si la brújula lo permite), meta, bancos,
-- puertas y lo marcado por reveal en modo "map".
local function marks(g, lv, cfg)
  local out = {}
  local defs = lv.elements.objects or {}
  for _, o in ipairs(lv.data.objects or {}) do
    if o.type == "goal" then
      table.insert(out, { x = o.x, y = o.y - 16, color = gfx.COLOR_YELLOW })
    elseif defs[o.type] and defs[o.type].rest then
      table.insert(out, { x = o.x, y = o.y - 8, color = gfx.COLOR_GREEN })
    end
  end
  for _, m in ipairs(g.map.marks) do
    table.insert(out, { x = m.x, y = m.y, color = gfx.COLOR_ORANGE, blink = true })
  end
  for _, m in ipairs(LevelMap.player_marks(lv)) do
    table.insert(out, { x = m.x, y = m.y, color = gfx[m.color] or gfx.COLOR_RED, size = 2 })
  end
  if Map.shows_player(g.map, cfg) then
    for _, p in ipairs(Group.active(g.players)) do
      table.insert(out, { x = p.x + p.w / 2, y = p.y + p.h / 2, color = gfx.COLOR_PINK, blink = true })
    end
  end
  return out
end

-- Las marcas del jugador en el mapa de este nivel (o zona).
function LevelMap.player_marks(lv)
  local s = assert(State.stats)
  s.map_marks = s.map_marks or {}
  local key = map_key(lv)
  s.map_marks[key] = s.map_marks[key] or {}
  return s.map_marks[key]
end

function LevelMap.mark_color()
  return MARK_COLORS[(State.stats.mark_color or 0) % #MARK_COLORS + 1]
end

-- Abrir y cerrar el mapa completo y moverlo. Devuelve true si está abierto
-- (la escena pausa el juego). intents = { [slot] = intención }.
function LevelMap.update_open(g, lv, intents, dt)
  local cfg = LevelMap.cfg(lv)
  if not cfg.enabled then return false end
  for _, intent in pairs(intents) do
    if intent.map_pressed then
      g.map_open = not g.map_open
      if g.map_open then
        local p = Group.active(g.players)[1] or g.players[1]
        g.map_cx = (p.x + p.w / 2) / lv.tilemap.ts
        g.map_cy = (p.y + p.h / 2) / lv.tilemap.ts
      end
      break
    end
  end
  if not g.map_open then return false end
  -- Lo mueve el jugador 1 (o el primero que haya).
  local first = intents[1]
  if not first then
    for _, it in pairs(intents) do first = it break end
  end
  if first then
    local grid = Map.grid(lv.tilemap)
    g.map_cx = util.clamp(g.map_cx + first.move_x * PAN_SPEED * dt, 0, grid.w)
    g.map_cy = util.clamp(g.map_cy + first.move_y * PAN_SPEED * dt, 0, grid.h)
    -- Marcas del jugador (en el mapa del nivel, no en el del mundo).
    if cfg.marks and not State.world then
      if first.jump then
        local ts = lv.tilemap.ts
        local r = Map.toggle_mark(LevelMap.player_marks(lv), g.map_cx * ts, g.map_cy * ts, ts * 1.5,
          LevelMap.mark_color(), MAX_MARKS)
        sfx.play(r == "full" and "error" or "mark")
      elseif first.shoot_pressed then
        State.stats.mark_color = ((State.stats.mark_color or 0) + 1) % #MARK_COLORS
      end
    end
  end
  return true
end

-- Cada fotograma de juego: lo que hay en pantalla se ve. (Los objetos que
-- se recogen y los bancos están en game/pickups.lua.)
function LevelMap.update(g, lv, dt)
  local cfg = LevelMap.cfg(lv)
  g.rest_flash = math.max(0, (g.rest_flash or 0) - dt)
  if not cfg.enabled then return end
  Map.see(g.map, cfg, lv.tilemap, { x = g.camera.x, y = g.camera.y, w = usagi.GAME_W, h = usagi.GAME_H })
end

-- De qué es el objeto "mapa" (lo usa game/pickups.lua).
LevelMap.map_key = map_key

-- Una marca en el mapa (reveal en modo "map").
function LevelMap.mark(g, x, y)
  table.insert(g.map.marks, { x = x, y = y })
end

-- Mapa del mundo: cada sala es un rectángulo en su sitio de la rejilla
-- (rooms.<id>.map), con el color de su zona. Se ve según el modo: las
-- visitadas (explore), las de las zonas cuyo mapa tienes (item), o todas.
local function draw_world_map(cfg, box)
  local w = World.load(State.world.name)
  local x1, y1 = 1, 1
  for _, r in pairs(w.rooms) do
    local m = r.map or { 0, 0, 1, 1 }
    x1, y1 = math.max(x1, m[1] + m[3]), math.max(y1, m[2] + m[4])
  end
  local s = math.max(4, math.floor(math.min((box.w - 16) / x1, (box.h - 40) / y1)))
  local ox = box.x + (box.w - x1 * s) / 2
  local oy = box.y + 20 + (box.h - 20 - y1 * s) / 2
  gfx.rect_fill(box.x, box.y, box.w, box.h, gfx.COLOR_BLACK, 0.95)
  for id, r in pairs(w.rooms) do
    local m = r.map or { 0, 0, 1, 1 }
    local zone = w.zones[r.zone or ""] or {}
    local visited = State.world.visited[id]
    local owned = State.stats.maps["zone:" .. (r.zone or id)]
    local mode = cfg.mode or "always"
    local show = mode == "always" or (mode == "explore" and visited) or (mode == "item" and owned)
      or (mode == "item+explore" and owned)
    if show then
      local faint = mode == "item+explore" and not visited
      local x, y = ox + m[1] * s, oy + m[2] * s
      gfx.rect_fill(x + 1, y + 1, m[3] * s - 2, m[4] * s - 2, gfx["COLOR_" .. (zone.color or "DARK_BLUE")],
        faint and 0.35 or 1)
      gfx.rect(x + 1, y + 1, m[3] * s - 2, m[4] * s - 2, gfx.COLOR_LIGHT_GRAY, faint and 0.4 or 1)
      if id == State.world.room and util.flash(usagi.elapsed, 3) then
        gfx.rect(x + 3, y + 3, m[3] * s - 6, m[4] * s - 6, gfx.COLOR_PINK)
      end
    end
  end
  Text.draw(I18n.t("map_world", { name = I18n.text(w.name) or "" }), box.x + 4, box.y + 4, gfx.COLOR_WHITE, SMALL)
  gfx.rect(box.x, box.y, box.w, box.h, gfx.COLOR_LIGHT_GRAY)
end

-- Dibujo: el minimapa en la esquina, el mapa completo si está abierto (en
-- un mundo, el mapa del mundo) y el aviso del banco.
function LevelMap.draw(g, lv)
  local cfg = LevelMap.cfg(lv)
  if not cfg.enabled or g.cutscene then return end  -- en una cinemática, sin mapa
  local ts = lv.tilemap.ts
  if g.map_open and State.world then
    draw_world_map(cfg, { x = 16, y = 32, w = usagi.GAME_W - 32, h = usagi.GAME_H - 48 })
  elseif g.map_open then
    local box = { x = 16, y = 32, w = usagi.GAME_W - 32, h = usagi.GAME_H - 48 }
    local grid = Map.grid(lv.tilemap)
    local scale = math.max(2, math.min(8, math.floor(math.min(box.w / grid.w, box.h / grid.h))))
    local opts = { scale = scale, cx = g.map_cx, cy = g.map_cy, marks = marks(g, lv, cfg), bg = 0.95 }
    Map.draw(g.map, cfg, lv.tilemap, box, opts)
    if cfg.marks then
      -- La cruz donde se pone la marca, del color de la próxima.
      local _, to_screen = Map.layout(lv.tilemap, box, opts)
      local x, y = to_screen(g.map_cx, g.map_cy)
      local c = gfx[LevelMap.mark_color()]
      gfx.line(x - 6, y, x - 2, y, c)
      gfx.line(x + 2, y, x + 6, y, c)
      gfx.line(x, y - 6, x, y - 2, c)
      gfx.line(x, y + 2, x, y + 6, c)
      Text.draw(I18n.t("map_help"), box.x + Config.px(4), box.y + Config.px(4),
        gfx.COLOR_WHITE, SMALL)
    else
      Text.draw(I18n.t("map_help_short"), box.x + Config.px(4), box.y + Config.px(4), gfx.COLOR_WHITE, SMALL)
    end
    if cfg.mode ~= "always" and not g.map.has_map and (cfg.mode == "item" or cfg.mode == "item+explore") then
      Text.draw(I18n.t("map_missing"), box.x + Config.px(4), box.y + box.h - Config.px(4) - Text.line_height(SMALL),
        gfx.COLOR_YELLOW, SMALL)
    end
  elseif cfg.minimap == "corner" then
    local p = Group.active(g.players)[1] or g.players[1]
    local px = Config.px
    local box = { x = usagi.GAME_W - px(MINI.w) - px(8), y = px(32), w = px(MINI.w), h = px(MINI.h) }
    Lighting.ui(box.x, box.y, box.w, box.h)   -- la luz no oscurece el minimapa
    Map.draw(g.map, cfg, lv.tilemap, box, { scale = px(MINI.scale), cx = (p.x + p.w / 2) / ts,
      cy = (p.y + p.h / 2) / ts, marks = marks(g, lv, cfg) })
  end
  if g.rest_hint and not g.map_open then
    local y = usagi.GAME_H - Config.px(4) - Text.line_height()
    local w = Text.centered(I18n.t("map_rest"), y, gfx.COLOR_WHITE)
    Lighting.ui((usagi.GAME_W - w) / 2, y, w, Text.line_height())
  end
  if (g.rest_flash or 0) > 0 then
    local y = math.floor(usagi.GAME_H * 0.17)
    local w = Text.centered(I18n.t("map_updated"), y, gfx.COLOR_GREEN)
    Lighting.ui((usagi.GAME_W - w) / 2, y, w, Text.line_height())
  end
end

return LevelMap
