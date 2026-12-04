-- Pantalla de título: lista de niveles (arriba/abajo), dificultad
-- (izquierda/derecha) y empezar (BTN1). Los niveles (también las demos) son
-- los del editor: data/levels/index.json, con el nombre que tienen dentro.
-- Con "start" en data/game.json ("info"), primero "Nueva partida"; con
-- "level_select": false, sin la lista (salvo con el debug); con "logo", una
-- imagen en vez del título escrito (core/config.lua).

local Difficulty = require("core.kit.game.difficulty")
local Level = require("core.level")
local Config = require("core.config")
local Music = require("core.kit.game.music")
local Text = require("core.text")
local World = require("core.world")
local WorldPlay = require("core.kit.game.world_play")
local Cutscene = require("core.cutscene")
local CutscenePlay = require("core.kit.game.cutscene_play")
local I18n = require("core.i18n")
local Join = require("core.kit.scenes.join")

local M = {}


-- Nombre para mostrar de cada nivel ("name" de su JSON). Caché del módulo:
-- se vacía al guardar un nivel con el juego abierto.
local labels = {}

local function label_of(name)
  if labels[name] == nil then
    local ok, data = pcall(usagi.read_json, "levels/" .. name .. ".json")
    -- Las salas de un mundo sin inicio del jugador no se juegan sueltas.
    local playable = false
    for _, o in ipairs(ok and data.objects or {}) do
      if o.type == "player" then playable = true end
    end
    labels[name] = playable and (data.name or name) or false
  end
  return labels[name] and I18n.text(labels[name])
end

-- Entradas del menú: { label, scene, level | world, continue }.
local function entries()
  local info = Config.game().info
  local list = {}
  if info.start then
    local world = info.start:match("^world:(.+)$")
    table.insert(list, { label = I18n.t("new_game"), scene = "level", world = world, level = not world and info.start or nil,
                         new_game = true })
  end
  local all = info.level_select ~= false or State.debug
  for _, name in ipairs(World.list()) do
    local ok, w = pcall(World.load, name)
    local title = I18n.text(ok and w.name or name)
    if WorldPlay.saved(name) then
      table.insert(list, { label = I18n.t("continue", { name = title }), scene = "level", world = name, continue = true })
    end
    if all then table.insert(list, { label = I18n.t("world", { name = title }), scene = "level", world = name }) end
  end
  if all then
    for _, name in ipairs(Level.list()) do
      if label_of(name) then
        table.insert(list, { label = label_of(name), scene = "level", level = name })
      end
    end
  end
  -- Con más de un idioma, el último: "Idioma: < Español >" (izquierda y
  -- derecha lo cambian).
  if #I18n.config().available > 1 then
    table.insert(list, { label = I18n.t("language", { name = I18n.name(I18n.lang()) }), language = true })
  end
  return list
end

function M.init()
  State.menu_index = State.menu_index or 1
  Music.play(Config.game().info.music)  -- la del título (data/game.json); sin ella, silencio
end

local function start(entry)
  -- La dificultad elegida se recuerda para la próxima vez.
  State.save.difficulty = State.difficulty
  usagi.save(State.save)

  State.stats = nil -- partida nueva: la escena la crea con su personaje (PlayerStats.ensure)
  State.members = nil
  State.result = nil
  State.world = nil
  State.new_game = entry.new_game == true  -- para desbloquear al pasarse el juego (unlocks.lua)
  State.level_name = entry.level
  if entry.continue then
    WorldPlay.continue(entry.world)
  elseif entry.world then
    WorldPlay.start(entry.world)
  end
  -- Con varios jugadores posibles o personajes para elegir, antes la
  -- pantalla "¿Quién juega?" / "Elige personaje".
  if Join.needed(State.level_name) then
    SwitchScene("join")
  else
    SwitchScene(entry.scene)
  end
end

