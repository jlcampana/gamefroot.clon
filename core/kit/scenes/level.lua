-- Escena genérica para los niveles hechos con tools/level-editor.py
-- (data/levels/<nombre>.json). El nombre se elige con State.level_name.
--
-- La vista del nivel ("view": {"mode": ...}) decide cómo se juega:
--   side  scroll lateral: gravedad, saltos, plataformas (Player.update_side);
--         la cámara sigue sobre todo en horizontal
--   top   desde arriba: 8 direcciones, suelos pisables y paredes
--         (Player.update_top + Tilemap.move_top); la cámara sigue en X e Y
--   autoscroll  matamarcianos: la cámara avanza sola ("direction", "speed"),
--         los jugadores van dentro de la pantalla (Player.update_autoscroll)
--         y los enemigos entran por oleadas ("waves", core/waves.lua). Se
--         completa al llegar al final sin oleadas ni enemigos pendientes.
--
-- Juegan de 1 a N jugadores (State.stats.players: cada uno con su personaje
-- y su fuente de entrada). La cámara encuadra al grupo y arrastra al que se
-- queda atrás (core/group.lua). Con fuego amigo (data/game.json o el campo
-- "friendly_fire" del nivel), las balas de un jugador hieren a los demás.
--
-- Se completa cuando un jugador toca la meta o, si el nivel no tiene meta,
-- al eliminar a todos los enemigos. Si el nivel tiene "next", se pasa a ese nivel
-- (o, con "world:<mundo>", a ese mundo de salas; con "scene:<escena>", a esa
-- escena, como los créditos del final: core/kit/scenes/credits.lua)
-- conservando vidas y puntos; si no, a la pantalla de resultado.
--
-- Recarga en vivo: el nivel se guarda en una caché del módulo, no en State.
-- Al guardar el JSON desde el editor con el juego abierto (tools/dev.sh),
-- Usagi vuelve a ejecutar los módulos, la caché se vacía y el terreno nuevo
-- aparece sin reiniciar la partida.

local Camera = require("core.camera")
local Debug = require("core.debug")
local Level = require("core.level")
local Shadow = require("core.shadow")
local Controls = require("game.controls")
local Pause = require("core.kit.game.pause")
local Combat = require("core.kit.game.combat")
local Hud = require("core.kit.game.hud")
local Characters = require("core.characters")
local Difficulty = require("core.kit.game.difficulty")
local PlayerStats = require("core.kit.game.player_stats")
local Player = require("core.kit.entities.player")
local Bullet = require("core.kit.entities.bullet")
local Enemies = require("core.kit.entities.enemies")
local Group = require("core.group")
local Config = require("core.config")
local Mechanisms = require("core.mechanisms")
local Triggers = require("core.triggers")
local Reveal = require("core.reveal")
local Actions = require("core.kit.game.actions")
local Physics = require("core.physics")
local LevelMap = require("core.kit.game.level_map")
local WorldPlay = require("core.kit.game.world_play")
local Pickups = require("core.kit.game.pickups")
local Stealth = require("core.stealth")
local CutscenePlay = require("core.kit.game.cutscene_play")
local Lighting = require("core.lighting")
local Waves = require("core.waves")
local Paths = require("core.paths")
local Music = require("core.kit.game.music")
local Text = require("core.text")
local Inventory = require("core.kit.game.inventory")
local Shop = require("core.kit.game.shop")
local LevelTitle = require("core.kit.game.level_title")
local I18n = require("core.i18n")

local M = {}

local cache = {}

-- El nivel, con sus mecanismos y disparadores (data/levels/<nombre>.json:
-- "mechanisms" y "triggers", ver docs/tecnica/disparadores.md). `fresh` = el mapa
-- se acaba de leer: hay que ponerle las celdas según el estado de los
-- mecanismos (recarga en vivo).
local function level_data(name)
  if not cache[name] then
    local lv = Level.load(name)
    lv.mech_defs = lv.data.mechanisms or {}
    lv.mech_by_id = Mechanisms.index(lv.mech_defs)
    lv.trig_defs = lv.data.triggers or {}
    lv.fresh = true
    cache[name] = lv
  end
  return cache[name]
end

