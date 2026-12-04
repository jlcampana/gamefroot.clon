# Las fuentes (letras) del juego

Cada juego elige con qué letras escribe: el marcador, los menús, los diálogos de las cinemáticas, los títulos... Se configura en `data/game.json` (o en la pestaña **Juego** del editor de mundos) y lo prepara `tools/fonts.py`.

## Qué permite Usagi

- Usagi trae una fuente propia, **monogram** (5×7, muy pequeña). Por eso, sin cambiar nada, el texto se dibuja a escala 2.
- Un juego puede poner **una** fuente suya: un `font.png` en su carpeta `src/`, hecho con `usagi font bake <fuente.ttf> <tamaño>` a partir de un `.ttf` o `.otf`. Esa fuente la usa **todo** el texto (`gfx.text`, `gfx.text_ex`, `usagi.measure_text`). Es una imagen con todas las letras y, dentro, sus medidas.
- **Solo una.** Para tener otra (por ejemplo, una más vistosa para los títulos), la hacemos nosotros: horneamos la fuente igual, colocamos su imagen en `sprites.png` y dibujamos letra a letra con `gfx.sspr_ex`, teñidas del color que toque. Son las **fuentes extra**.

## Las fuentes compartidas (`fonts/`)

Las fuentes `.ttf` / `.otf` de `fonts/` las puede usar cualquier juego. Un juego puede tener también las suyas en `games/<juego>/assets/fonts/`: las herramientas buscan primero ahí y después en `fonts/`.

**Antes de añadir una, mira su licencia**: apúntala en esta tabla y en el fichero de licencias de assets ([licencias-de-assets.md](licencias-de-assets.md)), y deja su archivo de licencia al lado de la fuente, en `fonts/`.

