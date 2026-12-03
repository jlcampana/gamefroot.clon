-- Varios jugadores a la vez: utilidades para el GRUPO de jugadores de una
-- escena. Los jugadores son tablas planas con x, y, w, h y, opcionales,
-- slot (1..N), facing y out (true = se ha quedado sin vidas: ya no juega).

local Group = {}

-- Jugadores que siguen jugando.
function Group.active(players)
  local out = {}
  for _, p in ipairs(players) do
    if not p.out then table.insert(out, p) end
  end
  return out
end

-- El jugador activo más cercano al punto (x, y), o nil si no queda ninguno.
-- Lo usan los enemigos: cada uno va a por el que tiene más cerca.
function Group.nearest(players, x, y)
  local best, best_d = nil, math.huge
  for _, p in ipairs(players) do
    if not p.out then
      local dx, dy = p.x + p.w / 2 - x, p.y + p.h / 2 - y
      local d = dx * dx + dy * dy
      if d < best_d then best, best_d = p, d end
    end
  end
  return best
end

-- Caja que encuadra a todos los activos: el "objetivo" de la cámara. Con
-- un solo jugador es su caja, con su facing (la cámara mira por delante).
function Group.box(players)
  local list = Group.active(players)
  if #list == 0 then return nil end
  if #list == 1 then return list[1] end
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, p in ipairs(list) do
    x0, y0 = math.min(x0, p.x), math.min(y0, p.y)
    x1, y1 = math.max(x1, p.x + p.w), math.max(y1, p.y + p.h)
  end
  return { x = x0, y = y0, w = x1 - x0, h = y1 - y0, facing = 0 }
end

-- Mantiene a los jugadores dentro de la pantalla (cámara cam): el que se
-- queda atrás es "arrastrado" por el borde, como en New Super Mario Bros.
-- En "side" solo en horizontal (en vertical se puede caer por un agujero).
function Group.keep_on_screen(players, cam, screen_w, screen_h)
  for _, p in ipairs(players) do
    if not p.out then
      p.x = util.clamp(p.x, cam.x, cam.x + screen_w - p.w)
      if cam.view == "top" or cam.view == "autoscroll" then
        p.y = util.clamp(p.y, cam.y, cam.y + screen_h - p.h)
      end
    end
  end
end

-- ¿Puede una bala de `owner` (slot de un jugador, o nil si es de un enemigo)
-- herir al jugador `target_slot`? Nunca a quien la disparó; a los demás,
-- solo con fuego amigo.
function Group.can_hurt(owner, target_slot, friendly_fire)
  if owner == nil then return true end
  if owner == target_slot then return false end
  return friendly_fire == true
end

return Group
