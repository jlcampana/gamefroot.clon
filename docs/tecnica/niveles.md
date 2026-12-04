# Niveles: baldosas, pendientes, parallax y objetos

Cómo funcionan los niveles hechos con el editor (`tools/level-editor.py`): qué se guarda, cómo los carga el juego y cómo funciona la física sobre el mapa. Para manejar el editor, ver [herramientas.md](herramientas.md); para los conceptos de física (`dt`, cajas de colisión), [fisicas-y-colisiones.md](fisicas-y-colisiones.md).

Archivos implicados:
- `core/tilemap.lua`: mapa de baldosas, colisiones y movimiento sobre él.
- `core/level.lua`: carga del nivel y dibujo de fondo, parallax y decorados.
- `games/<juego>/assets/elements.json`: catálogo de elementos que se pueden poner.
- `games/<juego>/src/data/levels/*.json`: los niveles.
- `core/kit/scenes/level.lua`: la escena que los juega.

---

## 1. Qué es un mapa de baldosas

Casi todos los juegos 2D construyen los niveles con **baldosas** (*tiles*): cuadrados del mismo tamaño (aquí 32×32 px) colocados en una cuadrícula, como un mosaico. Así:
- un nivel de 100×12 baldosas son solo 1200 casillas, no una imagen gigante;
- se reutilizan pocos dibujos;
- la colisión es muy rápida: para saber qué hay en un punto basta con dividir entre 32.

```
columna:  0   1   2   3   4   5          (x en píxeles = columna × 32)
fila 9  [   ][   ][   ][ / ][###][###]   "/" pendiente, "#" terreno
fila 10 [###][###][###][###][###][###]   (y en píxeles = fila × 32)
fila 11 [###][###][###][###][###][###]
```

Para pasar de píxeles a casilla: `columna = floor(x / 32)`, `fila = floor(y / 32)`.

## 2. El catálogo: `assets/elements.json`

Define qué se puede poner. El editor saca de aquí su paleta y el empaquetador, los dibujos.

```json
{
  "tile_size": 32,
  "sources": { "pack": "assets/licensed/picopico/ruin_runners_shaia/ruin_runners_shaia/sprites" },
  "terrains":  { "grass": {"label": "Hierba", "top": "tiles/grass_top.png", "fill": "tiles/grass_fill.png"} },
  "platforms": { "wood":  {"label": "Plataforma de madera", "image": "tiles/platform_wood.png"} },
  "blocks":    { "crate": {"label": "Caja", "image": "tiles/crate.png"} },
  "decor":     { "barrel": {"label": "Barril", "image": "pack:prop/barrel_001.png"} },
  "objects":   { "goal": {"label": "Meta", "w": 48, "h": 128, "decor": "flag", "unique": true} }
}
```

**Tipos de elemento:**
- **`terrains`:** suelo sólido. Lleva dos dibujos: `top`, con la capa superior (la hierba), y `fill`, el interior. A partir de ellos se **calculan** las pendientes.
- **`platforms`:** se atraviesan desde abajo y se pisan desde arriba.
- **`blocks`:** sólidos por todos los lados (cajas, ladrillos sueltos).
- **`decor`:** imágenes sin colisión, de cualquier tamaño, para el mundo o para el fondo.
- **`objects`:** cosas con significado en el juego que **no son personajes** (la meta, `goal`). Su `w` y `h` son la caja con la que se colocan. El dibujo en el editor sale de `decor` o de `color`.
- **Los personajes no están aquí:** el inicio del jugador y los enemigos salen de `src/data/characters/` (editor de personajes) y aparecen solos en la paleta del editor de niveles.

**Rutas de imagen:**
- relativas a `assets/`, como `tiles/grass_top.png`;
- o con prefijo de una fuente, como `pack:prop/barrel_001.png`, que se resuelve con `sources.pack`.

Tras cambiar `elements.json` o las imágenes, ejecuta `tools/pack-sprites.py`. El botón *Probar* del editor lo hace solo si detecta cambios.

## 3. Pendientes calculadas transformando los dibujos