-- Objetos del nivel: {"type": "player", "character": <id>, "slot": n} (el
-- inicio de cada jugador; sin "slot", el 1), {"type": "goal"} y, para los
-- enemigos, type = id del personaje. Jugadores y enemigos pueden llevar otro
-- dibujo: "sprite" (data/anims/<sprite>.json). x es el centro e y los pies.
-- El tamaño de la meta sale de data/elements.json; el de los personajes, de
-- su dibujo o de su "size" (Characters.size).
local function goal_size(lv)
  local o = lv.elements.objects and lv.elements.objects.goal or {}
  return o.w or 32, o.h or 32
end

-- Inicio del jugador `slot`: el suyo o, si el nivel no tiene, el del 1
-- desplazado un poco a la derecha (para no aparecer uno encima de otro).
-- En un mundo, una sala puede no tener inicio (se llega por una entrada o
-- un borde): entonces vale la primera entrada, o el centro de la sala.
local function start_object(lv, slot)
  local first = nil
  for _, o in ipairs(Level.objects(lv, "player")) do
    if (o.slot or 1) == slot then return o end
    if not first or (o.slot or 1) < (first.slot or 1) then first = o end
  end
  if not first and WorldPlay.active() then
    local en = (lv.data.entries or {})[1]
    first = en and { x = en.x, y = en.y } or { x = lv.world_w / 2, y = lv.world_h / 2 }
  end
  assert(first, "level " .. lv.name .. " has no player start")
  return { x = first.x + (slot - 1) * 48, y = first.y, character = first.character, sprite = first.sprite }
end

local view_of = Level.view

-- Quiénes juegan: los de la partida en curso (al pasar de nivel), los de la
-- pantalla de unirse (State.members) o uno solo con el personaje del nivel.
local function members(lv)
  if State.stats then
    local list = {}
    for i, p in ipairs(State.stats.players) do
      list[i] = { character = p.character, source = p.source, sprite = p.sprite }
    end
    return list
  end
  ---@type {source: string, character: string?, sprite: string?}[]
  local list = State.members or { { source = "any" } }
  for i, m in ipairs(list) do
    local start = start_object(lv, i)
    if not m.character and start.character then m.sprite = m.sprite or start.sprite end
    m.character = m.character or start.character or WorldPlay.character()
      or Characters.of_type("player")[1]
    assert(m.character, "level " .. lv.name .. ": the player start needs a \"character\"")
  end
  return list
end

function M.init()
  State.pause = nil
  local lv = level_data(State.level_name or "level1")
  local stats = PlayerStats.ensure(members(lv))

  local players = {}
  for slot, m in ipairs(stats.players) do
    local start = start_object(lv, slot)
    local p = Player.new(0, 0, m.character, slot, m.sprite)
    p.x, p.y = start.x - p.w / 2, start.y - p.h
    p.out = m.out
    players[slot] = p
  end

  -- Enemigos (en un mundo, sin los que murieron y no reaparecen).
  local enemies, spawned = {}, {}
  for i, o in ipairs(lv.data.objects or {}) do
    if Enemies.is_enemy(o.type) and not WorldPlay.is_dead(i) then
      local size = Characters.size(Characters.require(o.type), o.sprite)
      -- route / wait: la ruta de patrulla de un centinela (en baldosas).
      local e = Enemies.spawn(o.type, o.x - size.w / 2, o.y - size.h, { ground_y = o.y, view = view_of(lv),
        route = o.route, wait = o.wait, dir = o.dir, tile_size = lv.tilemap.ts, sprite = o.sprite })
      e.obj_index = i
      spawned[i] = o.type
      table.insert(enemies, e)
    end
  end

  WorldPlay.arrive(lv, players)  -- en un mundo: a la entrada o al borde por el que se llega

  local cam_cfg = lv.data.camera or {}
  State.level = {
    name = lv.name,
    players = players,
    enemies = enemies,
    spawned = spawned,
    bullets = {},
    -- Estado de mecanismos y disparadores (Mechanisms.init también deja el
    -- mapa como al principio: puertas cerradas, grupos en su sitio...).
    mech = Mechanisms.init(lv.mech_defs, lv.tilemap),
    trig = Triggers.init(lv.trig_defs),
    reveal = nil,
    alarm = Stealth.new_alarm(),   -- sigilo: alarma del nivel (core/stealth.lua)
    title_t = LevelTitle.start(lv.data),  -- el título del nivel al empezar ("show_title")
    -- "camera": {"mode": "screens", "slide": 0.5} en el nivel = por
    -- pantallas (como Zelda); si no, la cámara sigue al jugador.
    camera = Camera.new({
      mode = cam_cfg.mode == "screens" and "screens" or view_of(lv), view = view_of(lv),
      world_w = lv.world_w, world_h = lv.world_h,
      follow_y = lv.world_h > usagi.GAME_H, slide_time = cam_cfg.slide,
      scroll_dir = (lv.data.view or {}).direction, scroll_speed = (lv.data.view or {}).speed,
    }),
    waves = Waves.init(),
    inventory = Config.inventory(lv.data),   -- objeto equipado (core/kit/game/inventory.lua)
  }
  LevelMap.init(State.level, lv)
  WorldPlay.restore_room(State.level, lv)  -- en un mundo: lo que recuerda de esta sala
  Music.for_level(lv.data)  -- su "music" (sin el campo, sigue la que sonaba)
  if lv.data.on_start then CutscenePlay.start(State.level, lv.data.on_start) end
  lv.fresh = false
  Camera.snap(State.level.camera, Group.box(players) or players[1])
