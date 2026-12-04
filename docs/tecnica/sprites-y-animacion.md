# Sprites, coordenadas y animación

Cómo se dibujan los personajes, cómo se organizan sus imágenes y cómo se animan. Está pensado para quien no ha hecho nunca un videojuego. Conviene leer antes [fisicas-y-colisiones.md](fisicas-y-colisiones.md), al menos la parte del bucle de juego y de `dt`.

Archivos implicados (en `games/game_poc/`):
- `assets/anims/<sprite>.json`: de qué imágenes se compone cada animación de un sprite.
- `src/data/anims/<sprite>.json`: lo mismo, ya convertido para el juego (generado).
- `src/sprites.png`: la imagen con todos los dibujos (generada).
- `core/anim.lua` (en la raíz del repo, común a todos los juegos): reproduce las animaciones.
- `tools/pack-sprites.py`: convierte lo primero en lo segundo y lo tercero.

**Sprite y personaje.** En este proyecto, un **sprite** (`shaia`, `skeleton`, `harpy`) es solo el dibujo animado: imágenes, fotogramas y anclaje. Un **personaje** (`shaia`, `esqueleto`, `arpia`...) es lo que juega: usa un sprite y le añade comportamiento, números y física (`src/data/characters/`, editor de personajes; ver [herramientas.md](herramientas.md), 6b). Varios personajes pueden compartir el mismo sprite.

---

## 1. Qué es un sprite

Un **sprite** es una imagen pequeña que se dibuja en pantalla: un personaje, un enemigo, una bala, una moneda. Normalmente con **transparencia**: los píxeles que no forman parte del dibujo son invisibles, para que se vea el fondo detrás.

En una imagen PNG, cada píxel tiene cuatro valores: rojo, verde, azul y **alfa** (opacidad). Alfa 0 es totalmente transparente; 255, totalmente opaco. Los sprites de Shaia son de 256×256 píxeles, pero la mayoría de esos píxeles tienen alfa 0: el dibujo de verdad ocupa unos 110×120 en el centro.

## 2. La hoja de sprites (*sprite sheet*)

Cargar cientos de imágenes sueltas es lento para la tarjeta gráfica. Por eso los juegos juntan todos los dibujos en **una sola imagen grande**, organizada en una cuadrícula de celdas del mismo tamaño: la **hoja de sprites**. Usagi va más allá y **solo admite una**: `src/sprites.png`.

```
src/sprites.png  (8 columnas x 7 filas, celdas de 256x256)

        col 1   col 2   col 3   ...   col 8
      ┌───────┬───────┬───────┬─────┬───────┐
fila 1│   1   │   2   │   3   │ ... │   8   │  ← Shaia: idle
      ├───────┼───────┼───────┼─────┼───────┤
fila 2│   9   │  10   │  11   │ ... │  16   │  ← Shaia: run, jump...
      ├───────┼───────┼───────┼─────┼───────┤
  ... │       │       │       │     │       │
      ├───────┼───────┼───────┼─────┼───────┤
fila 5│  33   │  34   │  35   │ ... │  40   │  ← esqueleto: idle, walk...
      └───────┴───────┴───────┴─────┴───────┘
```

- El tamaño de celda es la clave `sprite_size` de `src/usagi.conf` (256 en `game_poc`).
- Cada celda tiene un **número (índice)**, contando de izquierda a derecha y de arriba abajo, **empezando en 1** (como las listas de Lua).
- La fórmula: `índice = (fila − 1) × columnas + columna`. Con 8 columnas, la fila 5, columna 1 es `4 × 8 + 1 = 33`.

**Límites:**
- La tarjeta gráfica tiene un tamaño máximo de imagen. Usagi admite 8192 px, pero **en Android (el APK de las consolas RG) una imagen de más de 4096 px no se dibuja**: el juego sale sin dibujos, aunque el navegador diga que admite 8192 (comprobado en la RG 55G1). Por eso el empaquetador mantiene `sprites.png` en 4096×4096 como mucho (`MAX_SIDE` en `tools/spritelib.py`): si con 8 columnas pasa de alto, la hace más ancha. Si ni así cabe, avisa; entonces hay que usar celdas más pequeñas (`sprite_size` en `usagi.conf`; Kiko usa 256) o menos fotogramas.
- Por eso las hojas se organizan en filas de 8 celdas (2048 px de ancho) y no en una fila larguísima.

## 3. Tres sistemas de coordenadas

Es fácil liarse, porque hay tres "espacios" distintos. En todos, x crece hacia la derecha e **y crece hacia abajo**.