Las pendientes no se dibujan a mano: se generan deformando la baldosa `top` del terreno. Hay 6 formas, definidas por la altura del suelo en el borde izquierdo y en el derecho (en fracción de baldosa):

| Forma | Izquierda → derecha | Uso |
|---|---|---|
| `slope_r` | 0 → 1 | sube 45° |
| `slope_l` | 1 → 0 | baja 45° |
| `slope_r_low` + `slope_r_high` | 0 → ½, ½ → 1 | sube suave (2 baldosas) |
| `slope_l_high` + `slope_l_low` | 1 → ½, ½ → 0 | baja suave (2 baldosas) |

La transformación (`make_slope` en `tools/spritelib.py`) recorre las 32 columnas de píxeles:

```
baldosa "top"            pendiente "slope_r" (sube a la derecha)
██████████  ← hierba     .........█   cada columna de la baldosa "top" se baja
▓▓▓▓▓▓▓▓▓▓               ........██   tantos píxeles como le falten a la
▓▓▓▓▓▓▓▓▓▓               ......████   diagonal para llegar arriba:
▓▓▓▓▓▓▓▓▓▓               ....██▓▓▓▓   columna 0 baja 32 px, columna 31 baja 1 px
▓▓▓▓▓▓▓▓▓▓               ..██▓▓▓▓▓▓
                         ██▓▓▓▓▓▓▓▓   → la hierba sigue la pendiente
```

Es un **cizallamiento vertical** (*shear*). Por encima de la diagonal queda transparente. Con el mismo código salen las de todos los terrenos.

**Dónde se ponen:** en la fila **encima** del suelo más bajo. Una rampa de 45° que sube del nivel de la fila 10 al de la fila 9 es una baldosa `slope_r` en la fila 9; debajo, en la fila 10, sigue habiendo terreno.

## 4. Formato del nivel: `data/levels/<nombre>.json`

```json
{
  "version": 1, "name": "Nivel 1", "view": {"mode": "side"}, "tile_size": 32, "width": 80, "height": 12,
  "background": "BLUE",
  "tiles": [
    {"x": 0, "y": 10, "t": "grass"},
    {"x": 12, "y": 9, "t": "grass", "s": "slope_r"},
    {"x": 31, "y": 7, "t": "wood"}
  ],
  "objects": [ {"type": "player", "character": "shaia", "x": 64, "y": 320},
               {"type": "esqueleto", "x": 1250, "y": 320}, {"type": "goal", "x": 2480, "y": 288} ],
  "decor":   [ {"id": "barrel", "x": 1180, "y": 270, "front": false} ],
  "parallax": [
    {"name": "Montañas", "factor": 0.25, "repeat": 600,
     "items": [{"id": "mountain", "x": 0, "y": 170}]}
  ]
}
```