function M.update(_dt)
  local list = entries()
  if input.pressed(input.UP) then
    State.menu_index = util.wrap(State.menu_index - 1, 1, #list + 1)
  elseif input.pressed(input.DOWN) then
    State.menu_index = util.wrap(State.menu_index + 1, 1, #list + 1)
  end
  State.menu_index = util.clamp(State.menu_index, 1, #list)

  -- Izquierda y derecha: el idioma, si está elegido; si no, la dificultad.
  local dir = input.pressed(input.LEFT) and -1 or (input.pressed(input.RIGHT) and 1 or 0)
  if dir ~= 0 and list[State.menu_index].language then
    I18n.step(dir)
  elseif dir ~= 0 then
    State.difficulty = Difficulty.step(State.difficulty, dir)
  end

  if input.pressed(input.BTN1) and not list[State.menu_index].language then
    start(list[State.menu_index])
  end
end

function M.draw()
  -- Las líneas se colocan una debajo de otra según lo que mida la fuente
  -- (core/text.lua): vale cualquier fuente y cualquier tamaño de pantalla.
  local col, skip, pos = Text.column(math.floor(usagi.GAME_H * 0.08))
  -- El logotipo (una imagen) o el título en letras grandes; si no cabe a lo
  -- ancho, en varias líneas.
  local info = Config.game().info
  local logo = info.logo and Cutscene.image(CutscenePlay.images(), info.logo)
  if logo then
    local _, h = Cutscene.draw_image(CutscenePlay.images(), info.logo, (usagi.GAME_W - logo[3]) // 2, pos(), 1)
    skip(h / Config.px(1) + 6)   -- skip va en px a escala 1
  else
    local big = { size = "title" }
    local lines = Text.wrap(I18n.text(info.title), usagi.GAME_W - Config.px(24), big)
    for i, line in ipairs(lines) do
      col(line, gfx.COLOR_PINK, big, i == #lines and 6 or 0)
    end
  end
  col(I18n.t("best", { n = State.save.best }), gfx.COLOR_LIGHT_GRAY, nil, 12)

  -- La lista: si no cabe, solo las entradas alrededor de la elegida (con
  -- "..." arriba o abajo si hay más). Debajo tienen que caber la
  -- dificultad, "empezar" y los créditos.
  local list = entries()
  local px = Config.px
  local lh, small_lh = Text.line_height() + px(4), Text.line_height({ size = "small" })
  local below = px(10) + lh + px(14) + lh + small_lh + px(6)
  local rows = math.max(3, math.floor((usagi.GAME_H - pos() - below) / lh))
  local first, last = 1, #list
  if #list > rows then
    first = util.clamp(State.menu_index - (rows - 2) // 2, 1, #list - rows + 3)
    last = first + rows - 3
    first, last = math.max(1, first), math.min(#list, last)
  end
  if #list > rows then col(first > 1 and "..." or nil, gfx.COLOR_DARK_GRAY, nil, 0) end
  for i = first, last do
    local e = list[i]
    local selected = i == State.menu_index
    local text = selected and ("> " .. e.label .. " <") or e.label
    col(text, selected and gfx.COLOR_WHITE or gfx.COLOR_LIGHT_GRAY)
  end
  if #list > rows then col(last < #list and "..." or nil, gfx.COLOR_DARK_GRAY, nil, 0) end

  skip(10)
  col(I18n.t("difficulty", { name = I18n.t("diff_" .. (State.difficulty or "normal")) }), gfx.COLOR_YELLOW, nil, 14)

  local btn = input.mapping_for(input.BTN1) or "?"
  col(util.flash(usagi.elapsed, 2) and I18n.t("press_start", { btn = btn }) or nil, gfx.COLOR_PEACH)

  -- Créditos (data/game.json, "info": {"credits": ...}): p. ej. el autor de
  -- una fuente con licencia CC BY.
  local credits = I18n.text(Config.game().info.credits)
  if credits then
    local small = { size = "small" }
    Text.centered(credits, usagi.GAME_H - Config.px(6) - Text.line_height(small), gfx.COLOR_DARK_GRAY, small)
  end
end

return M
