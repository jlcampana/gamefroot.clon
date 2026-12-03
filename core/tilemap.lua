-- Mapa de baldosas (tiles) de un nivel hecho con tools/level-editor.py:
-- consultas de colisión, movimiento con física sobre el mapa y dibujo.
-- Ver docs/tecnica/niveles.md.
--
-- Cada celda ocupada es una tabla:
--   { id = "grass", kind = "solid" | "slope" | "oneway" | "floor", h0, h1, key }
--   kind  solid  bloquea por todos los lados (terreno lleno, bloques); en
--                la vista desde arriba, son las paredes
--         slope  pendiente: el suelo es una recta de altura h0 (borde
--                izquierdo) a h1 (borde derecho), en píxeles desde abajo
--         oneway plataforma: solo frena desde arriba
--         floor  suelo pisable de la vista desde arriba: solo se dibuja,
--                no choca con nada
--   key   la baldosa que se dibuja (clave de elements.json "tiles")
--
-- Coordenadas: tx, ty son columna y fila (desde 0); en píxeles, la celda
-- (tx, ty) ocupa [tx*ts, (tx+1)*ts) x [ty*ts, (ty+1)*ts).

local Camera = require("core.camera")

local Tilemap = {}

-- Pendientes: altura (fracción de baldosa) a la izquierda y a la derecha.
-- Debe coincidir con SLOPES en tools/spritelib.py.
Tilemap.SLOPES = {
  slope_r = { 0, 1 },
  slope_l = { 1, 0 },
  slope_r_low = { 0, 0.5 },
  slope_r_high = { 0.5, 1 },
  slope_l_high = { 1, 0.5 },
  slope_l_low = { 0.5, 0 },
}

-- Celda a partir de una baldosa del nivel ({t = "grass", s = "slope_r"}),
-- o nil si su elemento no existe.
local function make_cell(t, elements, ts)
  local cell = { id = t.t }
  if (elements.terrains or {})[t.t] then
    if t.s and Tilemap.SLOPES[t.s] then
      local s = Tilemap.SLOPES[t.s]
      cell.kind = "slope"
      cell.h0, cell.h1 = s[1] * ts, s[2] * ts
      cell.key = t.t .. ":" .. t.s
    else
      cell.kind = "solid"
      cell.terrain = true
    end
  elseif (elements.platforms or {})[t.t] then
    cell.kind = "oneway"
    cell.key = t.t
  elseif (elements.blocks or {})[t.t] then
    cell.kind = "solid"
    cell.key = t.t
  elseif elements.floors and elements.floors[t.t] then
    cell.kind = "floor"
    cell.key = t.t
    cell.hide = elements.floors[t.t].hide == true  -- hierba alta: esconde (core/stealth.lua)
  end
  return cell.kind and cell or nil
end

-- Autotiling del terreno: "top" (con la capa de hierba) si encima no hay
-- terreno; "fill" si sí lo hay. Así el editor solo pinta "hierba".
local function retile(tm, tx, ty)
  local cell = Tilemap.get(tm, tx, ty)
  if cell and cell.terrain then
    local above = Tilemap.get(tm, tx, ty - 1)
    local covered = above and (above.kind == "solid" and above.terrain or above.kind == "slope")
    cell.key = cell.id .. (covered and ":fill" or ":top")
  end
end

