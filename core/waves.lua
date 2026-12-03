-- Oleadas (matamarcianos): "cuando la cámara haya avanzado `at` px, entran
-- `count` enemigos de tal tipo, uno cada `interval` s, por tal trayectoria".
-- Ver docs/tecnica/autoscroll.md.
--
-- En el nivel ("waves", las pone el editor de niveles):
--   { "at": 300, "enemy": "avispa", "count": 5, "interval": 0.3,
--     "path": "sine" | [[x, y], ...], "lane": 0.3, "after": "leave" }
--   at        px recorridos por la cámara (cam.travel)
--   path      trayectoria (core/paths.lua); lane = por dónde entra (0..1)
--   after     al acabar la trayectoria: "leave" (sigue recto y se va),
--             "dive" (se lanza hacia el jugador) o "stay" (se queda)
--
-- Estado (solo datos, en State): { started = {[i] = true}, queue = {{at, wave, n}} }.
-- spawn(def, n) lo da la escena: crea el enemigo n (1..count) de la oleada.

local Waves = {}

function Waves.init()
  return { time = 0, started = {}, queue = {} }
end

function Waves.update(defs, st, travel, dt, spawn)
  st.time = st.time + dt
  for i, d in ipairs(defs or {}) do
    if not st.started[i] and travel >= (d.at or 0) then
      st.started[i] = true
      for n = 1, math.max(1, d.count or 1) do
        table.insert(st.queue, { at = st.time + (n - 1) * (d.interval or 0.3), wave = i, n = n })
      end
    end
  end
  local i = 1
  while i <= #st.queue do
    local q = st.queue[i]
    if q.at <= st.time then
      table.remove(st.queue, i)
      spawn(defs[q.wave], q.n)
    else
      i = i + 1
    end
  end
end

-- ¿Han salido ya todas las oleadas?
function Waves.all_done(defs, st)
  for i = 1, #(defs or {}) do
    if not st.started[i] then return false end
  end
  return #st.queue == 0
end

return Waves
