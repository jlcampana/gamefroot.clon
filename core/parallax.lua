-- Fondos con parallax: capas que se repiten en horizontal y se desplazan a
-- una fracción de la velocidad de la cámara.
--
-- Una capa es una tabla (constante del módulo de la escena, no de State):
--   {
--     factor = 0.3,      -- 0 = pegada a la pantalla, 1 = se mueve con el mundo
--     factor_y = 0,      -- opcional, desplazamiento vertical
--     y = 40,            -- posición vertical en pantalla
--     width = 128,       -- ancho de la pieza que se repite
--     -- Una de las dos:
--     sprite = { sx = 0, sy = 64, sw = 128, sh = 64 },  -- recorte de sprites.png
--     draw = function(x, y) ... end,                     -- dibujo propio
--   }
--
-- Las capas se dibujan en orden: primero las lejanas (factor bajo).

local Parallax = {}

local function draw_tile(layer, x, y)
  if layer.sprite then
    local s = layer.sprite
    gfx.sspr(s.sx, s.sy, s.sw, s.sh, x, y)
  else
    layer.draw(x, y)
  end
end

function Parallax.draw(layers, cam)
  for _, layer in ipairs(layers) do
    local offset = (-cam.x * layer.factor) % layer.width
    local y = util.round((layer.y or 0) - cam.y * (layer.factor_y or 0))
    local x = offset - layer.width
    while x < usagi.GAME_W do
      draw_tile(layer, util.round(x), y)
      x = x + layer.width
    end
  end
end

return Parallax