end

function M.close()
  State.level = nil
  Lighting.off()
end

-- ¿Nivel completado? Con meta, cuando un jugador la toca; sin meta, sin
-- enemigos vivos (salvo en un mundo de salas).
local function completed(lv, g)
  local goals = Level.objects(lv, "goal")
  if #goals == 0 and view_of(lv) == "autoscroll" then
    -- Matamarcianos: al final del recorrido, sin oleadas ni enemigos.
    return Camera.scroll_done(g.camera) and Waves.all_done(lv.data.waves, g.waves) and #g.enemies == 0
  end
  if #goals == 0 then
    -- En un mundo, una sala solo se completa con su meta (sin enemigos no
    -- se acaba: se sale por sus salidas).
    return not WorldPlay.active() and #g.enemies == 0
  end
  local w, h = goal_size(lv)
  for _, goal in ipairs(goals) do
    local box = { x = goal.x - w / 2, y = goal.y - h, w = w, h = h }
    for _, p in ipairs(g.players) do
      if not p.out and util.rect_overlap(p, box) then
        return true
      end
    end
  end
  return false
end

-- Vuelve a poner a un jugador que se ha caído: encima de otro jugador que
-- esté en el suelo o, si no hay ninguno, en su inicio.
local function respawn(lv, g, p)
  if view_of(lv) == "autoscroll" then
    -- En la parte de atrás de la pantalla, en el centro.
    local x, y = Paths.to_screen(g.camera.scroll_dir, 0.85, 0.5, usagi.GAME_W, usagi.GAME_H)
    Player.respawn(p, g.camera.x + x - p.w / 2, g.camera.y + y - p.h / 2)
    Camera.keep_inside(g.camera, p)
    return
  end
  for _, other in ipairs(g.players) do
    if other ~= p and not other.out and other.on_ground then
      Player.respawn(p, other.x + other.w / 2 - p.w / 2, other.y + other.h - p.h)
      return
    end
  end
  -- El último punto de control que ha tocado alguien (un punto de guardado
  -- en un nivel suelto: game/pickups.lua) o, si no, el inicio del nivel.
  local start = g.checkpoint or start_object(lv, p.slot)
  Player.respawn(p, start.x - p.w / 2, start.y - p.h)
end

-- Un enemigo de una oleada: entra por el primer punto de su trayectoria.
local function spawn_wave_enemy(g, d, n)
  if not Enemies.is_enemy(d.enemy or "") then
    print("AVISO: oleada con un enemigo que no existe: " .. tostring(d.enemy))
    return
  end
  local cam = g.camera
  local lane = (d.lane or 0.5) + (n - 1) * (d.lane_step or 0)
  local first = Paths.points(d.path or "straight", cam.scroll_dir, usagi.GAME_W, usagi.GAME_H, lane)[1]
  local size = Characters.size(Characters.require(d.enemy), d.sprite)
  table.insert(g.enemies, Enemies.spawn(d.enemy, cam.x + first.x - size.w / 2, cam.y + first.y - size.h / 2,
    { view = "autoscroll", path = d.path, lane = lane, after = d.after, from_wave = true, sprite = d.sprite }))