| Campo | Significado |
|---|---|
| `name` | el título del nivel: sale en el menú del título y, con `show_title`, en el juego |
| `show_title` | (opcional) `true`: al empezar el nivel, su `name` sale en grande en el centro de la pantalla 2,5 s y se desvanece (`core/kit/game/level_title.lua`; en el editor, la casilla "Mostrar el título al empezar el nivel" de Propiedades). En un mundo, al entrar en cada sala que lo lleve. El juego no se para. |
| `width`, `height` | tamaño en **baldosas** (80 × 32 = 2560 px de ancho) |
| `background` | color de fondo, un nombre de `gfx.COLOR_*` |
| `tiles[]` | `x`, `y` en baldosas; `t` = id del elemento; `s` = forma de pendiente (solo terreno) |
| `view` | vista del nivel: `{"mode": "side"}` (lateral) o `{"mode": "top"}` (desde arriba). Decide qué baldosas tiene la paleta, qué personajes se pueden poner y con qué física se mueven (sección 4b). |
| `map` | (opcional) el mapa en este nivel: `{"mode": "item+explore", "update": "rest"}`, `{"enabled": false}`... Ver [mapa.md](mapa.md). |
| `camera` | (opcional) `{"mode": "screens", "slide": 0.5}`: **cámara por pantallas**, como Zelda. El mundo se divide en pantallas de 640×360; la cámara se queda quieta y, al cruzar un borde, se desliza a la siguiente en `slide` segundos con el juego pausado. Sin `camera`, la cámara sigue al jugador. Vale para las dos vistas. |
| `next` | (opcional) lo que viene después: otro nivel (`"bosque"`), un **mundo de salas** (`"world:cuevas"`; en el editor, "mundo: cuevas") o una **escena** (`"scene:credits"`: los créditos del final, `core/kit/scenes/credits.lua`; en el editor, "los créditos (fin del juego)"). Al completarlo se pasa ahí **conservando vidas y puntos**; sin `next`, a la pantalla de resultado. Así se encadenan `demo_side` → `demo_top`. En la sala final de un mundo, `next` lleva fuera del mundo. |
| `objects[]` | `x` = **centro**, `y` = **pies**, en píxeles del mundo. `type`: `"player"` (el inicio, uno solo, con `"character"` = el personaje jugador), `"goal"` o el id de un personaje enemigo. Los inicios y los enemigos pueden llevar `"sprite"`: otro dibujo (`data/anims/<sprite>.json`) en vez del de su personaje; su caja es la del dibujo si la tiene ([sprites-y-animacion.md](sprites-y-animacion.md), 6.3). |
| `decor[]` | esquina superior izquierda en píxeles; `front` = dibujar delante de los personajes |
| `parallax[]` | capas de lejos a cerca: `factor`, `repeat` y sus `items` |
| `mechanisms[]`, `triggers[]` | (opcionales) puertas, pinchos, botones, grupos de baldosas, spawners y los disparadores que los mueven: [disparadores.md](disparadores.md) |
| `friendly_fire` | (opcional) fuego amigo en este nivel: [varios-jugadores.md](varios-jugadores.md) |

`levels/index.json` (`{"levels": ["demo_side", "demo_top", "level1"]}`) lo mantiene el editor; el menú del título lo usa para listar los niveles con su `name`, porque Lua en Usagi no puede listar carpetas. Las demos también son niveles del editor: no hay escenas escritas a mano.

## 4b. Vistas: lateral (`side`) y desde arriba (`top`)

| | `side` (lateral) | `top` (desde arriba) |
|---|---|---|
| Cómo se mueve el jugador | corre y salta con gravedad (`Player.update_side`, `core/platformer.lua`) | en 8 direcciones, sin gravedad (`Player.update_top`) |
| Física contra el mapa | `Tilemap.move`: suelo, paredes, techos, plataformas, pendientes | `Tilemap.move_top`: solo paredes, y solo chocan **los pies** |
| Baldosas | terreno, pendientes, plataformas, bloques | **suelos pisables** (`floors`: no chocan) y **paredes** (terrenos y bloques) |
| Cámara | sigue sobre todo en horizontal | sigue en los dos ejes |
| Personajes | los que tienen `"side"` en sus `views` | los que tienen `"top"` |
| Se completa | tocando la meta | tocando la meta o, si no hay meta, eliminando a todos los enemigos |

**Suelos pisables.** En `elements.json` hay un grupo más, `floors` (pradera, losas, tablones; los dibuja `tools/gen-tiles.py`). Sus celdas son de tipo `"floor"`: se dibujan, pero ni la física ni `ground_below` las tienen en cuenta.

**Solo chocan los pies.** En una vista desde arriba "en perspectiva" (como Zelda), los personajes se ven de frente aunque el suelo se vea desde arriba. Si chocara la caja entera, Shaia (112 px de alto) no podría acercarse a una pared de arriba: su cabeza la tocaría mucho antes que sus pies. Por eso `Tilemap.move_top` solo usa la franja de abajo de la caja, tan alta como ancha es (`foot_h`). La cabeza puede tapar la pared de detrás, y eso es lo que se espera ver.