| Espacio | Origen (0,0) | Tamaño | Para qué |
|---|---|---|---|
| **Hoja** | esquina superior izquierda de `sprites.png` | 2048×1792 | localizar un dibujo dentro de la hoja |
| **Mundo** | esquina superior izquierda del nivel | 3200×360 (nivel lateral) | posiciones de jugador, enemigos y plataformas |
| **Pantalla** | esquina superior izquierda de la ventana del juego | 640×360 | dónde se dibuja de verdad |

Además, cada celda tiene sus propias coordenadas **locales** (0 a 255), útiles para hablar de un punto dentro de un dibujo, como "los pies de Shaia están en la fila 245 de su celda".

**De mundo a pantalla** se pasa restando la posición de la cámara (ver la sección 1.3 de [fisicas-y-colisiones.md](fisicas-y-colisiones.md)):

```lua
local sx = Camera.sx(cam, p.x)   -- = p.x - cam.x (redondeado)
local sy = Camera.sy(cam, p.y)   -- = p.y - cam.y
```

**Redondeo:** las posiciones del mundo tienen decimales (con `dt`, un personaje puede estar en x = 103,7), pero la pantalla solo tiene píxeles enteros. Si no se redondea igual para todos, los sprites "tiemblan" un píxel arriba y abajo. `Camera.sx/sy` redondean siempre.

## 4. Las funciones de dibujo de Usagi

| Función | Qué dibuja |
|---|---|
| `gfx.spr(i, x, y)` | la celda `i` completa, en `(x, y)` de pantalla, tal cual |
| `gfx.spr_ex(i, x, y, flip_x, flip_y, rotación, tinte, alfa)` | lo mismo, volteada, girada (radianes), teñida o semitransparente |
| `gfx.sspr(sx, sy, sw, sh, x, y)` | un **rectángulo cualquiera** de la hoja (coordenadas de hoja), sin cuadrícula |
| `gfx.sspr_ex(sx, sy, sw, sh, x, y, w, h, flip_x, flip_y, rot, tinte, alfa)` | igual, pero **estirado** a `w × h` y con el resto de opciones |

`(x, y)` es siempre dónde va la **esquina superior izquierda** del dibujo en pantalla.

- **Voltear (*flip*):** el dibujo se refleja como en un espejo. Los sprites del pack miran a la derecha; para que Shaia mire a la izquierda no hacen falta dibujos nuevos: `flip_x = true`.
- **Tinte:** multiplica los colores. `gfx.COLOR_TRUE_WHITE` deja el dibujo igual; rojo lo vuelve rojizo (útil para un destello de daño).
- **Escalar:** solo con `sspr_ex`, pidiendo un `w, h` distinto del original. En pixel art se escala por **números enteros** (×2, ×3) para que cada píxel siga siendo un cuadrado nítido.

**Orden de dibujo:** lo último que se dibuja queda encima. Por eso cada escena dibuja primero el cielo, después el parallax, después el escenario, los enemigos y el jugador, y por último el marcador. Es el **algoritmo del pintor**: pintar de atrás hacia delante.

## 5. Encajar el dibujo con la caja de colisión: el anclaje

La física trabaja con una caja invisible (40×112 para Shaia), pero el dibujo está en una celda de 256×256. Hay que decidir **qué punto del dibujo coincide con qué punto de la caja**. Ese punto es el **anclaje** (*anchor*):

```
     celda de 256×256                caja de colisión (40×112)
   ┌──────────────────────┐
   │                      │
   │         ☺            │                ┌──┐
   │        /|\           │                │  │
   │         |            │     ───►       │  │
   │        / \           │                │  │
   │         ×            │  ← anclaje     └──┘
   └──────────────────────┘     (130, 245)   × = centro de la base
     anchor_x = 130 (centro del cuerpo)
     foot_y   = 245 (fila de los pies)
```

`Anim.draw` calcula dónde dibujar la celda para que el anclaje caiga en el centro de la base de la caja:

```lua
local dx = caja_x + caja_w / 2 - anchor_x   -- centro con centro
local dy = caja_y + caja_h - foot_y         -- pies con pies
```

Al **voltear**, el dibujo se refleja dentro de la celda, así que el anclaje también: pasa a `256 − anchor_x`. Si no se corrigiera, el personaje "saltaría" de lado al darse la vuelta.

El anclaje se calcula solo (`tools/spritelib.py`, `auto_anchor`): busca las columnas con más píxeles opacos en la mitad inferior del dibujo (las piernas, ignorando espadas o pelo que sobresalen) y la última fila opaca (los pies). Si el resultado no convence, se puede fijar a mano en la definición del personaje (`"anchor": {"x": 128, "y": 245}`) o con el editor de animaciones.