end

local function game_over()
  -- En un mundo con partida guardada, se vuelve al último punto de guardado.
  if WorldPlay.respawn_at_save(function() M.close(); M.init() end) then return end
  State.result = "game_over"
  SwitchScene("game_over")
end

function M.update(dt)
  -- El menú de pausa propio (si el de Usagi está desactivado: game/pause.lua).
  if Pause.update() then return end
  local g = State.level
  local lv = level_data(g.name)
  local view = view_of(lv)
  if lv.fresh then
    Mechanisms.sync(lv.mech_defs, g.mech, lv.tilemap)
    lv.fresh = false
  end

  -- El título espera a que acabe la cinemática del principio ("on_start").
  if not g.cutscene then LevelTitle.update(g, dt) end

  -- Entre dos salas de un mundo, el juego se para.
  if WorldPlay.update(dt, function() M.close(); M.init() end, function() WorldPlay.remember(g, lv) end) then
    return
  end

  -- Cámara por pantallas: mientras se desliza a la siguiente, el juego se
  -- para (como en Zelda).
  if Camera.sliding(g.camera) then
    Camera.follow(g.camera, Group.box(g.players) or g.players[1], dt)
    return
  end

  -- La intención de cada jugador, una vez por fotograma.
  local intents = {}
  for _, p in ipairs(g.players) do
    if not p.out then intents[p.slot] = Controls.read(State.stats.players[p.slot].source) end
  end

  -- Una cinemática para el juego mientras dura (saltar o disparar avanzan).
  if CutscenePlay.update(g, intents, dt) then return end

  PlayerStats.update(State.stats, dt)   -- el tiempo del multiplicador de puntos

  -- Bombas (matamarcianos): el botón del mapa, que aquí no se usa.
  if view == "autoscroll" then
    for _, p in ipairs(g.players) do
      local it = intents[p.slot]
      local ps = State.stats.players[p.slot]
      if it and it.map_pressed and not p.out and ps.bombs > 0 then
        ps.bombs = ps.bombs - 1
        M.bomb(g, p)
      end
    end
  end

  -- Inventario: en la vista desde arriba (no se salta), saltar pulsado
  -- cambia el objeto equipado; mantenido, lo usa.
  if g.inventory and view == "top" then
    g.use_hold = g.use_hold or {}
    for slot, it in pairs(intents) do
      g.use_hold[slot] = g.use_hold[slot] or { t = 0, used = false }
      Inventory.press(g.use_hold[slot], it, dt, slot)
    end
  end

  -- El mapa completo (BTN3) pausa el juego mientras está abierto.
  if LevelMap.update_open(g, lv, intents, dt) then return end

  -- La tienda de un vendedor también para el juego mientras está abierta.
  if Shop.update(g, lv, intents) then return end

  -- "Mira lo que ha pasado" (acción reveal): con pan o cut el juego se
  -- para mientras la cámara enseña el sitio; con la flecha, sigue.
  if g.reveal then
    local pauses = Reveal.pauses(g.reveal)
    if not Reveal.update(g.reveal, g.camera, dt) then
      g.reveal = nil
    elseif pauses then
      return
    end
  end
  local ctx = { players = g.players, level = lv.physics, mode = view, difficulty = Difficulty.current(),
                friendly_fire = Config.friendly_fire(lv.data), cam = g.camera, bullets = g.bullets }

  -- Autoscroll: la cámara avanza primero y se lleva a los jugadores con ella.
  if view == "autoscroll" then
    local ox, oy = g.camera.x, g.camera.y
    Camera.follow(g.camera, Group.box(g.players), dt)
    for _, p in ipairs(g.players) do
      p.x, p.y = p.x + g.camera.x - ox, p.y + g.camera.y - oy
    end
  end

  -- Mecanismos primero (animaciones, ciclos, botones y SÓLIDOS QUE SE
  -- MUEVEN): luego cada personaje viaja con el sólido que tiene debajo
  -- (Physics.carry) y después se mueve él.
  local active = Group.active(g.players)
  local pressed = {}
  for _, id in ipairs(Mechanisms.update(lv.mech_defs, g.mech, lv.tilemap, dt,
                                        { players = active, enemies = g.enemies, bullets = g.bullets })) do
    pressed[id] = true
  end
  lv.physics.solids = Mechanisms.solids(lv.mech_defs, g.mech, lv.tilemap.ts)
  -- ...y los que empujan (una plataforma con "push", un bloque que cae)
  -- apartan a quien se les pone delante; contra una pared, lo aplastan.
  for _, list in ipairs({ active, g.enemies }) do
    for _, b in ipairs(list) do
      Physics.carry(b, lv.physics.solids)
      if Physics.push(b, lv.physics.solids, lv.physics) then
        if b.slot then
          b.crushed = true       -- un jugador: pierde una vida y reaparece (más abajo)
        else
          b.alive = false        -- un enemigo: aplastado (no da puntos)
        end
      end
    end
  end

  local stealth = lv.data.stealth or {}
  local noises = {}
  for _, p in ipairs(g.players) do
    if not p.out then
      local intent = intents[p.slot]
      if view == "autoscroll" then
        Player.update_autoscroll(p, intent, lv.physics, g.camera, dt, g.bullets)
        -- El borde de la pantalla lo ha empujado contra una pared: aplastado.
        if Player.crushed(p, lv.physics) then p.fell = true end
      elseif view == "top" then
        Player.update_top(p, intent, lv.physics, dt, g.bullets)
      else
        Player.update_side(p, intent, lv.physics, dt, g.bullets)
      end
      -- Sigilo: quieto en la hierba alta no se le ve; disparar hace ruido.
      p.hidden = Stealth.hidden(lv.tilemap, p)
      if p.did.shot then
        table.insert(noises, { x = p.x + p.w / 2, y = p.y + p.h / 2, r = stealth.shot_noise or 260 })
      end
    end
  end
  ctx.alarm, ctx.noises = g.alarm, noises
  Enemies.update_all(g.enemies, ctx, dt)
  if view == "autoscroll" then
    Waves.update(lv.data.waves, g.waves, g.camera.travel, dt, function(d, n) spawn_wave_enemy(g, d, n) end)
  end
  Stealth.update_alarm(g.alarm, stealth, dt)
  -- Música de la alarma ("stealth": {"alert_music": ...}): suena en alerta
  -- y evasión; al volver a la calma, vuelve la del nivel.
  if stealth.alert_music then
    local alarmed = g.alarm.phase ~= "normal"
    if alarmed and not g.alarm_music then
      Music.play(stealth.alert_music)
    elseif not alarmed and g.alarm_music then
      Music.back_to_level()
    end
    g.alarm_music = alarmed
  end
  Combat.update_bullets(g, lv.physics, dt)
  LevelMap.update(g, lv, dt)
  Pickups.update(g, lv, intents, dt)

  -- En un mundo: ¿sale alguien por una salida? (Antes de mirar caídas: una
  -- salida por abajo no es caerse.)
  if WorldPlay.check_exits(g, lv, intents) then return end

  -- Disparadores (con los botones pulsados en este fotograma).
  Triggers.update(lv.trig_defs, g.trig, dt,
    { players = active, enemies = g.enemies, pressed = pressed, ts = lv.tilemap.ts,
      alarm = g.alarm.phase, has = WorldPlay.has, travel = g.camera.travel },
    function(a) Actions.run(g, lv, a) end)
  if g.reveal and Reveal.pauses(g.reveal) then return end

  if Combat.resolve(g, State.stats, ctx) then
    return game_over()
  end

  -- Pinchos y demás zonas que hacen daño.
  for _, hz in ipairs(Mechanisms.hazards(lv.mech_defs, g.mech, lv.tilemap.ts)) do
    for _, p in ipairs(active) do
      if not p.out and util.rect_overlap(p, hz) and Combat.hurt_player(p, 1, State.stats) then
        return game_over()
      end
    end
  end

  -- Caerse por un agujero o quedar aplastado: pierde una vida y vuelve a aparecer.
  for _, p in ipairs(g.players) do
    if (p.fell or p.crushed) and not p.out then
      p.fell, p.crushed = false, false
      local hurt = Player.hurt(p)
      if hurt then PlayerStats.on_hurt(State.stats, p.slot) end
      if hurt and PlayerStats.lose_life(State.stats, p.slot) then
        p.out = true
        if PlayerStats.game_over(State.stats) then return game_over() end
      else
        respawn(lv, g, p)
        if #Group.active(g.players) == 1 and view ~= "autoscroll" then Camera.snap(g.camera, p) end
      end
    end
  end

  -- La cámara encuadra al grupo y nadie se queda fuera de la pantalla.
  local target = view ~= "autoscroll" and Group.box(g.players)
  if target then
    Camera.follow(g.camera, target, dt)
    -- Con cámara por pantallas, cada uno puede cruzar a otra pantalla (la
    -- cámara sigue al centro del grupo); si no, nadie se queda fuera.
    if #g.players > 1 and g.camera.mode ~= "screens" then
      Group.keep_on_screen(g.players, g.camera, usagi.GAME_W, usagi.GAME_H)
    end
  end

  -- Jefes: su cinemática de "intro" y de "defeat".
  CutscenePlay.check_characters(g)

  if completed(lv, g) then
    -- Antes de terminar, la cinemática de final del nivel (una vez).
    if lv.data.on_finish and not g.finish_played then
      g.finish_played = true
      CutscenePlay.start(g, lv.data.on_finish)
      if g.cutscene then return end
    end
    -- "next": otro nivel ("bosque"), un mundo de salas ("world:cuevas") o
    -- una escena ("scene:credits", los créditos del final), conservando
    -- vidas y puntos (State.stats sigue).
    local next_level = lv.data.next
    if next_level then
      local world = next_level:match("^world:(.+)$")
      local scene = next_level:match("^scene:(.+)$")
      if scene then
        State.world = nil
        SwitchScene(scene)
        return
      elseif world then
        WorldPlay.start(world)
      else
        State.world = nil            -- de un mundo a un nivel suelto
        State.level_name = next_level
      end
      SwitchScene("level")
    else
      State.result = "clear"
      SwitchScene("game_over")
    end
  end