**Deslizarse por las paredes.** Como en `Tilemap.move`, se mueve primero en X y luego en Y, y cada eje se para por separado. Así, si vas en diagonal contra una pared, el eje que choca se para y el otro sigue: te deslizas a lo largo de ella en vez de quedarte pegado.

**Las balas** se paran al tocar una celda sólida, en las dos vistas (`Combat.update_bullets` con `Tilemap.solid_at`).

## 5. Cómo lo usa el juego

```lua
local Level = require("core.level")
local lv = Level.load("level1")       -- lee el JSON y data/elements.json
-- lv.physics = { world_w, world_h, tilemap }: lo que necesita la física
Physics.step(body, lv.physics, dt)    -- detecta el tilemap y usa Tilemap.move
Level.objects(lv, "player")           -- objetos de un tipo

-- dibujo, en este orden:
Level.draw_background(lv, cam)        -- color + capas de parallax
Level.draw_decor(lv, cam, false)      -- decorados de detrás
Level.draw_tiles(lv, cam)             -- baldosas visibles (gfx.sspr)
-- ... enemigos, balas, jugador ...
Level.draw_decor(lv, cam, true)       -- decorados de delante
```

La escena `core/kit/scenes/level.lua` de `game_poc` es la única escena de juego:
- mira la vista del nivel (`Level.view(lv)`) para elegir cámara y movimiento;
- crea al jugador en el objeto `player` y un enemigo por cada objeto cuyo `type` sea un personaje enemigo;
- termina el nivel al tocar la `goal` o, sin meta, al no quedar enemigos; con `next`, pasa a ese nivel;
- si el jugador se cae del mundo (`body.fell`), le quita una vida y lo devuelve al inicio.

### Recarga en vivo

El nivel cargado se guarda en una **caché del módulo** (`local cache = {}`), no en `State`. Al guardar el JSON desde el editor con el juego abierto (`tools/dev.sh`), Usagi vuelve a ejecutar los módulos porque ha cambiado un archivo de `data/`. Eso vacía la caché, y en el siguiente fotograma se lee el nivel nuevo. El jugador y los enemigos siguen donde estaban, porque viven en `State`.

### Autotiling

Al cargar, cada baldosa de terreno elige su dibujo: `top` si **encima no hay terreno**, `fill` si lo hay. Por eso en el editor solo se pinta "hierba", y la capa verde aparece sola arriba. La misma regla está en el editor (`tile_key`), y las dos deben coincidir.

## 6. Física sobre el mapa (`Tilemap.move`)

Hace lo mismo que `Physics.step` (gravedad, eje X y después eje Y), pero contra baldosas. Cada casilla ocupada tiene un tipo:

| Tipo | Comportamiento |
|---|---|
| `solid` (terreno, bloques) | pared, techo y suelo |
| `oneway` (plataformas) | solo suelo, y solo si se llega cayendo desde arriba |
| `slope` (pendientes) | suelo cuya altura depende de la x: una recta de `h0` a `h1` |

### Eje X: paredes y escalones

- **Al moverse en horizontal**, se miran las casillas del borde que avanza (derecho o izquierdo), en todas las filas que ocupa el cuerpo. Si una es `solid`, el cuerpo retrocede hasta tocarla y `vx = 0`.
- **Excepción, los escalones:** si el cuerpo estaba en el suelo y la parte de arriba de esa casilla está a menos de `step_up` px (¾ de baldosa = 24 px) por encima de los pies, no es pared. Así se sube sin saltar desde una pendiente al llano de arriba: cuando el centro está al final de la rampa, el borde delantero ya está sobre la casilla llena, unos 20 px más alta.
- En el aire no hay escalones: cualquier casilla sólida a la altura del cuerpo es pared.

### Eje Y bajando: el suelo

Se buscan candidatos a suelo entre la posición anterior y la nueva, y se elige el **más alto**:

1. **Pendiente bajo el centro de los pies.** Si en la columna del centro (`cx = x + w/2`) hay una pendiente, su superficie en `cx` es el suelo. Se usa el centro, y no todo el ancho, porque en una rampa el cuerpo debe apoyarse en el punto de debajo de su centro, como en los plataformas clásicos.
2. **Si no**, la parte de arriba de las casillas `solid` y `oneway` bajo todo el ancho del cuerpo.