-- level: tabla del JSON del nivel. elements: data/elements.json.
function Tilemap.new(level, elements)
  local ts = level.tile_size or elements.tile_size or 32
  local tm = { ts = ts, w = level.width, h = level.height, cells = {}, elements = elements }

  for _, t in ipairs(level.tiles or {}) do
    local cell = make_cell(t, elements, ts)
    if cell and t.x >= 0 and t.x < tm.w and t.y >= 0 and t.y < tm.h then
      tm.cells[t.y * tm.w + t.x + 1] = cell
    end
  end
  for i in pairs(tm.cells) do
    retile(tm, (i - 1) % tm.w, (i - 1) // tm.w)
  end
  return tm
end

-- --- Baldosas que cambian en vivo -------------------------------------------
--
-- Las usan los mecanismos (core/mechanisms.lua): una puerta que se abre
-- quita sus celdas, un puente que aparece las pone. La colisión está al día
-- en el mismo fotograma, y el autotiling de la celda y de la de debajo se
-- recalcula (la hierba de arriba aparece o desaparece).

-- Pone una baldosa del nivel ({t = "grass", s = ...}) o una celda ya hecha
-- (una tabla con `kind`: p. ej. { kind = "solid", mech = "puerta_1" }, que
-- dibuja su mecanismo, no el mapa). Fuera del mapa no hace nada.
function Tilemap.set(tm, tx, ty, tile)
  if tx < 0 or ty < 0 or tx >= tm.w or ty >= tm.h then return end
  local cell = tile.kind and tile or make_cell(tile, tm.elements or {}, tm.ts)
  tm.cells[ty * tm.w + tx + 1] = cell
  tm.version = (tm.version or 0) + 1   -- el mapa del nivel (core/map.lua) se rehace
  retile(tm, tx, ty)
  retile(tm, tx, ty + 1)
end

-- Quita la celda (tx, ty).
function Tilemap.clear(tm, tx, ty)
  if tx < 0 or ty < 0 or tx >= tm.w or ty >= tm.h then return end
  tm.cells[ty * tm.w + tx + 1] = nil
  retile(tm, tx, ty + 1)
  tm.version = (tm.version or 0) + 1
end

function Tilemap.get(tm, tx, ty)
  if tx < 0 or ty < 0 or tx >= tm.w or ty >= tm.h then
    return nil
  end
  return tm.cells[ty * tm.w + tx + 1]
end

-- Y (en píxeles del mundo) de la superficie de una pendiente en la x dada.
function Tilemap.slope_surface(tm, cell, tx, ty, px)
  local f = util.clamp((px - tx * tm.ts) / tm.ts, 0, 1)
  return (ty + 1) * tm.ts - (cell.h0 + (cell.h1 - cell.h0) * f)
end

-- ¿Hay algo sólido en el punto (px, py)? (Las plataformas no cuentan.)
function Tilemap.solid_at(tm, px, py)
  local tx, ty = math.floor(px / tm.ts), math.floor(py / tm.ts)
  local cell = Tilemap.get(tm, tx, ty)
  if not cell then return false end
  if cell.kind == "solid" then return true end
  if cell.kind == "slope" then return py >= Tilemap.slope_surface(tm, cell, tx, ty, px) end
  return false
end

-- Primera superficie pisable bajo el punto (px, py), buscando hasta
-- `max_down` píxeles. Devuelve su y o nil. La usan las IA para no caerse
-- por los bordes.
function Tilemap.ground_below(tm, px, py, max_down)
  local ts = tm.ts
  local tx = math.floor(px / ts)
  local ty0, ty1 = math.floor(py / ts), math.floor((py + max_down) / ts)
  for ty = ty0, ty1 do
    local cell = Tilemap.get(tm, tx, ty)
    if cell and cell.kind ~= "floor" then
      local s = cell.kind == "slope" and Tilemap.slope_surface(tm, cell, tx, ty, px) or ty * ts
      if s >= py - 1 and s <= py + max_down then
        return s
      end
    end
  end
  return nil
end

-- --- Movimiento con física sobre el mapa -------------------------------------
--
-- Igual que Physics.step (gravedad, eje X, eje Y), pero contra baldosas:
--   - paredes y techos: las celdas "solid" bloquean por los lados y por arriba
--   - suelo: celdas "solid", plataformas "oneway" (solo cayendo desde arriba)
--     y pendientes (la superficie bajo el centro de los pies)
--   - escalones: mientras se está en el suelo, se sube sin saltar a escalones
--     de hasta `step_up` px y se "pega" al suelo al bajar una pendiente
-- opts: gravity, max_fall, step_up (por defecto 3/4 de baldosa).
-- Devuelve true si el cuerpo ha aterrizado en este paso.

-- Una celda sólida es pared salvo que su parte de arriba quede a menos de
-- `step` píxeles por encima de los pies (un escalón que se puede subir).
local function wall_blocks(tm, cell, ty, bottom, step)
  return cell ~= nil and cell.kind == "solid" and ty * tm.ts < bottom - step
end

function Tilemap.move(b, tm, dt, opts)
  local ts = tm.ts
  local gravity = opts.gravity
  local max_fall = opts.max_fall
  local step_up = opts.step_up or ts * 0.75
  local world_w, world_h = tm.w * ts, tm.h * ts
  local was_on_ground = b.on_ground

  b.vy = math.min(b.vy + gravity * dt, max_fall)

  -- Eje X: avanzar y retroceder hasta el borde de la primera pared.
  b.x = util.clamp(b.x + b.vx * dt, 0, world_w - b.w)
  if b.vx ~= 0 then
    local bottom = b.y + b.h
    local edge = b.vx > 0 and (b.x + b.w - 0.001) or b.x
    local tx = math.floor(edge / ts)
    local step = was_on_ground and step_up or 0.001  -- en el aire no se suben escalones
    for ty = math.floor(b.y / ts), math.floor((bottom - 0.001) / ts) do
      if wall_blocks(tm, Tilemap.get(tm, tx, ty), ty, bottom, step) then
        b.x = b.vx > 0 and (tx * ts - b.w) or ((tx + 1) * ts)
        b.vx = 0
        break
      end
    end
  end

  -- Eje Y.
  local prev_bottom = b.y + b.h
  b.y = b.y + b.vy * dt
  b.on_ground = false

  if b.vy >= 0 then
    local bottom = b.y + b.h
    local cx = b.x + b.w / 2
    local ctx_col = math.floor(cx / ts)
    local snap_down = was_on_ground and ts / 2 or 0
    local from_row = math.floor((math.min(prev_bottom, bottom) - step_up) / ts)
    local to_row = math.floor((bottom + snap_down) / ts)
    local best = nil

    local function consider(s, kind)
      local crossed = prev_bottom <= s + 0.01 and bottom >= s
      local stick = kind ~= "oneway" and was_on_ground and s >= bottom - step_up and s <= bottom + snap_down
      if (crossed or stick) and (not best or s < best) then
        best = s
      end
    end

    -- ¿Hay una pendiente bajo el centro de los pies? Entonces manda ella.
    -- En una pendiente no basta con mirar si "venía desde arriba": al avanzar
    -- cuesta arriba, el suelo sube por encima de donde estaban los pies en
    -- el fotograma anterior. Por eso, si los pies están dentro de la baldosa
    -- de la pendiente (por debajo de su superficie), se le sube a ella.
    for ty = from_row, to_row do
      local cell = Tilemap.get(tm, ctx_col, ty)
      if cell and cell.kind == "slope" then
        local s = Tilemap.slope_surface(tm, cell, ctx_col, ty, cx)
        local inside = bottom >= s and prev_bottom <= (ty + 1) * ts
        if inside and (not best or s < best) then
          best = s
        else
          consider(s, "slope")
        end
      end
    end
    -- Si no hay pendiente válida bajo el centro, cuenta el suelo de debajo
    -- de todo el ancho del cuerpo (también es la red de seguridad si el
    -- cuerpo se hubiera colado por debajo de una pendiente).
    if not best then
      for tx = math.floor(b.x / ts), math.floor((b.x + b.w - 0.001) / ts) do
        for ty = from_row, to_row do
          local cell = Tilemap.get(tm, tx, ty)
          if cell and (cell.kind == "solid" or cell.kind == "oneway") then
            consider(ty * ts, cell.kind)
          end
        end
      end
    end

    if best then
      b.y = best - b.h
      b.vy = 0
      b.on_ground = true
    end
  else
    -- Subiendo: techos (solo celdas "solid").
    local top = b.y
    local prev_top = prev_bottom - b.h
    local ty = math.floor(top / ts)
    for tx = math.floor(b.x / ts), math.floor((b.x + b.w - 0.001) / ts) do
      local cell = Tilemap.get(tm, tx, ty)
      if cell and cell.kind == "solid" and prev_top >= (ty + 1) * ts - 0.01 then
        b.y = (ty + 1) * ts
        b.vy = 0
        break
      end
    end
  end

  -- Fuera del mundo por abajo: lo marca para que la escena decida (perder vida).
  b.fell = b.y > world_h

  return b.on_ground and not was_on_ground
end

-- --- Línea de visión ---------------------------------------------------------
--
-- ¿Hay línea de visión de (x0, y0) a (x1, y1)? Se recorre el segmento a
-- pasos de un cuarto de baldosa y se mira si algún punto cae en una celda
-- que tapa: sólida o pendiente (las plataformas y los suelos no tapan).
-- Lo usan los centinelas (core/stealth.lua): una pared corta su vista.
function Tilemap.ray(tm, x0, y0, x1, y1)
  local dx, dy = x1 - x0, y1 - y0
  local len = math.sqrt(dx * dx + dy * dy)
  local steps = math.max(1, math.ceil(len / (tm.ts / 4)))
  for i = 1, steps - 1 do
    local k = i / steps
    local x, y = x0 + dx * k, y0 + dy * k
    local cell = Tilemap.get(tm, math.floor(x / tm.ts), math.floor(y / tm.ts))
    if cell and (cell.kind == "solid" or cell.kind == "slope") then
      return false
    end
  end
  return true
end

-- --- Movimiento en la vista desde arriba ------------------------------------
--
-- Sin gravedad: el cuerpo avanza con (vx, vy) y las paredes (celdas "solid";
-- las pendientes cuentan como pared) lo paran, primero en X y luego en Y.
-- Así, al ir en diagonal contra una pared, se desliza a lo largo de ella.
--
-- Solo chocan los PIES: la franja de abajo del cuerpo, de `foot_h` px de
-- alto (por defecto, tan alta como ancho es el cuerpo). En una vista desde
-- arriba "en perspectiva" (como Zelda), la cabeza puede tapar la pared de
-- detrás; lo que no puede es pisarla.

local function blocks_top(cell)
  return cell ~= nil and (cell.kind == "solid" or cell.kind == "slope")
end

-- ¿Choca la franja [x, x+w) x [y0, y1) con alguna pared?
local function hits_wall(tm, x, w, y0, y1)
  local ts = tm.ts
  for ty = math.floor(y0 / ts), math.floor((y1 - 0.001) / ts) do
    for tx = math.floor(x / ts), math.floor((x + w - 0.001) / ts) do
      if blocks_top(Tilemap.get(tm, tx, ty)) then return true end
    end
  end
  return false
end

-- Devuelve true si ha chocado con una pared en este paso.
function Tilemap.move_top(b, tm, dt, foot_h)
  local ts = tm.ts
  local world_w, world_h = tm.w * ts, tm.h * ts
  local fh = math.min(b.h, foot_h or b.w)
  local bumped = false

  -- Eje X: si los pies quedan dentro de una pared, se pegan a su borde.
  local nx = util.clamp(b.x + b.vx * dt, 0, world_w - b.w)
  local feet_y0, feet_y1 = b.y + b.h - fh, b.y + b.h
  if nx ~= b.x and hits_wall(tm, nx, b.w, feet_y0, feet_y1) then
    if nx > b.x then
      nx = math.floor((nx + b.w) / ts) * ts - b.w
    else
      nx = (math.floor(nx / ts) + 1) * ts
    end
    b.vx = 0
    bumped = true
  end
  b.x = nx

  -- Eje Y.
  local ny = util.clamp(b.y + b.vy * dt, 0, world_h - b.h)
  if ny ~= b.y and hits_wall(tm, b.x, b.w, ny + b.h - fh, ny + b.h) then
    if ny > b.y then
      ny = math.floor((ny + b.h) / ts) * ts - b.h
    else
      ny = (math.floor((ny + b.h - fh) / ts) + 1) * ts - (b.h - fh)
    end
    b.vy = 0
    bumped = true
  end
  b.y = ny
  return bumped
end

-- --- Dibujo -------------------------------------------------------------------

-- elements: data/elements.json (coordenadas de cada baldosa en sprites.png).
function Tilemap.draw(tm, cam, elements)
  local ts = tm.ts
  local tiles = elements.tiles
  local x0 = math.max(0, math.floor(cam.x / ts))
  local y0 = math.max(0, math.floor(cam.y / ts))
  local x1 = math.min(tm.w - 1, math.floor((cam.x + usagi.GAME_W) / ts))
  local y1 = math.min(tm.h - 1, math.floor((cam.y + usagi.GAME_H) / ts))
  for ty = y0, y1 do
    for tx = x0, x1 do
      local cell = tm.cells[ty * tm.w + tx + 1]
      if cell and not cell.mech then  -- las celdas de un mecanismo las dibuja él
        local src = tiles[cell.key]
        local sx, sy = Camera.sx(cam, tx * ts), Camera.sy(cam, ty * ts)
        if src then
          gfx.sspr(src[1], src[2], ts, ts, sx, sy)
        else
          gfx.rect_fill(sx, sy, ts, ts, gfx.COLOR_PINK) -- falta la baldosa en la hoja
        end
      end
    end
  end
end

return Tilemap