end

-- Una bomba del jugador p: borra las balas enemigas de la pantalla, hace
-- daño (stat "bomb_damage" de su personaje) a los enemigos que se ven y le
-- da un momento de invulnerabilidad.
function M.bomb(g, p)
  local cam = g.camera
  for _, b in ipairs(g.bullets) do
    if b.from == "enemy" and Camera.is_visible(cam, { x = b.x - b.r, y = b.y - b.r, w = b.r * 2, h = b.r * 2 }) then
      b.alive = false
    end
  end
  local damage = Characters.stat(Characters.require(p.kind), "bomb_damage", 10)
  local ctx = { players = g.players, cam = cam }
  for _, e in ipairs(g.enemies) do
    if e.alive and Camera.is_visible(cam, e) and Enemies.hit(e, damage, ctx) then
      Combat.killed(g, State.stats, e, p.slot)
    end
  end
  p.invuln = math.max(p.invuln, 2)
  effect.flash(0.3, gfx.COLOR_WHITE)
  effect.screen_shake(0.5, 6)
  sfx.play("bomb")
end

-- Iluminación del nivel (core/lighting.lua): el shader se aplica a la imagen
-- entera al final; el interfaz (marcador, minimapa, avisos...) no se
-- oscurece: cada parte apunta su zona con Lighting.ui. Sin iluminación, en
-- una cinemática o con el mapa grande abierto, sin shader.
function M.apply_lighting(g, lv, cam)
  local cfg = lv.data.lighting
  if not (cfg and cfg.enabled ~= false) or not Debug.show("lighting") or g.cutscene or g.map_open then
    Lighting.off()
    return
  end
  local bodies = {}
  for _, p in ipairs(Group.active(g.players)) do table.insert(bodies, p) end
  for _, e in ipairs(g.enemies) do table.insert(bodies, e) end
  local lights = Lighting.collect(cfg, bodies, cam, usagi.elapsed, usagi.GAME_W, usagi.GAME_H, g.lights_off)
  Lighting.apply(cfg, lights, nil, g.ambient_override)