## 6. Animación: la ilusión del movimiento

Una animación es una **secuencia de dibujos** (*fotogramas*, *frames*) que se muestran uno tras otro, rápido. El ojo los percibe como movimiento, igual que en los dibujos animados o el cine.

**No hay que confundir dos velocidades distintas:**
- El **juego** se dibuja unas 60 veces por segundo (frames del juego).
- Cada **animación** tiene su propia velocidad en **fotogramas por segundo (fps)**: la carrera de Shaia va a 12 fps y la respiración en reposo, a 8.

Así, un mismo dibujo de la carrera se queda en pantalla durante 5 frames del juego (60 / 12). Separar las dos velocidades permite animar cada cosa a su ritmo y que todo vaya igual en un ordenador lento.

### 6.1 Elegir el fotograma según el tiempo

Cada personaje lleva el estado de su animación como datos:

```lua
p.anim = { char = "shaia", name = "run", t = 0.37 }   -- t = segundos desde que empezó
```

En cada frame se suma `dt` a `t`, y el fotograma a mostrar se **calcula** a partir del tiempo, sin contar frames:

```lua
local i = math.floor(t * fps)        -- 0.37 s × 12 fps = 4,44 → fotograma 4 (contando desde 0)
if loop then
  i = i % #frames                    -- en bucle: al pasar del último, vuelve al primero
else
  i = math.min(i, #frames - 1)       -- sin bucle: se queda en el último
end
return frames[i + 1]                 -- +1 porque las listas de Lua empiezan en 1
```

`frames` es la lista de índices de la hoja. Para la carrera de Shaia es `{9, 10, 11, 12, 13, 14}`: seis dibujos que se repiten.

**Bucle o no:**
- Correr o estar quieto se repiten (`loop = true`).
- Aterrizar o golpear se reproducen una vez y se quedan en el último dibujo (`loop = false`). `Anim.finished` dice si ya terminó.

**Mantener un dibujo más tiempo (`hold`):** si un dibujo debe durar el doble (una pose de impacto, por ejemplo), su índice se repite en la lista: `{20, 21, 21, 22}`. El dibujo se guarda una sola vez en la hoja; solo se repite el número.

### 6.2 Qué animación toca: del estado del personaje a la animación

La lógica del juego no elige dibujos: elige **poses** (corre, salta, cae...). Una función decide la pose y `Anim.resolve` busca en el dibujo la animación que va con ella (6.3):

```lua
-- core/kit/entities/player.lua, función animate (simplificada)
if recién_golpeada then         pose = "hurt"
elseif agachada then            pose = "crouch"
elseif en_el_aire then          pose = vy < 0 and "jump" or "fall"
elseif disparando then          pose = "attack"
elseif corriendo then           pose = "run"
else                            pose = "idle"
end
local name = Anim.resolve(p.sprite, p.anims, pose)   -- pose -> animación del dibujo (o nil)
if name then Anim.play(p.anim, name) end   -- si es la misma que ya sonaba, no la reinicia
Anim.update(p.anim, dt)   -- avanza su reloj
```

`Anim.play` **solo reinicia** el reloj (`t = 0`) si la animación cambia. Si no, al llamarla en cada frame la carrera volvería siempre a su primer dibujo y nunca avanzaría. Para reiniciar a propósito (cada disparo vuelve a empezar el golpe) se pasa `restart = true`.

**El orden de los `if` es una prioridad.** "Recibir un golpe" va primero porque debe verse aunque esté corriendo o saltando. Los enemigos hacen lo mismo: cada IA dice su pose (`pose(e)`; la del guardia es su estado) y la clase base pone la animación que el dibujo tenga para ella (ver [ia-enemigos.md](ia-enemigos.md)).

### 6.3 Dibujo y comportamiento por separado: nombres comunes

Un personaje (`data/characters/<id>.json`) es el **script**: comportamiento, stats, física y controles. El **dibujo** (`data/anims/<sprite>.json`) va aparte y **cualquier dibujo sirve con cualquier script**: un enemigo puede llevar el dibujo de otro, y el jugador puede jugar con el dibujo de un enemigo. El `sprite` del personaje es solo su dibujo **por defecto**; cada objeto del nivel puede llevar otro (`"sprite"`, ver [niveles.md](niveles.md)).

Para eso, las animaciones de un dibujo tienen **nombres comunes**, sea cual sea su comportamiento (`Anim.COMMON`):