**Cuándo se acepta un candidato:**
- **Cruce:** los pies estaban por encima y ahora están por debajo. Es la regla de las plataformas, incluidas las `oneway`.
- **Pegado al suelo:** si en el fotograma anterior estaba en el suelo, también se acepta una superficie hasta `step_up` px por encima (subir) o media baldosa por debajo (bajar). Sin esto, al bajar una rampa el cuerpo "volaría" unos píxeles en cada paso, rebotando y cambiando de animación.
- **Dentro de una pendiente:** si los pies están por debajo de la superficie pero dentro de la casilla de la pendiente, se le sube a la superficie.

**Por qué hace falta el último caso.** Como el eje X se mueve antes, al avanzar cuesta arriba la superficie bajo el centro **sube**. Puede quedar por encima de donde estaban los pies en el fotograma anterior, y entonces la regla del cruce falla. Este fallo hundía a Shaia en la arena. La prueba `tests/lua/test_tilemap.lua` "aterrizar en una pendiente avanzando cuesta arriba no hunde" lo reproduce.

### Eje Y subiendo: techos

Si la cabeza entra en una casilla `solid` desde abajo, se coloca justo debajo de ella y `vy = 0`. Las plataformas y las pendientes no son techo.

### Fuera del mundo

Si el cuerpo baja más que el alto del nivel, `body.fell = true`. Qué hacer entonces lo decide la escena (perder una vida y volver al inicio).

## 7. Parallax

Cada capa se desplaza `factor` veces lo que se mueve la cámara:

```
x_en_pantalla = item.x − cámara.x × factor
y_en_pantalla = item.y − cámara.y × factor
```

- **`factor = 0`:** la capa no se mueve (un cielo fijo).
- **`factor = 1`:** se mueve como el mundo; sería un decorado normal.
- **Entre 0 y 1:** cuanto más pequeño, más lejos parece. Es el efecto de profundidad.
- **`repeat`:** si es mayor que 0, los elementos se repiten cada `repeat` px en horizontal, para que el fondo no se acabe en un nivel largo. Se dibuja solo la copia más a la izquierda que se ve y las siguientes hasta el borde derecho.

En el editor, un elemento de capa se coloca **tal y como se verá con la cámara en la posición actual de la vista**, porque el editor usa la misma fórmula.

## 8. Enemigos y terreno

Las IA de los enemigos (de los personajes que las usan):
- **`Walker`:** en un nivel con mapa usa `Physics.step`, de modo que cae y pisa pendientes. Se da la vuelta al chocar con una pared (la física le pone `vx = 0`) y **antes de caerse por un borde** (`Enemy.ledge_ahead`: busca suelo un poco por delante con `Tilemap.ground_below`).
- **`Guard`:** igual en patrulla. La embestida no mira bordes, así que puede caerse persiguiéndote.
- **`Flyer` y `Chaser`:** ignoran el terreno (vuelan).

## 9. Ampliar

- **Terreno nuevo:** dos PNG de 32×32 (`top` y `fill`) y una entrada en `terrains`. Las pendientes salen solas.
- **Plataforma o bloque nuevo:** un PNG de 32×32 y una entrada en `platforms` o `blocks`.
- **Decorado:** cualquier PNG en `decor`.
- **Objeto con lógica** (moneda, muelle, puerta…):
  1. Añade una entrada en `objects`.
  2. Créalo en `core/kit/scenes/level.lua` a partir de `Level.objects(lv, "tipo")`.
  3. Si es reutilizable entre juegos, pon su lógica en `core/`.
- **Forma de pendiente nueva:** añádela con los **mismos valores** en `SLOPES` (`tools/spritelib.py`) y `Tilemap.SLOPES` (`core/tilemap.lua`), en `SLOPE_BRUSHES` (`tools/level-editor.py`) y en `H.map` (`tests/lua/helpers.lua`), con una prueba.