end

-- Para el modo debug: zonas de los disparadores y cajas de los mecanismos,
-- con su nombre y su estado.
function M.debug_zones(lv, g)
  local ts = lv.tilemap.ts
  local zones = {}
  for _, d in ipairs(lv.trig_defs) do
    local r = Triggers.zone_rect(d, ts)
    if r then
      local state = g.trig.fired[d.id] and "saltó" or (g.trig.enabled[d.id] and "activo" or "apagado")
      table.insert(zones, { x = r.x, y = r.y, w = r.w, h = r.h, label = d.id .. " " .. state, kind = "trigger",
                            done = g.trig.fired[d.id] == true })
    end
  end
  for _, d in ipairs(lv.mech_defs) do
    local r = Mechanisms.bounds(d, ts)
    table.insert(zones, { x = r.x, y = r.y, w = r.w, h = r.h, label = d.id .. " " .. g.mech[d.id].state,
                          kind = "mechanism" })
  end
  return zones
end

-- Una sala sin personajes (fondo, baldosas, mecanismos y objetos) con una
-- cámara; ox, oy = dónde empieza su pantalla (desplazamiento entre salas).
local function draw_room(name, cam, ox, oy)
  local lv = level_data(name)
  gfx.rect_fill(ox, oy, usagi.GAME_W, usagi.GAME_H, lv.background)
  Level.draw_decor(lv, cam, false)
  Level.draw_tiles(lv, cam)
  Level.draw_objects(lv, cam)
  Level.draw_decor(lv, cam, true)
