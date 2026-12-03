-- Texto del juego: dibujarlo y medirlo con la fuente que haya elegido el
-- juego, sin suponer su tamaño. Ver docs/tecnica/fuentes.md.
--
-- Dos clases de fuente:
--   - la PRINCIPAL: la de Usagi o la de src/font.png (tools/fonts.py). La
--     usan gfx.text / gfx.text_ex / usagi.measure_text;
--   - las EXTRA (Usagi solo carga una font.png): están en sprites.png y sus
--     medidas en data/fonts.json (tools/fonts.py + tools/pack-sprites.py).
--     Se dibujan letra a letra con gfx.sspr_ex, teñidas del color pedido.
--
-- Tamaños (opts.size), sobre la escala del juego ("font": {"scale": 2} en
-- data/game.json; 2 con la fuente de Usagi, que es pequeña):
--   small   la mitad (como mínimo 1)        normal  la escala
--   big     vez y media (al menos +1)       title   el doble, y con la fuente
--                                                   de los títulos ("font": {"title": ...})
--
-- opts: size, font (nombre de una fuente extra; nil = la principal o, en
-- "title", la de los títulos), scale (a mano, en vez de size), align
-- ("left" | "center" | "right": a qué se refiere x), alpha.

local Config = require("core.config")

local Text = {}

local fonts_cache = nil

-- Fuentes extra (data/fonts.json). Caché del módulo: se relee al recargar.
function Text.sprite_fonts()
  if fonts_cache == nil then
    local ok, data = pcall(usagi.read_json, "fonts.json")
    fonts_cache = ok and data or {}
  end
  return fonts_cache
end

function Text.base_scale()
  return Config.game().font.scale or 2
end

-- Escala de un tamaño.
function Text.scale(size)
  local s = Text.base_scale()
  if size == "small" then return math.max(1, s // 2) end
  if size == "big" then return math.max(s + 1, math.floor(s * 1.5)) end
  if size == "title" then return s * 2 end
  return s
end

-- La fuente extra que toca (o nil: la principal).
local function font_of(opts)
  local name = opts.font
  if name == nil and opts.size == "title" then name = Config.game().font.title end
  return name and Text.sprite_fonts()[name] or nil
end

-- Escala con la que se dibuja. Con una fuente extra, la de los títulos se
-- ajusta a su tamaño: un título mide el doble que una línea normal, sea
-- cual sea la fuente (Silver, de 21 px, a escala 2; monogram, de 12, a 4).
local function scale_of(opts, f)
  if opts.scale then return opts.scale end
  local s = Text.scale(opts.size)
  if f and opts.size == "title" then
    local _, main_h = usagi.measure_text("Ag")
    s = math.max(1, (s * main_h) // f.line_height)
  end
  return s
end

-- Letras de una fuente extra (las que falten, como un espacio).
local function glyph(f, cp)
  return f.glyphs[tostring(cp)] or f.glyphs["32"]
end

-- Ancho y alto (de línea) del texto, en px de pantalla.
function Text.measure(s, opts)
  opts = opts or {}
  s = tostring(s)
  local f = font_of(opts)
  local sc = scale_of(opts, f)
  if not f then
    local w, h = usagi.measure_text(s)
    return w * sc, h * sc
  end
  local w = 0
  for _, cp in utf8.codes(s) do
    local g = glyph(f, cp)
    w = w + (g and g.advance or 0)
  end
  return w * sc, f.line_height * sc
end

-- Alto de una línea (para poner varias seguidas).
function Text.line_height(opts)
  local _, h = Text.measure("Ag", opts)
  return h
end

-- Dibuja el texto. Devuelve su ancho.
function Text.draw(s, x, y, color, opts)
  opts = opts or {}
  s = tostring(s)
  local w = Text.measure(s, opts)
  if opts.align == "center" then
    x = x - w / 2
  elseif opts.align == "right" then
    x = x - w
  end
  x = math.floor(x + 0.5)
  local f = font_of(opts)
  local sc = scale_of(opts, f)
  local alpha = opts.alpha or 1.0
  if not f then
    gfx.text_ex(s, x, y, sc, 0, color, alpha, 0)
    return w
  end
  for _, cp in utf8.codes(s) do
    local g = glyph(f, cp)
    if g then
      if g.w > 0 and g.h > 0 then
        gfx.sspr_ex(f.x + g.x, f.y + g.y, g.w, g.h, x + g.ox * sc, y + g.oy * sc, g.w * sc, g.h * sc,
          false, false, 0, color, alpha)
      end
      x = x + g.advance * sc
    end
  end
  return w
end

-- Centrado en la pantalla.
function Text.centered(s, y, color, opts)
  opts = opts or {}
  opts.align = "center"
  return Text.draw(s, usagi.GAME_W / 2, y, color, opts)
end

-- Escribe líneas centradas una debajo de otra (menús): cada llamada baja lo
-- que mide la línea más `gap` px. y = dónde empieza.
-- line(nil, ...) deja el hueco de una línea sin escribir nada; pos() dice
-- por dónde va (la y de la línea siguiente).
--   local line, skip, pos = Text.column(40)
--   line("TÍTULO", gfx.COLOR_PINK, { size = "title" }, 12)
--   line("Récord: 100", gfx.COLOR_LIGHT_GRAY)
--   skip(10)     (un hueco de 10 px a 640x360: los huecos van por Config.px)
function Text.column(y)
  local function line(s, color, opts, gap)
    opts = opts or {}
    if s then Text.centered(s, y, color, opts) end
    y = y + Text.line_height(opts) + Config.px(gap or 4)
  end
  local function skip(n) y = y + Config.px(n) end
  local function pos() return y end
  return line, skip, pos
end

-- Parte un texto en líneas que quepan en max_w px (por palabras; una
-- palabra más larga que la línea se queda sola en la suya).
function Text.wrap(s, max_w, opts)
  local lines, line = {}, ""
  for word in tostring(s):gmatch("%S+") do
    local try = line == "" and word or (line .. " " .. word)
    if line ~= "" and Text.measure(try, opts) > max_w then
      table.insert(lines, line)
      line = word
    else
      line = try
    end
  end
  if line ~= "" then table.insert(lines, line) end
  return lines
end

-- Solo para las pruebas.
function Text._reset()
  fonts_cache = nil
end

return Text