| Archivo | Fuente | Autor | Licencia | Tamaño de diseño |
|---|---|---|---|---|
| `monogram.ttf` | monogram extended (la que Usagi trae por defecto) | [datagoblin](https://datagoblin.itch.io/monogram) | CC0 (dominio público) | 15 |
| `x8y12pxDenkiChip.ttf` | x8y12pxDenkiChip (8×12 px, estilo pantalla de aparato electrónico). Es la de los juegos nuevos (`tools/new-game.py`) | [hicchicc](https://hicchicc.github.io/00ff/) ([repositorio](https://github.com/hicchicc/x8y12pxDenkiChip)) | [SIL OFL 1.1](../../fonts/x8y12pxDenkiChip-OFL.txt): se puede usar, modificar y distribuir con el juego; no se puede vender sola, y su licencia va con ella | 12 |
| `silver.ttf` | Silver | [Poppy Works](https://poppyworks.itch.io/silver) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/): hay que reconocer la autoría (créditos del juego o su documentación) | 18 |

`usagi-monogram.png` es la fuente que Usagi usa cuando un juego no tiene `font.png` (monogram, ya horneada). No la carga el juego: la usan los editores para dibujar el texto igual que el juego (la vista previa de las cinemáticas).

monogram y Silver vienen del repositorio de Usagi (`assets/monogram-extended.ttf` y `examples/custom_font/Silver.ttf`); x8y12pxDenkiChip, de su autor.

## La configuración

```json
"font": {
  "file": "silver.ttf", "size": 18,
  "scale": 1,
  "fonts": { "titulo": { "file": "monogram.ttf", "size": 15 } },
  "title": "titulo"
}
```

| Campo | Qué es |
|---|---|
| `file`, `size` | la fuente **principal** y su tamaño de diseño. Sin `file`, la de Usagi |
| `scale` | escala del texto "normal": 2 con la de Usagi (es pequeña), 1 con una grande |
| `fonts` | fuentes **extra**, con un nombre cada una |
| `title` | la extra que usan los **títulos**: la pantalla de inicio, "GAME OVER" y el paso Título de las cinemáticas |

**El tamaño de diseño importa.** Las fuentes de pixel art se dibujan para un tamaño concreto (monogram a 15, Silver a 18) y solo se ven nítidas a ese tamaño. A otro, FreeType las escala y salen borrosas. Para hacerlas más grandes, se usa la **escala** (2, 3...), que multiplica los píxeles sin emborronar.

Las fuentes se buscan en `games/<juego>/assets/fonts/` y después en `fonts/` (las compartidas, con su licencia: ver "Las fuentes compartidas", arriba). **Antes de usar una fuente, mira su licencia y apúntala.** Silver es CC BY 4.0: hay que reconocer a su autora, también dentro del juego. Para eso está `"info": {"credits": "Letras: Silver, de Poppy Works (CC BY 4.0)"}` en `game.json`: el título lo escribe abajo, en pequeño.

Después de cambiar algo:

```sh
tools/fonts.py --game shmup          # hornea: src/font.png y assets/fonts/baked/<nombre>.png
tools/pack-sprites.py --game shmup   # coloca las extra en sprites.png -> src/data/fonts.json
```

(El botón **Preparar las letras** de la pestaña Juego hace las dos cosas.)

Ejemplos:
- `game_poc`: x8y12pxDenkiChip a escala 2, la misma que los juegos nuevos de `tools/new-game.py` (antes, la de Usagi y Silver para los títulos).
- `shmup`: x8y12pxDenkiChip a escala 2, como los demás. Antes, Silver a escala 1, para que cupieran más letras a lo ancho; pero en una consola apaisada (la RG) el juego vertical se encoge y las letras se quedaban enanas (lo vio el beta tester).

## Letras del español que le faltan a una fuente

Algunas fuentes de píxeles no traen las letras del español. Por ejemplo, x8y12pxDenkiChip, la de los juegos nuevos, está hecha para japonés e inglés. Sin ellas, "Misión" o "¡Hola!" saldrían con cuadraditos.

Por eso `tools/fonts.py`, después de hornear cada fuente con `usagi font bake`, completa las que falten (`complete_spanish`): á é í ó ú ñ ü, sus mayúsculas, ¡ y ¿. Lo hace como las propias fuentes:
- **las letras con acento:** la letra base con el acento dibujado encima, en píxeles de trazo de 2 (`ACCENTS`);
- **¡ y ¿:** el ! y el ? dados la vuelta.

Las añade a la imagen horneada y a sus medidas (el bloque `usagi-font`). Al hornear, dice cuáles ha completado:

```
principal: x8y12pxDenkiChip.ttf a 12 px -> games/mi_juego/src/font.png (completadas: áéíóúñüÁÉÍÓÚÑÜ¡¿)
```

Si la fuente trae alguna de esas letras, se usa la suya.

En las mayúsculas, el acento queda por encima de la línea: un `oy` negativo, que Usagi admite (`src/font.rs` lo lee como un entero con signo).

La licencia de DenkiChip (SIL OFL 1.1) permite modificarla así. Quien la use en un juego publicado debe poner en los créditos de qué fuente sale; `tools/new-game.py` ya pone `"credits"` en `game.json`.

## En el código: `core/text.lua`

**Nunca supongas lo que mide una letra.** Antes, el código decía "12 px por letra y 18 por línea" (monogram a escala 2), y con otra fuente todo se descolocaba. Ahora todo el texto pasa por `core/text.lua`:

```lua
local Text = require("core.text")
Text.draw("SCORE 000100", 8, 4, gfx.COLOR_WHITE)                      -- normal
Text.draw("!", x, y, gfx.COLOR_RED, { size = "big", align = "center" })
Text.centered("GAME OVER", 100, gfx.COLOR_RED, { size = "title" })
local w, h = Text.measure("Hola")        -- en px de pantalla
local lh = Text.line_height()            -- alto de una línea
local lines = Text.wrap(texto, 300)      -- líneas que caben en 300 px
```

- **Tamaños** (`size`): `small` (la mitad), `normal`, `big` (vez y media) y `title` (el doble, con la fuente de los títulos). Se calculan sobre `scale`.
- **`align`**: `left`, `center` o `right` (a qué punto se refiere la x).
- **`font`**: el nombre de una fuente extra, para usarla en cualquier texto.
- **Menús:** `Text.column(y)` devuelve dos funciones: `line(texto, color, opts, hueco)` escribe una línea centrada y baja lo que mida, y `skip(px)` deja un hueco. Así el título, la pantalla de unirse y la de resultado se colocan solas con cualquier fuente.

Lo que depende del alto del texto también se calcula: la barra del marcador (`Hud.height()`), el cuadro de diálogo de las cinemáticas (3 líneas), los avisos.

**Las fuentes extra por dentro.** `data/fonts.json` dice dónde está la imagen de cada una en `sprites.png` y las medidas de cada letra, con el mismo formato que usa Usagi: posición y tamaño en la imagen, desplazamiento (`ox`, `oy`) y avance. `Text.draw` recorre el texto por letras UTF-8 (`utf8.codes`: "ñ" es una letra, no dos bytes) y pinta cada una con `gfx.sspr_ex`. Las letras son blancas; el tinte las pone del color pedido.

## En los editores

La vista previa del editor de cinemáticas dibuja con **las mismas fuentes que el juego**: `font.png` (o la de Usagi, que está horneada en `fonts/usagi-monogram.png`) y la de los títulos. Mide igual que `core/text.lua` gracias a `spritelib.BakedFont`, `text_scale` y `wrap_px`, y con el tamaño de pantalla del juego. Lo que el juego dibuja y lo que enseña el editor coincide letra a letra. `tests/sync/check_text.py` comprueba que la copia de Python calcula lo mismo que la de Lua.

## Pruebas

- **Lua** (`tests/lua/test_text.lua`): tamaños, medidas con la principal y con una extra (contando letras, no bytes), la fuente de los títulos, líneas por píxeles y columnas de menú.
- **Lua y Python** (`tests/sync/`): tamaños y líneas iguales en los dos.
- **Editores:** la pestaña Juego carga y guarda las fuentes; la vista previa de `shmup` sale vertical y con su fuente.
- **Bot:** todas las escenas se dibujan con las fuentes nuevas (título, unirse, marcador, cinemáticas, resultado) en los dos juegos.