| Animación | Para qué | Si falta |
|---|---|---|
| `idle` | quieto (**la única que hace falta**; basta un fotograma) | — |
| `move` | andar, correr, volar, patrullar, perseguir | `idle` |
| `jump` / `fall` | subiendo / cayendo | la otra; si no, sigue la que había |
| `attack` | disparar, embestir | sigue la que había |
| `hurt` | golpeado | sigue la que había (con el parpadeo) |
| `land`, `crouch` | aterrizar, agachado | sigue la que había |
| `alert` | alerta | `idle` |
| `stun` | aturdido | `hurt` |
| `left` / `right` | inclinarse (naves) | sigue la que había |
| `<nombre>_up` / `_down` | vista desde arriba (`move_up`...) | la de lado |

Cada comportamiento pide sus poses (`walk`, `chase`, `charge`...) y `Anim.resolve(sprite, anims, pose, dir)` prueba, en orden: la pose, su nombre común (`walk` → `move`), los **nombres de antes** de ese nombre común (`run`, `walk`, `fly`... valen por `move`: los dibujos que ya había siguen sirviendo) y los sustitutos de la tabla. Si no encuentra ninguna, devuelve `nil` y sigue la animación que había. Para empezar, `Anim.start` usa la de la pose, `idle` o la primera que tenga el dibujo.

El mapa `"anims"` del personaje (pose → animación) solo vale con **su** dibujo por defecto: con otro, los nombres no tienen por qué coincidir (`Characters.anims`).

**La caja de colisión es del dibujo.** Un dibujo puede tener su propia caja (`"box": {"w", "h", "crouch_h"?}` en `assets/anims/<sprite>.json`, que el empaquetador pasa al juego como `size`): un monstruo grande necesita una caja grande, lo mueva quien lo mueva. Sin ella, vale la `size` del personaje (`Characters.size`). Su `name` es el nombre para mostrar.

Esto tiene que coincidir en tres sitios: `core/anim.lua` (`Anim.resolve`), `tools/spritelib.py` (`resolve_anim`) y `editor/comun.js` (`resolveAnim`). Las pruebas: `tests/lua/test_sprites.lua`.

## 7. De las imágenes originales al juego

```
imágenes originales                     definición del personaje
(PNG sueltos, GIF, APNG, WebP)          assets/anims/shaia.json (sprite)
assets/licensed/.../*.png ─────┐        "run": {fps: 12, loop: true,
                               │                frames: [{file: "...run01.png"}, ...]}
                               ▼                   │
                    tools/pack-sprites.py  ◄───────┘
                     · lee cada fotograma (también los de GIF/APNG)
                     · lo escala si scale ≠ 1 y lo centra en su celda
                     · calcula el anclaje
                     · no repite celdas de fotogramas iguales
                               │
          ┌────────────────────┼─────────────────────────┐
          ▼                    ▼                         ▼
 assets/sprites/shaia.png  src/data/anims/shaia.json  src/sprites.png
 (hoja solo de Shaia)      (índices, fps, anclaje)    (todas las hojas apiladas:
                                                       la única que lee Usagi)
```

La **definición** (`assets/anims/*.json`) es lo que se edita, a mano o con el editor de animaciones. Lo demás se **genera**: no se toca a mano, porque el siguiente empaquetado lo sobrescribiría.

**Formatos de entrada** que entiende el empaquetador (vía Pillow):
- **PNG suelto:** un fotograma.
- **GIF animado, APNG (PNG animado) y WebP animado:** varios fotogramas en un archivo. Se elige cuál con `"frame": n`, empezando en 0.

Las duraciones de un GIF pueden variar entre fotogramas; al importarlo con el editor se convierten en `hold` según los fps de la animación.

## 7b. Sombras automáticas

Una sombra pequeña bajo los pies hace que el personaje parezca **apoyado** en el suelo y, al saltar, dice **a qué altura está** y dónde va a caer. Sin ella, en un juego de plataformas cuesta calcular los saltos. Aquí no se dibuja a mano: la genera el juego (`core/shadow.lua`) a partir de unos pocos datos del personaje (`"shadow"` en `data/characters/<id>.json`, pestaña General del editor de personajes).

**Dos estilos:**
- **`alpha`, transparente:** negro con una opacidad (0.4 = deja ver un 60 % del fondo). Oscurece lo que tenga debajo, sea hierba o piedra.
- **`pattern`, trama:** un punto negro sí y otro no, en damero (*dithering*). Es el truco de los juegos de 8 y 16 bits, que no podían mezclar colores: de lejos, el ojo lo ve como un gris. Siempre tapa la mitad.

**La forma: una elipse, fila a fila.** Usagi no tiene una función para dibujar elipses rellenas, pero sí rectángulos. Una elipse de `w × h` se dibuja como `h` rectángulos de 1 px de alto, cada uno con el ancho de la elipse en esa fila:

