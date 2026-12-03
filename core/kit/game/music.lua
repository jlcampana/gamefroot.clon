-- (core/kit: código de juego compartido por los juegos; ver docs/tecnica/kit.md.)
-- La música del juego: qué pista suena y cuál toca. Usagi solo reproduce una
-- pista a la vez (music.loop / music.play / music.stop); este módulo
-- recuerda cuál es para no volver a empezarla si ya está sonando (al pasar
-- de un nivel a otro o de una sala a otra con la misma música) y para volver
-- a la del nivel cuando acaba una cinemática que la había cambiado.
--
-- Las pistas son los archivos de src/music/ sin extensión (tools/pack-music.py
-- los deja ahí). Ver docs/tecnica/musica-del-juego.md.
--
--   "music" en el nivel:      "tema" = esa pista; "none" = silencio; sin el
--                             campo, sigue la que sonaba
--   "info": {"music": ...}    en data/game.json: la de la pantalla de título
--
-- Estado (solo datos): State.music = { current = pista o nil, level = la del
-- nivel o nil }.

local I18n = require("core.i18n")

local Music = {}

local function st()
  State.music = State.music or {}
  return State.music
end

-- Lo que suena ahora (nil = nada).
function Music.current()
  return st().current
end

-- Pon una pista. Si ya suena, no vuelve a empezar (salvo restart). nil o
-- "none" = silencio. loop: por defecto true.
function Music.play(track, loop, restart)
  local s = st()
  if track == "none" or track == "" then track = nil end
  if track == s.current and not restart then return end
  s.current = track
  if not track then
    music.stop()
  elseif loop == false then
    music.play(I18n.asset("music", track))     -- con versión por idioma, esa
  else
    music.loop(I18n.asset("music", track))
  end
end

-- La música de un nivel (su campo "music"): sin el campo, sigue la que haya.
function Music.for_level(level_data)
  local track = level_data and level_data.music
  if track == nil then
    st().level = st().current
    return
  end
  if track == "none" then track = nil end
  st().level = track
  Music.play(track)
end

-- Cambia la música del nivel (la acción "music" de un disparador: la del
-- jefe sigue sonando después de una cinemática).
function Music.set_level(track)
  if track == "none" or track == "" then track = nil end
  st().level = track
  Music.play(track)
end

-- Al acabar una cinemática: vuelve la del nivel (si la cinemática la cambió).
function Music.back_to_level()
  Music.play(st().level)
end

return Music