end

function M.draw()
  local g = State.level
  local lv = level_data(g.name)
  local cam = g.camera
  local active = Group.active(g.players)
  if WorldPlay.draw_transition(g, draw_room) then return end

  -- Las capas se pueden ocultar desde el menú de debug (F2).
  if Debug.show("background") then
    Level.draw_background(lv, cam)
  else
    gfx.clear(lv.background)
  end
  if Debug.show("decor") then
    Level.draw_decor(lv, cam, false)
  end
  if Debug.show("tiles") then
    Level.draw_tiles(lv, cam)
    Mechanisms.draw(lv.mech_defs, g.mech, cam, lv.tilemap.ts)
    Level.draw_objects(lv, cam, g.taken)
  end
  -- Sombras: debajo de todos los personajes.
  if Debug.show("shadows") then
    local view = view_of(lv)
    Shadow.draw_all(g.enemies, view, lv.physics, cam)
    Shadow.draw_all(active, view, lv.physics, cam)
  end
  Pickups.draw_drops(g, lv, cam)
  Enemies.draw_all(g.enemies, cam)
  for _, b in ipairs(g.bullets) do
    Bullet.draw(b, cam)
  end
  for _, p in ipairs(active) do
    Player.draw(p, cam)
  end
  if Debug.show("decor") then
    Level.draw_decor(lv, cam, true)
  end
  Reveal.draw(g.reveal, cam, usagi.GAME_W, usagi.GAME_H)
  Hud.draw(State.stats)
  Inventory.draw(lv.elements)
  -- Sigilo: la fase de la alarma y lo que le queda.
  if g.alarm.phase ~= "normal" then
    local alert = g.alarm.phase == "alert"
    local text = string.format("%s %.1f", I18n.t(alert and "alarm_alert" or "alarm_evasion"), Stealth.remaining(g.alarm, lv.data.stealth))
    local w, h = Text.measure(text)
    local px = Config.px
    local y = Hud.height() + px(4)
    gfx.rect_fill((usagi.GAME_W - w) / 2 - px(6), y, w + px(12), h + px(6), gfx.COLOR_BLACK, 0.7)
    Lighting.ui((usagi.GAME_W - w) / 2 - px(6), y, w + px(12), h + px(6))
    Text.centered(text, y + px(3), alert and gfx.COLOR_RED or gfx.COLOR_YELLOW)
  end
  LevelMap.draw(g, lv)
  Pickups.draw(g)
  Shop.draw(g, lv)
  if not g.cutscene then LevelTitle.draw(g, lv.data) end
  CutscenePlay.draw(g)
  WorldPlay.draw_overlay()
  Pause.draw()
  M.apply_lighting(g, lv, cam)
  if State.debug then
    Debug.draw(cam, { players = active, enemies = g.enemies, bullets = g.bullets,
                      tilemap = lv.tilemap, vision = Enemies.vision_shapes(g.enemies, g.players),
                      zones = M.debug_zones(lv, g),
                      info = { "nivel " .. lv.name } })
  end
end

return M