```
fila   t = posición de -1 (arriba) a 1 (abajo)    ancho = w * sqrt(1 - t²)
 1         ▓▓▓▓▓▓▓▓▓▓▓                             (estrecha)
 2      ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓
 3     ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓                        (la más ancha, en el centro)
 4     ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓
 5      ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓
 6         ▓▓▓▓▓▓▓▓▓▓▓
```

`sqrt(1 - t²)` sale de la ecuación del círculo (`x² + y² = 1`); estirada en horizontal da la elipse. Las filas se calculan una vez por tamaño y se guardan (`Shadow.rows`). Para la trama, en cada fila se pinta un píxel de cada dos con `gfx.px`, alternando entre filas: así sale el damero.

**El tamaño automático.** Una sombra tan ancha como la caja de colisión suele quedar rara: la caja es un rectángulo invisible y no coincide con los pies. Por eso, al empaquetar, `tools/spritelib.py` mide la **huella** del dibujo de referencia (`footprint`): el ancho de los píxeles opacos en el 20 % de abajo del dibujo, sin contar columnas casi vacías como una espada o el pelo. La guarda en `data/anims/<sprite>.json`:

```json
"footprint": { "side": 53, "top": 58 }
```

- **`side`** es la huella de los pies, pero nunca menos de la mitad del cuerpo. Si no, la arpía, con las garras colgando, tendría una sombra diminuta.
- **`top`** es el cuerpo entero, porque desde arriba la sombra es de todo el personaje.
- **Alto:** el 25 % del ancho en `side` (una sombra vista en perspectiva, muy aplastada) y el 50 % en `top`, siempre entre 4 y 16 px.
- **Sin sprite:** el 90 % de la caja.

Si tocas un número a mano en el editor, el tamaño pasa a `"manual"`: el ancho es una fracción de la caja y el alto va en px.

**Lo alto del dibujo: `top_y`.** El empaquetador también guarda `top_y`: la primera fila con píxeles de todos los fotogramas del sprite (en la celda, como `foot_y`). `Anim.top(state, y, h)` da la y en pantalla de lo alto del dibujo, con `y` y `h` los de la caja. Sirve para poner algo encima de la cabeza (el "!" de un centinela), aunque la caja solo cubra los pies, como en la vista desde arriba. Sin sprite, devuelve `y`.

**Al saltar, la sombra se queda en el suelo.** Mientras el personaje está en el aire, `Shadow.ground` busca el suelo debajo de él:
- en los niveles del editor, con `Tilemap.ground_below`, que también encuentra pendientes;
- con la física simple de plataformas rectangulares (`level.platforms`), entre ellas.

Allí dibuja la elipse, más pequeña y clara cuanto más alto está:

```
escala = max(0.35, 1 - altura / 240 * 0.65)     -- 1 en el suelo, 0.35 a 240 px o más
```

Encima de un agujero no hay suelo, así que no hay sombra: es una pista de que vas a caer. En la vista `top` no hay saltos, y la sombra va siempre bajo los pies.

**Por qué no se mete en `sprites.png`.** El primer diseño era pintar las elipses con Pillow al empaquetar y meterlas en la hoja. Al final se dibujan en el juego porque:
- son pocas filas (de 4 a 16) por personaje, que cuestan muy poco;
- se escalan sin perder la trama: una trama escalada deja de ser un damero;
- funcionan aunque falte la hoja de sprites, por ejemplo en los personajes sin dibujo.

**Orden de dibujo:** las sombras se pintan después del escenario y **antes** que los personajes, para que queden debajo. En el menú de debug (F2), la tecla **S** las oculta.

## 8. Errores típicos

- **El personaje sale desplazado o "flota":** el anclaje no está en los pies. Revísalo en el editor (línea de suelo) o fíjalo a mano.
- **Al girarse da un salto lateral:** el anclaje no está centrado en el cuerpo (con la espada no cuenta). Ajusta `anchor_x`.
- **Sale un cuadrado negro:** la hoja supera el tamaño máximo de la tarjeta gráfica. Reduce `scale` o el número de fotogramas.
- **No se ve nada y se dibuja un rectángulo:** falta `src/sprites.png` o el JSON del sprite, o el personaje no tiene sprite (en el editor de personajes, pestaña General). Ejecuta `tools/pack-sprites.py`.
- **La animación no avanza:** se está reiniciando en cada frame. Revisa que no se llame a `Anim.play(..., true)` continuamente.
- **La sombra es demasiado grande o pequeña:** vuelve a empaquetar (`tools/pack-sprites.py`) para recalcular la huella, o ponla a mano en el editor de personajes.
