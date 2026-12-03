# Plan detallado (diseño acordado)

Diseño acordado antes de empezar. Retomar desde aquí.


## Segunda hoja de ruta (puntos 11 a 16, decidido el 2026-10-17; ese día se intercambiaron el 12 y el 14)

Lo que pidió el usuario: "sonidos FX de verdad y un juego de ejemplo que encadene niveles, mundo, animaciones, jefe... y tener exportadores para poder generar una versión para Android del juego (tengo una consola RG), una versión de Linux que sea compatible con Steam Deck... no tengo ningún PC con Windows (prioridad muy baja)".

**11. Sonidos FX.**
- `tools/gen-sfx.py`: un sintetizador como sfxr (onda cuadrada, sierra, seno, ruido; ataque, mantenimiento y caída; barrido de tono; vibrato; corte de graves y agudos). Escribe `.wav` en `assets/sfx/` (CC0) y la copia en `src/sfx/` (el nombre del archivo es el nombre del sonido en `sfx.play`).
- **Una lista única** de los sonidos que pide el código (`docs/tecnica/sonidos.md`), con una prueba que mira que cada `sfx.play("x")` del core tiene su sonido en los juegos de ejemplo.
- **Editor de efectos** (`tools/sfx-editor.py`): deslizadores, presets, "aleatorio parecido" y escuchar. Prueba en el contenedor (sin altavoces: se compara el `.wav`).
- Página para niños: "Haz tus propios sonidos".

**12. Juego de ejemplo completo: "Kiko y la Zanahoria Dorada"** (diseño acordado el 2026-10-17). Con dibujos propios hechos por código, para poder publicarlo entero; usa casi todo el core; se crea siguiendo la guía del punto 14 y se exporta con el punto 15.
- **Historia:** el Rey Esqueleto roba la Zanahoria Dorada; Kiko (el conejo explorador) la recupera. Corto: 10-15 minutos. **1920×1080 nativo** (el usuario lo eligió así): todo x3 respecto a 640x360 (`new-game.py` y `Config.px`).
- **Partes:** título y cinemática de inicio; el prado (lateral, aprender); el bosque (mecanismos); las cuevas (mundo de salas, mapa, doble salto, llave roja, banco, tienda); de propina, el castillo de noche (sigilo e iluminación, vista desde arriba); el Rey Esqueleto (jefe con fases y sus cinemáticas); el final.
- **Cómo se trabaja:** rama `demo`; cada capítulo en una rama `demo-capitulo-NN` con su PR hacia `demo` y, al fusionarla, la etiqueta `demo/capitulo-NN`; al final, `demo` a `main`. Cada capítulo documenta el paso y lo hace, en `docs/mapachil/kiko/capitulo-NN.md`, con "Mapachito View" (para niños) arriba y "Papuch View" (lo técnico) abajo. Índice de capítulos en `docs/mapachil/kiko/README.md`.
- **Comprobación:** cada capítulo añade escenarios del bot en `tests/game/scenarios/kiko_*.json`.


**13. Localización** (pedido el 2026-10-17; después de Kiko, para probarla traduciéndolo). Idiomas: **español** (el de partida), **inglés** y **japonés**; que añadir otro sea solo datos.
- **Qué se localiza: todo.** Los textos del core (`core/` y `core/kit/`: marcador, tienda, inventario, menús, título, pantalla final: hoy hay textos en inglés, como "STAGE CLEAR!"), los de cada juego (título y créditos de `game.json`, nombres de los niveles, cinemáticas y diálogos, nombres de objetos) y también **recursos**: sonidos (voces, jingles) e imágenes (un logotipo traducido, una ilustración distinta o censurada para un país).
- **Datos:** una tabla de textos por idioma (claves → texto) para el core y otra por juego; los niveles y las cinemáticas guardan claves o el texto en cada idioma. Los recursos, con variantes por idioma (p. ej. `sfx/voz_hola.ja.wav`, una imagen `logo` con su versión `en`); si falta la del idioma, la de partida.
- **En el juego:** el jugador elige el idioma (título o menú de pausa) y se guarda (`usagi.save`). `core/text.lua` sigue dibujando; una función nueva da el texto de una clave en el idioma actual.
- **Letras:** cada idioma necesita su fuente con sus letras. DenkiChip trae las japonesas (al hornear hay que incluir ese alfabeto: hoy `tools/fonts.py` solo hornea latín); Silver y monogram, no.
- **Editores:** escribir cada texto en cada idioma (editor de cinemáticas, de niveles, pestaña Juego).
- **Pruebas:** que no falte ninguna traducción ni letra de la fuente para lo que se usa (como `check_sfx.py` con los sonidos); el bot juega Kiko en inglés y en japonés.
- **Documentación:** página para niños ("tu juego en otros idiomas") y técnica.

**14. Tu primer videojuego (guía para niños).** También lo pidió el usuario: "documentación para mi hijo: cómo empezar a trabajar en su primer videojuego. Todos los pasos que hay que seguir para empezar un juego nuevo, cómo configurarlo, configurar las pantallas, etc".
- `tools/new-game.py <nombre>` (y en las herramientas compiladas): crea `games/<nombre>/` con `usagi init`, el `main.lua` del kit, `game/controls.lua`, `data/game.json` (título, jugadores, letras, música), catálogos (`behaviors.json`, `elements.json` con las baldosas propias), un personaje jugador, un nivel de partida y su índice. Pregunta la vista y el tamaño de pantalla (640×360, 360×640 vertical, 320×180...). Con una prueba: el juego recién creado arranca y el bot lo juega.
- `docs/mapachil/primer-videojuego.md`: los pasos en orden, enlazando las páginas que ya hay (editores, mundos, letras, música, tiendas...) y, sobre todo, explicando lo que hoy no explica ninguna: crear el juego, su `usagi.conf` (nombre, tamaño de pantalla), su `game.json`, la pantalla de título, encadenar niveles con "siguiente nivel", probar y compartir (exportadores). Capturas hechas con el script de capturas (sin dibujos con licencia).
- **Comprobarla de verdad:** el juego del punto 12 se crea siguiendo la guía paso a paso; lo que falle o falte se arregla en la guía.

**15. Exportadores.**
- `tools/export.sh <juego> <destino>`: `sync-core`, `pack-sprites`, `pack-music` (convierte a `.ogg`), `fonts` y `usagi export --target ...`, y deja el resultado en `export/`.
- **Linux x86_64 / Steam Deck:** la de Usagi tal cual (en la Steam Deck funcionan sus mandos). Además, instrucciones para añadirla a Steam como juego que no es de Steam. Prueba: el paquete arranca en un contenedor limpio (sin nada de desarrollo) y el bot lo juega.
- **Web:** la de Usagi; servirla en local para probarla.
- **Android:** un proyecto Android mínimo (una `Activity` con un `WebView` a pantalla completa que carga la exportación web desde los `assets` del APK). Se compila en un contenedor con el SDK de Android y se prueba en la RG con `adb install` (y `scrcpy` para verlo). Lo que hay que comprobar: los botones (la API de mandos del navegador, *Gamepad API*, dentro del `WebView`), el sonido, la pantalla cuadrada de la RG Rotate (720×720) y el rendimiento.
- **Linux ARM:** el zip `linux-aarch64` de Usagi, por si alguna consola lleva Linux.


**16. Windows:** el exportador y las herramientas compiladas, sin probar. Lo último.

## Qué hará

Un editor (`tools/character-editor.py`) para crear jugadores y enemigos sin programar:

| Pestaña | Contenido |
|---|---|
| General | nombre, tipo (jugador / enemigo), qué dibujos usa (un personaje del editor de animaciones, o una caja de color), tamaño de la caja de colisión |
| Animaciones | qué animación va con cada acción ("corre → run", "alerta → windup"...), con vista previa |
| Controles (jugador) | qué puede hacer: moverse, saltar, agacharse, disparar, doble salto; parámetros del disparo (cadencia, velocidad, daño); **vidas por dificultad** (fácil / normal / difícil) y vida extra cada N puntos |
| Comportamiento (enemigo) | qué IA usa (patrulla, volador, perseguidor, guardia) y sus números con sliders: vida, velocidad, puntos, daño, visión, tiempo de aviso... |
| Física | la pestaña de sliders que ahora está en el editor de animaciones (se mueve aquí, porque es del personaje) |

## Datos

- **`games/<juego>/src/data/characters/<id>.json`** y `characters/index.json`, que mantiene el editor porque Lua no puede listar carpetas. Ejemplo:
  ```json
  { "name": "Esqueleto rápido", "type": "enemy", "sprite": "skeleton", "color": [194,195,199],
    "size": {"w": 56, "h": 100},
    "anims": {"patrol": "walk", "alert": "windup", "charge": "thrust", "recover": "stunned", "hurt": "hurt"},
    "ai": "guard", "stats": {"hp": 2, "speed": 120, "points": 500, "sight": 400} }
  ```
  Un jugador lleva además `"controls": {"move": true, "jump": true, "crouch": true, "shoot": true, "double_jump": false}` y `"shoot": {...}`. Su física sigue en `data/physics/<id>.json`.
- **`games/<juego>/assets/behaviors.json`:** catálogo para el editor.
  - Para cada IA: etiqueta, acciones ("poses") y parámetros con mínimo, máximo, paso y valor por defecto.
  - Para el jugador: sus acciones y sus controles.
- **Personajes de partida:** `shaia` (jugador), y `walker`, `flyer`, `chaser` y `guard` (enemigos), con los **mismos ids** que ahora para que `level1` y las demos sigan funcionando.

## Cambios en el juego

1. **`core/characters.lua`:** cargar un personaje y la lista, y traducir acción → animación (`anim_for(char, pose)`).
2. **Registro de enemigos (`core/kit/entities/enemies/init.lua`):** además de las clases de IA, crear un "kind" por cada personaje enemigo, con `class.new(IA)` y `stats`, `sprite` y `anims` sacados del JSON.
3. **Dibujo y animación genéricos en `Enemy`:**
   - cada IA dice su "pose" actual con `pose(e)`: walker → walk/hurt; flyer → fly/hurt; chaser → idle/chase/hurt; guard → patrol/alert/charge/recover/hurt;
   - la clase base anima y dibuja con el sprite del personaje, o con una caja de color si no tiene;
   - quitar los `Anim.new("skeleton")` y `Anim.new("harpy")` que están fijos en el código de `guard.lua` y `flyer.lua`.
4. **Jugador (`core/kit/entities/player.lua`):**
   - `Player.new(x, y, char_id)`, con la física por personaje (caché de `Platformer.load_tuning(id)`);
   - controles filtrados según `controls`;
   - animaciones a través de `anims`.
5. **`core/platformer.lua`:** doble salto con `air_jumps` (en `DEFAULTS` y en la física del editor), y una prueba en `tests/lua/test_platformer.lua`.
6. **Escena `level`:**
   - objeto `{"type": "player", "character": "shaia"}` (si no lo lleva, el primer jugador del índice);
   - enemigos para cualquier `type` que sea un personaje enemigo.

## Cambios en las herramientas

- Sacar `PHYS_FIELDS`, `PHYS_DEFAULTS`, `simulate_jump` y el dibujo de la simulación de `anim-editor.py` a `tools/physicsui.py`, y usarlo desde el editor de personajes. El editor de animaciones se queda solo con los dibujos (actualizar `tests/gui/anim_editor_smoke.py`).
- **Editor de niveles:** la paleta "Objetos" = `elements.json` → `objects` (la meta) más los personajes del índice (jugadores como "Inicio: <nombre>", únicos).
- **Pruebas:** `tests/gui/character_editor_smoke.py`. Los escenarios de `tests/game` deben seguir pasando.
- **Documentación:** sección en `docs/tecnica/herramientas.md`, en `CLAUDE.md` y en la guía para niños.

## Hecho después del plan

- Guía para niños en `docs/mapachil/` (README, editor de niveles, editor de animaciones, editor de personajes, música; capturas con `scripts/capturas/hacer-capturas.sh`).

## También pendiente (ya resuelto, ver arriba)

- **Guía para el hijo** en `docs/mapachil/` (empezada):
  - ya están el logo de Usagi (`img/usagi-logo.png`, dominio público) y el conejo de ejemplo (`ejemplos/conejo.py`, CC0);
  - las capturas deben hacerse **sin** los sprites del pack: lee el fichero de licencias de assets (`docs/tecnica/licencias-de-assets.md`);
  - lenguaje para un niño de 10 años, "mi primer nivel" paso a paso, y trucos para que un nivel sea divertido.

## Decisiones cerradas (para no volver a discutirlas)

- **No se arrastra nada por compatibilidad.** El diseño se hace como debe ser y lo existente se migra: `level1`, las escenas de demostración, los escenarios de prueba y la documentación. Los ids de los personajes se eligen por claridad (por ejemplo, `esqueleto` en vez de `guard`), no para que lo viejo siga funcionando.
- **Física para todos los personajes**, jugadores y enemigos, en `data/physics/<id>.json` (con recarga en vivo), editable en la pestaña Física del editor de personajes. Cada tipo muestra solo los parámetros que le afectan, según `behaviors.json`:
  - jugador: todos los de `core/platformer.lua`, más `air_jumps` (doble salto);
  - enemigos que andan (caminante, guardia): gravedad, caída máxima y velocidad (y la de embestida del guardia);
  - voladores: velocidad, altura y rapidez de la ondulación;
  - perseguidores: velocidad.

  Se quitan de las clases las constantes de movimiento (`CHARGE_SPEED`, `amplitude`, la gravedad fija de `Physics.step`...): pasan a leerse de la física del personaje. Las estadísticas de "combate" (vida, puntos, daño, visión, tiempos de reacción) se quedan en el personaje (pestaña Comportamiento).
- **Las vidas son del personaje jugador y dependen de la dificultad.** Se editan en el editor de personajes (pestaña Controles) con un valor por dificultad: `"lives": {"easy": 5, "normal": 3, "hard": 2}`. Se quita `lives` de los presets de `core/kit/game/difficulty.lua`, y `PlayerStats.new` recibe el personaje y la dificultad. Lo mismo para "vida extra cada N puntos" (`extra_life_every`), que hoy está fijo en el código.
- Un nivel tiene un solo inicio de jugador; el objeto lleva `"character"`, que es obligatorio (se migran los niveles existentes).
- El editor de personajes no dibuja: usa los personajes del editor de animaciones (o una caja de color).

## Orden de trabajo, con su comprobación

**Estado: pasos 1 a 8 hechos.** Cambios respecto a lo previsto:
- la migración de `level1`, las demos y `elements.json` se hizo junto con el paso 3 (si no, el juego no habría funcionado entre los pasos), y la paleta del editor de niveles (paso 7), junto con el paso 1;
- las definiciones de sprites se movieron de `assets/characters/` a `assets/anims/` ("personaje" pasa a ser lo de `src/data/characters/`); el editor de animaciones habla de "sprites";
- la física es por vista desde el principio (`{"side": {...}, "top": {...}}`), y la caja de colisión y la velocidad `top` salieron de la física;
- el perseguidor vale para `side` y `top` (en `level1` hay uno en un nivel lateral);
- personajes y niveles solo de prueba en `tests/game/fixtures.json`; escenarios `no_shoot_clear` (jugador sin disparo) y `custom_enemy` (esqueleto rápido).

Cada paso termina en un commit y con las pruebas en verde (`tests/run.sh --all`).

1. **Datos.** `assets/behaviors.json` y los personajes de partida en `src/data/characters/*.json` + `index.json`, con los valores que tienen hoy las clases. Migrar los objetos de `level1` y los spawns de las demos a los ids nuevos, y quitar los enemigos de `elements.json` → `objects` (pasan a ser personajes).
   ✔ Comprobar que son JSON válidos.
2. **`core/characters.lua`** y su prueba en `tests/lua/` (load, list, anim_for con valor por defecto).
   ✔ `tests/run.sh`
3. **Enemigos a partir de datos:** registro dinámico y `pose(e)` + dibujo y animación genéricos en `Enemy`. Quitar los dibujos fijos de `guard.lua` y `flyer.lua`.
   ✔ `tests/run.sh --game`: los escenarios siguen pasando y las capturas muestran el esqueleto y la arpía.
4. **Jugador a partir de datos:** `Player.new(x, y, id)`, controles filtrados, anims mapeadas; vidas por dificultad desde el personaje (quitarlas de `difficulty.lua`); `air_jumps` en Platformer, con su prueba.
   ✔ Pruebas de Lua y escenarios. Escenario nuevo con un personaje sin disparo que llega a la meta igualmente (en modo invencible).
5. **`tools/physicsui.py`** (sacado del editor de animaciones), generalizado para mostrar los parámetros de cada tipo de personaje. La simulación muestra el salto (jugador), la caída y la patrulla (enemigos que andan) o la ondulación (voladores). El editor de animaciones se queda sin la pestaña Física. Pruebas de Lua para la física de los enemigos (gravedad y velocidad leídas del archivo).
   ✔ `tests/gui` actualizado.
6. **`tools/character-editor.py`** (pestañas General, Animaciones, Controles/Comportamiento y Física) y `tests/gui/character_editor_smoke.py`: crear un enemigo "esqueleto rápido", guardarlo y comprobar el JSON y el índice.
7. **Editor de niveles:** paleta con los personajes del índice, y escenario de juego con el "esqueleto rápido" puesto en un nivel.
8. **Documentación:** `docs/tecnica/herramientas.md`, `CLAUDE.md`, `docs/tecnica/ia-enemigos.md` (enemigos a partir de datos) y una página nueva en `docs/mapachil/` con capturas (`hacer-capturas.sh`).

**Riesgo principal:** el paso 3 toca todos los enemigos a la vez. Si se rompe algo, las capturas de `tests/game/out/` lo enseñan enseguida.

## Sombras automáticas (parte del editor de personajes)

Cada personaje puede llevar una **sombra simple** que el juego genera solo: una elipse en el suelo, bajo los pies. Se configura en la pestaña General del editor de personajes, con vista previa:

```json
"shadow": { "style": "alpha", "size": "auto", "width": 0.9, "height": 10, "offset_x": 0, "offset_y": 2,
            "opacity": 0.4, "shrink_in_air": true }
```

| Campo | Significado |
|---|---|
| `style` | `none`, `alpha` (transparencia real) o `pattern` (trama de puntos en damero, al estilo de los juegos de 8/16 bits, que se ve bien en cualquier fondo sin mezclar colores) |
| `width` | ancho como fracción del ancho de la caja de colisión |
| `height` | alto de la elipse en px |
| `offset_x` / `offset_y` | desplazamiento (en un matamarcianos la sombra de la nave va desplazada abajo a la derecha, "sobre el suelo") |
| `opacity` | opacidad para `alpha` (la trama es siempre del 50 %) |
| `shrink_in_air` | al saltar, la sombra se queda **en el suelo**, se hace más pequeña y más clara cuanto más alto está el personaje. Usa `Tilemap.ground_below` para encontrar el suelo; si no lo hay (encima de un agujero), no se dibuja. |

**Tamaño automático (por defecto).** `"size": "auto"` (el valor de los personajes nuevos) calcula la sombra para que se vea bien a la primera:
- **ancho:** el de la **huella** del personaje, medida en su dibujo de reposo (fotograma de referencia del anclaje). Es la anchura de los píxeles opacos en la franja de abajo del dibujo (el 20 % inferior: pies y piernas), sin contar lo que sobresale poco (espadas, pelo); si no hay sprite, el 90 % de la caja de colisión;
- **alto:** un 25 % del ancho (la proporción de una sombra vista en perspectiva), entre 4 y 16 px;
- **posición:** centrada en el anclaje (los pies), con `offset_y` de 1–2 px para que asome bajo los pies;
- **en `top`:** se mide el cuerpo entero en lugar de los pies, y el alto pasa a un 50 % del ancho.

Lo calcula `tools/spritelib.py` al empaquetar (lo deja en `data/anims/<sprite>.json`) y el editor lo muestra. Al tocar cualquier valor a mano, `size` pasa a `"manual"`, con los números a la vista. El botón **"Calcular automáticamente"** vuelve a `auto`.

**Cómo se genera:**
- **Al empaquetar:** `tools/spritelib.py` dibuja las elipses de sombra de cada personaje con Pillow, una por estilo (con alfa, o con la trama de puntos), y las mete en `sprites.png` como los decorados. Así no hace falta dibujar píxel a píxel en el juego, que sería lento.
- **En el juego:** `core/shadow.lua` las dibuja con `gfx.sspr_ex`, escaladas según la altura sobre el suelo, **antes** que los personajes (debajo de ellos). En `alpha` se usa además el parámetro de transparencia de Usagi.
- **Por vista:**
  - `side`: bajo los pies, en el suelo que haya debajo;
  - `top`: siempre bajo el personaje;
  - `autoscroll`: desplazada según `offset_x` y `offset_y`, sin buscar suelo.
- **Modo debug:** una opción más del menú (F2) para ocultar las sombras.
- **Pruebas:** la de Lua comprueba el cálculo de tamaño y opacidad según la altura; la del editor, que se guarda la configuración; en las capturas del bot, la sombra debe verse bajo Shaia y quedarse en el suelo al saltar.

**Cómo quedó (hecho, rama `feature/shadows`).** Cambios respecto a lo de arriba:
- **No se empaquetan en `sprites.png`.** `core/shadow.lua` dibuja la elipse fila a fila: `rect_fill` de 1 px de alto con transparencia, o `gfx.px` alternos para la trama. Son de 4 a 16 filas por personaje, así que es barato, la trama no se deforma al escalar y funciona sin hoja de sprites.
- **`spritelib` guarda la huella** en `data/anims/<sprite>.json`: `"footprint": {"side", "top"}`. En `side` nunca es menos de la mitad del cuerpo, para que los voladores no tengan una sombra diminuta.
- **La elipse va centrada en la línea del suelo** (`offset_y` = 0 por defecto), así queda "apoyada".
- **Debug:** tecla S en el menú F2.
- **Pruebas:** Lua (`tests/lua/test_shadow.lua`), editor (`character_editor_smoke.py`: estilo, a mano y vuelta a automático) y bot (`scenarios/shadows.json` con `expect_shadow`, que comprueba que al saltar se queda en el suelo).

## Iluminación de los niveles (decidido)

Opcional por nivel. **Desactivada**, los colores se ven tal cual. **Activada**, el nivel tiene un **ambiente** (atardecer, noche, oscuridad o uno a medida) y **puntos de luz** que iluminan sprites y fondos.

```json
"lighting": {
  "enabled": true,
  "ambient": { "preset": "night", "color": [80, 100, 180], "strength": 0.35 },
  "lights": [
    { "type": "point", "x": 600, "y": 280, "radius": 160, "color": [255, 200, 120], "intensity": 1.0, "flicker": 0.15 },
    { "type": "spot",  "x": 900, "y": 40,  "radius": 300, "color": [255, 255, 230], "intensity": 1.2,
      "direction": 90, "cone": 40, "softness": 0.3 }
  ]
}
```

**Ambientes predefinidos** (editables):

| Preset | Color | Fuerza |
|---|---|---|
| `day` | blanco | 1,0 (sin cambio) |
| `dusk` (atardecer) | naranja-rosado | 0,75 |
| `night` (noche) | azul | 0,35 |
| `dark` (oscuridad) | casi negro | 0,08 |
| `custom` | a elegir | a elegir |

**Tipos de luz:**
- `point`: un círculo que se desvanece hacia el borde;
- `spot` (foco): un cono, con `direction` (grados), `cone` (apertura) y `softness` (borde suave);
- `flicker`: parpadeo, para antorchas y hogueras;
- **luces que siguen a un personaje** (una antorcha en la mano de Shaia, los ojos de un enemigo): campo `light` en el personaje, configurable desde el editor de personajes.

### Cómo funciona

- **Shader de postproceso** `shaders/lighting.fs` (GLSL 330) y `lighting_es.fs` (GLSL ES 100, para web y Raspberry Pi):
  - `color final = color × (ambiente + Σ luces × caída × cono × parpadeo)`, limitado a 1;
  - con la caída suave `(1 − d/r)²`.
- **Usagi no admite arrays de uniforms**, así que hay un máximo fijo de luces (por ejemplo, 16) con uniforms `u_light0`…`u_light15` (vec4: x, y, radio, intensidad), `u_color0`… y `u_spot0`… (dirección, cono, suavidad). Se pasan en coordenadas de pantalla, ya restada la cámara, y solo las visibles (las más cercanas si hay más de 16).
- **El marcador no se oscurece:** uniform `u_hud_rect` con la zona que el shader deja intacta.
- **`core/lighting.lua`:** convierte la iluminación del nivel y la de los personajes en uniforms en cada fotograma (`gfx.shader_set` y `gfx.shader_uniform`), con el parpadeo incluido. Si está desactivada, `gfx.shader_set(nil)`.
- **Limitaciones** (a documentar): el shader ilumina **toda la imagen** por igual (no se puede decir "esta capa de fondo no recibe luz"), y las capturas F8 y las de las pruebas internas no lo incluyen.

### Editor de niveles

- **Panel "Iluminación":** activarla y desactivarla, preset de ambiente, color (muestras de la paleta o selector de color) y fuerza (slider con caja numérica).
- **Pincel "Luces"** en la paleta (luz puntual y foco):
  - se colocan con un clic y se mueven arrastrando;
  - al seleccionar una aparecen sus propiedades: radio, color, intensidad, parpadeo y, en el foco, dirección y apertura (o se arrastra un asa para girarlo);
  - círculo o cono dibujado en el editor para ver su alcance.
- **Vista previa real en el editor:** `render()` aplica con Pillow la **misma fórmula** que el shader. Lo que se ve en el editor es lo que se verá en el juego. Hay una casilla para editar sin iluminación, viendo los colores normales.

### Debug y pruebas

- Opción en el menú de debug (F2): "Iluminación sí / no".
- Prueba de Lua de `core/lighting.lua` (presets, máximo de luces, conversión a pantalla y luces ordenadas por cercanía).
- Prueba del editor: panel, colocar y mover una luz, y guardar.
- **Captura real con el shader:** escenario de juego en el contenedor que captura **la ventana** con `import -window root` (no con `gfx.get_px`) y comprueba que la zona de una luz es más clara que la de alrededor.
- Guía para niños: "Haz tu nivel de noche".

**Cómo quedó (hecho, rama `feature/lighting`).** Ver [iluminacion.md](iluminacion.md).
- Shader generado (`scripts/gen-lighting-shader.py`, 16 luces) y compartido en `core/shaders/`. `core/lighting.lua`.
- Luces de los personajes, acción `light`, opción de debug, editor con vista previa real y nivel `demo_noche`.
- La prueba con **la ventana de verdad** (`window_shot` / `window_check`), con contraprueba.
- **Cambios respecto a lo de arriba:**
  - el color del ambiente se elige con presets o con R G B en el diálogo (no hay selector de color);
  - el foco se gira con números en el panel (no hay asa).

## Música con trackers (.mod, .s3m, .xm, .it) (decidido)

La música del juego puede hacerse con **trackers**, como en los 90. Los módulos son ficheros muy pequeños, se repiten en bucle de forma natural y se pueden editar.

**Limitación de Usagi:** solo lee `.ogg`, `.mp3`, `.wav` y `.flac` (`MUSIC_EXTS` en su `src/vfs.rs`). Raylib, debajo, sí soporta `.xm` y `.mod`, y en la versión que usa Usagi están compilados. Hemos redactado una propuesta para que los acepte: `docs/tecnica/usagi/propuestas/usagi-tracker-modules.md`.

**Hecho:**
- `tools/pack-music.py`: convierte a `.ogg`, o con `--native` copia los `.xm` y `.mod`;
- `scripts/build-usagi-patched.sh` + `patches/usagi/`: nuestro Usagi acepta `.xm` y `.mod` (ver `docs/tecnica/herramientas.md`, 3b y 3c).

Lo que sigue explica el diseño.

**Conversión al empaquetar:**
- **Originales:** `games/<juego>/assets/music/*.{mod,s3m,xm,it,...}`, el "código fuente" de la música, editable con un tracker.
- **`tools/pack-music.py`** (o un paso de `pack-sprites.py`): convierte cada módulo a `src/music/<nombre>.ogg` con **ffmpeg + libopenmpt** (el `ffmpeg` de Fedora ya lo trae; en Ubuntu y macOS, `scripts/install-deps.sh` debe comprobarlo e instalarlo). Opciones por pista en `assets/music/music.json`: volumen, calidad y si hace bucle. Por defecto se convierte **una pasada** de la canción, que `music.loop` repite.
- **Solo convierte lo que ha cambiado** (comparando fechas o el hash del original).
- **Los `.ogg` generados:** se suben o no según la licencia del módulo original (ver el fichero de licencias de assets). Los propios, sí.
- **Si Usagi acepta `.xm` y `.mod`:** se copian tal cual, sin convertir (`.s3m` e `.it` seguirían convirtiéndose).

**Componer:** MilkyTracker (estilo FastTracker 2, en los repos de Fedora), Furnace (chiptune imitando consolas) u OpenMPT (Windows o Wine).

**Módulos de terceros:** The Mod Archive (modarchive.org) tiene miles, pero **cada uno con su licencia** (muchos con "todos los derechos reservados"). Antes de usar uno, lee el fichero de licencias de assets (`docs/tecnica/licencias-de-assets.md`) y apúntalo allí con su autor y licencia.

**Integración:**
- las cinemáticas eligen su pista (`music`);
- los niveles, su música de fondo (`"music": "nivel1"` en el JSON del nivel, con un selector en el editor de niveles);
- el modo sigilo, su música de alerta.

**Pruebas:**
- convertir un módulo de prueba propio (CC0, generado o compuesto para ello) y comprobar que sale un `.ogg` válido con la duración esperada;
- escenario de juego que reproduce la pista sin errores (el contenedor no tiene audio, pero comprueba que carga).

**Guía para niños:** página "Haz tu propia música" (MilkyTracker paso a paso: patrones, instrumentos y una melodía sencilla), en `docs/mapachil/`.

## Tipos de vista (decidido; afecta al editor de personajes y al de niveles)

Cada **nivel** declara su vista, y la cámara, la física, las baldosas, la paleta y los personajes disponibles dependen de ella:

```json
"view": { "mode": "side" }
"view": { "mode": "top" }
"view": { "mode": "autoscroll", "direction": "up", "speed": 40 }
```

| | `side` (lateral) | `top` (desde arriba) | `autoscroll` (matamarcianos) |
|---|---|---|---|
| Cámara | sigue al jugador (sobre todo en X) | sigue al jugador en X e Y | avanza sola (`direction`: arriba, abajo, izquierda o derecha; `speed` en px/s); el jugador no puede salir de la pantalla |
| Física | gravedad, salto, suelo | sin gravedad, 8 direcciones | sin gravedad, 8 direcciones, normalmente sin inercia, con "ir despacio" opcional |
| Baldosas | sólidas, rampas, plataformas | suelo pisable (sin colisión) y paredes (sólidas); sin rampas ni plataformas | normalmente solo fondo; paredes opcionales |
| Paleta del editor | la de ahora | suelos, paredes y objetos | capas de fondo y **marcadores de oleada** a lo largo del recorrido |

**Consecuencias en el diseño:**
- **`core/camera.lua`:** añadir el modo `autoscroll` y "mantener al jugador en pantalla".
- **`core/tilemap.lua`:** un tipo de celda "suelo pisable" (sin colisión) para la vista desde arriba; las paredes son las celdas `solid`.
- **`assets/behaviors.json`:** cada comportamiento indica sus `views` compatibles. El editor de niveles solo ofrece los personajes compatibles con la vista del nivel; el de personajes, los comportamientos compatibles con las vistas elegidas.
- **Personajes:**
  - **física por vista:** `data/physics/<id>.json` con una sección por cada vista que use el personaje (`side`, `top`, `autoscroll`); la pestaña Física muestra una subpestaña por vista;
  - **animaciones por vista:** por ejemplo, "andar arriba" y "andar abajo" solo en `top`; "inclinarse a la izquierda o a la derecha" en la nave.
- **Escena genérica `level`:** actúa según `view.mode`, y las demos `side` y `top` escritas a mano se rehacen como niveles del editor.

**Comportamientos nuevos para `autoscroll`** (después del editor de personajes, al hacer el matamarcianos):
- **trayectoria:** en línea recta, en curva, en picado o en formación, con los puntos editables en el editor de niveles;
- **torreta:** fija al fondo, se desplaza con él;
- **patrones de disparo:** apuntado, abanico, anillo y espiral (con parámetros: número de balas, ángulo, cadencia, velocidad);
- **oleadas:** un marcador en el nivel dice "en este punto del recorrido entran N enemigos de tal tipo con tal trayectoria".
- **Del género:** mejoras de arma, bombas, jefes con fases y multiplicador de puntuación (para más adelante).

**Cómo quedó `side` y `top` (hecho, rama `feature/view-types`).** `autoscroll` queda para el punto 8, con el matamarcianos. Cambios respecto a lo de arriba:
- **Suelos pisables:** grupo `floors` en `elements.json` (pradera, losas y tablones, de `gen-tiles.py`), celdas `"floor"` en `core/tilemap.lua`, sin colisión.
- **`Tilemap.move_top`:** sin gravedad, X y luego Y, y **solo chocan los pies** (la franja de abajo, tan alta como ancha es la caja), para que la cabeza pueda tapar la pared de detrás. Lo usan el jugador y el perseguidor (este, en `side`, con la caja entera). Las balas se paran en lo sólido en las dos vistas.
- **Una sola escena de juego**, `core/kit/scenes/level.lua`, según `view.mode`. Se completa con la meta o, si no hay meta, sin enemigos. El campo nuevo **`next`** encadena niveles conservando vidas y puntos.
- **Demos:** `demo_side` (con `next: demo_top`) y `demo_top` son niveles del editor. Se borraron `scenes/side.lua` y `scenes/top.lua`. El título lista los niveles del índice con su `name`.
- **Editor de niveles:** *Nuevo nivel…* pregunta la vista. La paleta `top` tiene Suelos y Paredes (sin pendientes ni plataformas). *Propiedades…* cambia la vista y el siguiente nivel.
- **Animaciones por vista** ("andar arriba/abajo"): hecho (rama `feature/view-anims`). En la vista desde arriba, las poses con dirección (`run_up`, `run_down`, `idle_up`, `idle_down`; `walk_up`... para el centinela, `chase_up`... para el perseguidor) se usan si el sprite las tiene (`Anim.pick`); si no, las de siempre, así que nada cambia sin dibujos nuevos. Lado: la de siempre, volteada. Personaje de ejemplo `explorador` (CC0, `tools/gen-tiles.py`). Pruebas: `test_view_anims.lua` y `view_anim_up` / `view_anim_down` / `view_anim_side` (`expect_anim`).
- **Pruebas:** Lua (`test_top.lua`), editor (`smoke_top`) y bot (`side_to_top` con `expect_level`, `top_debug`, `top_clear`). El bot va hacia el enemigo más cercano en `top`.

## N jugadores y fuego amigo (decidido; punto 1b, antes de los disparadores)

**Por qué tan pronto:** los disparadores ("cuando *un jugador* entre en la zona"), la cámara por pantallas, el mundo de salas, el sigilo ("¿te ve *alguien*?") y las cinemáticas dependen de cuántos jugadores haya. Hacerlo después obligaría a rehacerlos.

**El límite de Usagi:** `input.held(acción)` junta **todos** los mandos (y el teclado) en un solo jugador; no se puede saber qué mando se ha pulsado. Hay dos caminos, y se hacen los dos:
1. **Parche de Usagi** (`patches/usagi/`, como el de los trackers): `input.held(acción, n)` / `pressed` / `released` con un número de mando, y `input.gamepads()` (cuántos hay conectados). Se propone también a Usagi en Codeberg. Sin el parche, un juego exportado solo tiene un jugador con mando.
2. **Teclado repartido**, que funciona con el Usagi oficial: jugador 1 con flechas + Z/X/C, jugador 2 con W/A/S/D + J/K/L (`input.key_*`). Sirve para jugar dos en un teclado y para las pruebas.

**Diseño:**
- **Configuración del juego** (`data/game.json`, la misma del punto 4): `"players": {"max": 4, "friendly_fire": false, "shared_lives": false, "camera": "group"}`. El nivel puede sobrescribir `friendly_fire` (un nivel "todos contra todos").
- **Entrada:** `game/controls.lua` pasa a `Controls.read(slot)`, donde cada *slot* tiene su fuente: teclado 1, teclado 2 o mando n. Una pantalla "Pulsa un botón para unirte" en el título asigna fuentes a los slots. El bot de las pruebas puede manejar varios slots.
- **Estado:** `State.level.players = {...}` en lugar de `player`, y `State.stats.players[i]` (vidas y puntos de cada uno; con `shared_lives`, unas vidas para todos). Cada jugador elige personaje (un jugador puede ser Shaia y otro el conejo).
- **Inicio:** varios objetos `player` en el nivel (`"slot": 1..n`), o uno solo con los demás al lado. El editor de niveles pone un inicio por slot.
- **Cámara `group`:** encuadra a todos los jugadores (el centro de sus cajas). Si se separan más que la pantalla, el que se queda atrás se arrastra (estilo *New Super Mario Bros*) o se teletransporta junto a los demás. Alternativa a estudiar: pantalla partida, que Usagi no hace sola (habría que dibujar dos veces con dos cámaras y recortar).
- **Combate:**
  - las balas guardan quién las disparó (`from = "player:2"`);
  - con `friendly_fire` activo, las balas de un jugador hieren a los demás (nunca a quien la disparó);
  - los puntos son de quien mata;
  - el contacto entre jugadores no hace daño (y no se empujan, para no atascarse).
- **Enemigos:** apuntan al jugador **más cercano** (`ctx.players`).
- **Muerte:** sin vidas, un jugador queda fuera (o "fantasma" hasta el siguiente nivel) y la partida acaba cuando no queda nadie.
- **HUD:** un marcador por jugador, en las esquinas.
- **Pruebas:** Lua (enemigo apunta al más cercano; fuego amigo sí/no), editor (inicios por slot) y bot con 2 jugadores (con fuego amigo, el jugador 2 recibe daño de las balas del 1; sin él, no).
- **Documentación:** página para niños "Jugar con amigos".

**Cómo quedó la primera parte (hecho, rama `feature/n-players`).** Todo lo de arriba, salvo el parche de los mandos, que va en la rama siguiente. Detalles:
- `core/config.lua` (`data/game.json`) y `core/group.lua` (active, nearest, box, keep_on_screen, can_hurt), con pruebas en `test_group.lua`.
- **Fuentes de entrada:** `"any"`, `"keys1"` (flechas, `.` y `-`), `"keys2"` (WASD, F y G) y `"pad:N"`. `"any"` solo si juega una persona.
- **Pantalla de unirse** (`core/kit/scenes/join.lua`) entre el título y el nivel.
- **Cámara:** encuadra al grupo y arrastra al que se queda atrás. La pantalla partida queda como posible mejora.
- Enemigos al más cercano sin tocar las IA: `ctx.player` lo pone `Enemies.update_all`.
- Un jugador sin vidas queda fuera (`out`) hasta que acabe la partida. Los jugadores no se dañan al tocarse.
- **Editor:** *Inicio del jugador nº*.
- **Bot:** fuente `"idle"`, `players`, `expect_friendly_hits` y los escenarios `two_players_ff` / `two_players_no_ff` / `join_screen`.
- **Documentación:** `docs/tecnica/varios-jugadores.md` y `docs/mapachil/jugar-con-amigos.md`.

**El parche de los mandos (hecho, rama `feature/usagi-gamepads`).** `patches/usagi/v1.3.3/0002-input-per-gamepad.patch` añade `input.gamepads()` y el argumento opcional del número de mando en `input.held` / `pressed` / `released`, con pruebas de Rust, el README y `meta/usagi.lua` de Usagi. `game/controls.lua` ofrece `"pad:N"` si existe. La propuesta para Usagi está en `docs/tecnica/usagi/propuestas/usagi-input-per-gamepad.md`, pendiente de publicar. Falta probarlo con mandos de verdad.

## Segundo juego: `games/shmup` (después)

Un matamarcianos vertical estilo Toaplan, para demostrar que el core sirve para géneros distintos:
- pantalla vertical (por ejemplo, `game_width = 360`, `game_height = 640` en su `usagi.conf`);
- nivel `autoscroll` hacia arriba con parallax vertical, oleadas, torretas y patrones de disparo;
- una prueba de rendimiento con cientos de balas (`USAGI_VERBOSE=1` muestra el tiempo por fotograma);
- **dibujos:** hace falta un pack de naves (itch.io u OpenGameArt). Antes de usarlo, lee el fichero de licencias de assets (`docs/tecnica/licencias-de-assets.md`) y apúntalo allí.

**Cómo quedó la vista `autoscroll` (hecho, rama `feature/autoscroll`).** Ver docs/tecnica/autoscroll.md. Detalles:
- **Cámara:** modo `autoscroll` en `core/camera.lua` (avanza desde el principio del mundo; en el otro eje sigue al jugador; `cam.travel`; se para al final). La escena la mueve primero y suma su movimiento a los jugadores; después `Camera.keep_inside`. Si el borde empuja contra una pared, el jugador queda aplastado (`Player.crushed`) y pierde una vida.
- **Oleadas por distancia** (`cam.travel`), no por tiempo: así coinciden con el escenario aunque la cámara se pare. Disparador `scroll` (`distance`) y acción `scroll` (`speed`, 0 = parar).
- **Trayectorias en coordenadas de pantalla** (`core/paths.lua`), hechas para avanzar hacia arriba en (u, v) y giradas para las demás direcciones.
- **Patrones de disparo** en la clase base (`Enemy.shoot`, stats `shot_*`): cualquier IA puede disparar. IA nuevas `path` y `turret`.
- **Dificultad:** `shot_rate` y `shot_speed`.
- **Editor de personajes:** stats con `choices` (desplegable), vista `autoscroll` del jugador (`speed`, `focus_speed`) y `shot_count` / `shot_spread`.
- **Demo:** `demo_nave` (hacia la derecha, 90×12 baldosas) con avispa, abejorro, torreta y nodriza (cajas de color, sin dibujos).
- **Pruebas:** `test_autoscroll.lua`; bot `autoscroll_clear` y su contraprueba `autoscroll_hit`.
- **Editor de niveles (rama `feature/autoscroll-editor`):** vista Autoscroll en *Nuevo nivel…* y *Propiedades…* (dirección y velocidad), paleta con fondo, paredes y el pincel *Oleada*. La oleada se ve como la línea del borde de la pantalla cuando sale (se arrastra) y, elegida, el marco de esa pantalla con su trayectoria; Mayús + clic dibuja una a mano. Copia en Python de las trayectorias en `tools/levelmech.py`. El editor lee el tamaño de pantalla del `usagi.conf` del juego. Página para niños `docs/mapachil/naves.md`.
- **`games/shmup` (rama `feature/shmup`):** 360×640, sin código propio (su `game/controls.lua` devuelve el del kit: la entrada pasó a `core/kit/game/controls.lua`). Dibujos de `tools/gen-ships.py` (CC0). Título del juego en `game.json` (`info.title`). Pruebas por juego (`"game"` en el escenario, `fixtures-<juego>.json`), con `shmup_mision1` y la de rendimiento `shmup_balas` (opción `perf` del arnés: más de 1000 balas, ~3 ms de lógica por fotograma).

**Extras (hechos, stack `chore/unlicense` → `feature/map-marks` → `feature/coins-shops` → ...).** Marcas del jugador en el mapa (docs/tecnica/mapa.md, 3b) y monedas y tiendas (docs/tecnica/tiendas.md): el vendedor vende cualquier cosa que se pueda coger (`Pickups.give`), con precio y "una vez". Usar objetos: en la vista desde arriba con inventario, saltar pulsado cambia de objeto y mantenido (0,5 s) lo usa (`Inventory.press` / `Inventory.use`; docs/tecnica/sigilo.md, sección 11).

**Matamarcianos: mejoras, bombas, fases y multiplicador (hecho, rama `feature/shmup-extras`).** Ver docs/tecnica/autoscroll.md, sección 11. Objetos que sueltan los enemigos (stat `drop`, `g.drops`); nivel del arma (`power`, `max_power`: +2 balas por nivel, vuelve a 1 al perder una vida); bombas con el botón del mapa (`bombs`, `bomb_damage`); fases de jefe por stats (`phases`, `Enemy.check_phases`, para cualquier IA); multiplicador por derribar seguido (`score.chain`, `PlayerStats.add_kill`). Pruebas Lua y bot (bomba con contraprueba, fases, mejora).

**Empujar y aplastar (hecho, rama `feature/solids-push`).** `Physics.push` tras `Physics.carry`: un sólido con `push` (plataforma con `"push": true`; bloque mientras cae) saca al cuerpo por donde iba; si queda metido en algo (`Physics.blocked`), aplastado: el jugador pierde una vida (`p.crushed`), el enemigo muere. Opcional para no cambiar los niveles que ya había. Editor: casilla en el panel de la plataforma. Pruebas Lua y bot (`solids_crush` y su contraprueba).

**Herramientas compiladas (hecho, rama `feature/build-tools`; punto 10).** Un solo ejecutable con PyInstaller (`tools/usagi_tools.py` lleva el código de todas y ejecuta la que se pide, por argumento o por el nombre del enlace) en vez de uno por herramienta (Python, Pillow y Tk en cada uno: más de 300 MB). `spritelib.find_root()` encuentra el repositorio subiendo desde el ejecutable (o `USAGI_CORE_ROOT`). Nada lanza otros `.py` (el editor de mundos hornea las fuentes en el mismo proceso). `scripts/build-tools.sh` para Linux y macOS, `.ps1` para Windows (sin probar). Prueba en un contenedor de Fedora sin Python (`tests/build/`).

**Fuentes (hecho, rama `feature/fonts`; punto 9).** Ver docs/tecnica/fuentes.md. Usagi carga una sola `font.png`; las demás fuentes se hornean igual y se dibujan letra a letra desde `sprites.png` (`data/fonts.json`, mismo formato de medidas que Usagi). Todo el texto pasa por `core/text.lua` (tamaños sobre `font.scale`; `Text.column` para menús; el marcador y el cuadro de diálogo miden su alto). Fuentes compartidas en `fonts/` (monogram CC0, Silver CC BY 4.0, la de Usagi horneada para los editores). Editor de mundos (pestaña Juego) y vista previa de cinemáticas con las fuentes reales (`spritelib.BakedFont`). Pruebas: `test_text.lua`, `tests/sync/check_text.py`, editores y bot.

**Selector de música (hecho, rama `feature/music-selector`).** Ver docs/tecnica/musica-del-juego.md. `core/kit/game/music.lua` separa "lo que suena" de "la del nivel": la del nivel (campo `music`; sin él, sigue la que suena) la cambia también la acción `music` de un disparador; una cinemática solo cambia lo que suena y, al acabar, vuelve la del nivel. Título: `info.music` en `game.json`. Selectores en los editores de niveles (Propiedades y acción de disparador), cinemáticas (paso Música) y mundos (pestaña Juego); `spritelib.list_music()`. Pistas propias de demostración con `tools/gen-music.py`. Pruebas: `test_music.lua`, bot `music_title`, `music_level`, `shmup_music`, y los editores.

**Orden:** el editor de personajes (pasos 1-8) ya nace con `view` en los niveles y en los personajes (solo `side` y `top` implementados del todo). Después se hacen `autoscroll` y `games/shmup`.

## Disparadores, trampas y mecanismos (decidido; antes de las cinemáticas)

Un sistema general de **"cuando pase X, haz Y"** para los niveles: pinchos que salen al pasar por un sitio, una puerta que se abre al pisar un botón, un puente que desaparece, un enemigo que aparece, una cinemática que empieza... Las cinemáticas usan este mismo sistema; no tienen disparadores propios.

### Piezas del nivel

- **Mecanismos** (objetos con nombre y estado, colocados en el editor):

  | Mecanismo | Estados | Comportamiento |
  |---|---|---|
  | `spikes` (pinchos) | escondidos / fuera | fuera, hacen daño al tocarlos; animación de salir y entrar; pueden repetir con un ciclo (por ejemplo, 1 s fuera, 2 s dentro) |
  | `door` (puerta) | cerrada / abierta | cerrada, es sólida; al abrirse, se desliza hacia arriba (u otra dirección) o se desvanece |
  | `group` (grupo de baldosas) | visible / oculto | cualquier conjunto de baldosas que aparece o desaparece: puentes, muros secretos, suelos que se caen |
  | `button` (botón o palanca) | sin pulsar / pulsado | se activa al pisarlo, al dispararle o al pulsar una tecla delante |
  | `spawner` | — | hace aparecer un personaje (con un efecto) |

- **Disparadores** (*triggers*): una **zona** (rectángulo dibujado en el editor) o un evento, con una **condición**:
  - el jugador entra en la zona;
  - se pulsa un botón;
  - mueren todos los enemigos (de una zona o del nivel);
  - pasa un tiempo;
  - el jugador lleva una llave (cuando haya objetos recogibles).
- **Acciones** de un disparador, en orden y con **retardo** opcional:
  - cambiar el estado de un mecanismo (`open`, `close`, `toggle`, `show`, `hide`, `extend`, `retract`);
  - hacer aparecer un personaje (`spawn`);
  - `cutscene` (reproducir una cinemática);
  - `sfx`, `music`, `shake`, `flash`;
  - cambiar la iluminación (por ejemplo, apagar las luces);
  - `reveal` (avisar al jugador de lo que ha pasado), con un **modo** a elegir, porque lo que cambia puede estar lejos, delante o detrás:

    | Modo | Qué hace | Cuándo usarlo |
    |---|---|---|
    | `none` | nada | trampas que se ven en el momento |
    | `pan` | la cámara viaja hasta el mecanismo, se queda N segundos y vuelve (el juego se pausa) | el mecanismo está cerca, a una o dos pantallas |
    | `cut` | corte directo al mecanismo N segundos y vuelta (el juego se pausa) | está lejos; no tiene sentido un viaje largo |
    | `indicator` | una flecha en el borde de la pantalla que apunta hacia el mecanismo durante N segundos, con un sonido | está muy lejos o en otra sala: el jugador sigue jugando y sabe hacia dónde ir |
    | `map` | se marca en el mapa (modo backtracking) | mundos grandes: "algo ha cambiado en esta sala" |

    Por defecto, `auto`: `pan` si está a menos de dos pantallas, `indicator` si está más lejos y `map` si está en otra sala.
- **Opciones del disparador:** una vez o cada vez; activo desde el principio o activado por otro disparador.

```json
"mechanisms": [
  { "id": "puerta_1", "type": "door", "tiles": [[40,8],[40,9]], "state": "closed", "open": "slide_up" },
  { "id": "pinchos_1", "type": "spikes", "x": 30, "y": 9, "length": 3, "state": "hidden" }
],
"triggers": [
  { "id": "t1", "zone": [28, 6, 2, 4], "when": "player_enters", "once": true,
    "do": [ { "action": "extend", "target": "pinchos_1", "delay": 0.3 },
            { "action": "sfx", "name": "trap" } ] },
  { "id": "t2", "when": "button", "button": "boton_1",
    "do": [ { "action": "open", "target": "puerta_1" },
            { "action": "reveal", "target": "puerta_1", "mode": "auto", "time": 1.0 } ] }
]
```

### En el juego

- **`core/triggers.lua`:** evalúa las condiciones en cada fotograma, ejecuta las acciones con su retardo y lleva el estado (qué disparadores ya saltaron, estado de cada mecanismo) como datos en `State`.
- **`core/mechanisms.lua`:** cada tipo de mecanismo con sus estados, animación y colisión.
- **Baldosas que cambian en vivo:** `Tilemap.set(tm, x, y, cell)` y `Tilemap.clear(...)`, que recalculan el autotiling de alrededor. Las puertas y los grupos ocultos simplemente quitan y ponen sus celdas.
- **Daño por zona:** un nuevo tipo de celda o zona, `hazard`, que llama a `Player.hurt` (también lo usarán la lava, el agua profunda...).
- **Plataformas que se mueven y bloques que caen:** apuntados en la hoja de ruta como punto propio (ver la sección "Sólidos que se mueven").
- **Dibujos:** los pinchos, la puerta y el botón se generan con `tools/gen-tiles.py` (CC0), con varios fotogramas para sus animaciones.

### En el editor de niveles

- **Pincel "Mecanismos":** pinchos (se arrastran para hacerlos más largos), puerta, botón, spawner y "convertir en grupo" (se seleccionan baldosas ya pintadas). Cada mecanismo tiene un nombre, editable y generado automáticamente (`puerta_1`).
- **Pincel "Disparadores":** se dibuja la zona arrastrando.
- **Panel del disparador seleccionado:** condición, una vez o cada vez, y una lista de acciones (añadir, quitar, reordenar; destino, acción y retardo en desplegables).
- **Cables, al estilo Mario Maker:** las conexiones disparador → mecanismo se dibujan como flechas en el editor, para ver de un vistazo qué activa qué.
- **Vista previa:** un botón "probar este disparador" que enseña en el editor el estado final de los mecanismos (la puerta abierta, los pinchos fuera).

### Debug y pruebas

- **Modo debug:** se dibujan las zonas de los disparadores (y si ya han saltado) y el estado de cada mecanismo.
- **Pruebas de Lua:** disparadores, retardos, "una vez", condiciones y celdas que aparecen y desaparecen (con la colisión al día).
- **Escenario de juego:** el bot pisa un botón, se abre una puerta y llega a la meta pasando por ella. Otro escenario: unos pinchos salen al pasar y le quitan una vida (y en modo invencible no).
- **Prueba del editor:** crear una puerta, un botón y su disparador, conectarlos y guardar.
- **Guía para niños:** "Trampas y puertas secretas".

**Cómo quedó (hecho, rama `feature/triggers`).** Ver [disparadores.md](disparadores.md). Cambios respecto a lo de arriba:
- **Dibujos con primitivas,** no con `gen-tiles.py`: puertas, pinchos y botones se dibujan con `rect_fill` y `tri_fill`, como las sombras. No ocupan sitio en `sprites.png` y se animan sin fotogramas.
- **`hazard`** no es un tipo de celda: es una lista de cajas que da `Mechanisms.hazards` (los pinchos fuera). La lava o el agua podrán sumarse ahí.
- **Botones:** se pulsan al pisarlos o al dispararles (`press`) y se quedan pulsados. "Pulsar una tecla delante" queda para cuando haya acciones de interacción.
- **Condición "lleva una llave"** y **reveal `map`:** cuando existan los objetos recogibles y el mapa (punto 4). **Acciones `cutscene` y de iluminación:** con los puntos 6 y 7. Por ahora avisan por la consola.
- **Varios jugadores:** "un jugador entra" es cualquiera de los activos.
- **Editor:** el código va en `tools/levelmech.py`, con un panel a la derecha.
- **Arreglo de paso en el editor:** la rejilla y lo semitransparente se dibujan en una capa aparte. ImageDraw no mezcla sobre RGBA y en pantalla salían oscuros.

## Mundo de salas, mapa y cámara por pantallas (decidido; independiente del backtracking)

Tres piezas generales, útiles en cualquier juego. El backtracking (sección siguiente) se construye encima de ellas.

### 1. Mapa del nivel (minimapa)

- **Se genera solo** a partir del mapa de baldosas: cada baldosa sólida es un píxel (o un bloque de 2×2) en un color según el tipo. Se dibuja en una esquina o como pantalla completa (tecla del mapa).
- **Niebla de exploración** opcional: solo se ve lo que el jugador ha tenido en pantalla. Se guarda como datos (una cuadrícula de zonas visitadas) en `State`.
- **Marcas:** el jugador, la meta, los puntos de guardado, las puertas y lo marcado por la acción `reveal` en modo `map`.
- Por nivel: `"map": { "enabled": true, "fog": true, "minimap": "corner" | "off" }`.
- **`core/map.lua`:** generar la imagen del mapa (una sola vez por nivel; las baldosas que cambian la actualizan), niebla y dibujo.

### 1b. Mapa completo y cómo se consigue

Además del minimapa, un **mapa completo** a pantalla completa, que se abre con un botón y en el que se puede desplazar y hacer zoom. Muestra el nivel, o el mundo de salas, con marcas y una leyenda.

**Cómo se consigue** (configurable, porque cada juego lo hace de una manera):

| Modo | Cómo funciona | Ejemplo |
|---|---|---|
| `always` | se ve entero desde el principio | juegos sencillos |
| `explore` | se dibuja solo lo que has visitado (niebla) | muchos metroidvania |
| `item` | no se ve nada de una zona hasta conseguir su **objeto "mapa"**, que se encuentra o se **compra**; entonces se ve la zona entera | Zelda (el mapa de cada mazmorra) |
| `item+explore` | hace falta el mapa de la zona, y además solo se dibuja con detalle lo que has visitado | Hollow Knight |

**Opciones:**
- **Cuándo se actualiza:** `realtime` (al momento) o `rest` (solo al descansar en un punto de guardado, como en Hollow Knight, donde las salas nuevas se apuntan al sentarse en un banco).
- **Brújula:** un objeto que hace que tu posición se vea en el mapa (sin él, el mapa no te marca).
- **Marcas que pone el jugador:** opcional, como los alfileres de Hollow Knight.

**Dónde se configura:**
- **Reglas del juego** → `src/data/game.json`, editable en una **pestaña "Juego"** del editor de mundos: botón del mapa, modo, actualización, brújula y si hay minimapa. La configuración general del juego (título, dificultad por defecto, vidas...) también vivirá ahí.
- **Qué hay en cada sitio** → **editor de mundos**: cada sala pertenece a una **zona** (con nombre y color en el mapa). **Editor de niveles**: el objeto "mapa de la zona X" (en el suelo o en un vendedor), los puntos de guardado y, en modo `explore`, si una sala cuenta como visitada solo al entrar o por partes (rejilla de "visto").
- **Tiendas y vendedores:** el mapa comprado necesita **monedas** y un **vendedor** (un personaje con una lista de objetos y precios, que se abre al acercarte y pulsar un botón). Se apunta como parte del inventario, junto a los objetos del sigilo.

**Estado** (en `State.world` y en el guardado): zonas con mapa, zonas y salas visitadas, rejilla de "visto" por sala, marcas del jugador y si tienes la brújula.

**Pruebas:** en cada modo, lo que se ve antes y después de conseguir el mapa y de explorar. Con `rest`, lo nuevo no aparece hasta descansar.

### 2. Mundo de salas

- Un **mundo** son salas (niveles) conectadas por **salidas** (bordes o puertas) con **entradas** con nombre, como en el formato descrito en el backtracking. Lo usan un Zelda (pantallas de la vista desde arriba), un metroidvania o un juego lineal dividido en zonas.
- El **mapa del mundo** dibuja las salas en su rejilla, marcando las visitadas y dónde estás. En un Zelda, cada sala es una pantalla de la rejilla.
- **Transiciones** al cambiar de sala: fundido, desplazamiento (la pantalla vieja sale y entra la nueva, típico de Zelda) o corte.
- **`core/world.lua`** (cargar el mundo y cambiar de sala) y **editor de mundos** (salas en una rejilla, conectadas con flechas).

### 3. Cámara por pantallas

- Modo de cámara nuevo: `"camera": { "mode": "screens" }` en el nivel. La cámara se divide en rejillas del tamaño de la pantalla (640×360). Se queda quieta mientras el jugador está en la misma pantalla y, al cruzar el borde, **se desliza** a la siguiente (pausando un momento el juego, como en Zelda).
- Se combina con cualquier vista (`top` para un Zelda, `side` para un plataformas por pantallas) y con un nivel grande o con un mundo de salas.
- `core/camera.lua`: modo `screens`, con la duración del deslizamiento configurable.

**Pruebas:**
- Lua: generar el minimapa, la niebla y la cámara por pantallas (en qué pantalla está, cuándo empieza el deslizamiento).
- Escenario de juego: un nivel de la vista desde arriba con cámara por pantallas en el que el bot cruza dos pantallas, con una captura en mitad del deslizamiento.
- Editor de mundos: crear y conectar salas.

**Cómo quedó la cámara por pantallas (hecho, rama `feature/screen-camera`).**
- `core/camera.lua`, modo `screens`: `Camera.screen_of`, `Camera.sliding` y un deslizamiento lineal de `slide_time`.
- La vista pasa a `cam.view`, aparte del modo de la cámara: el dibujo y el debug miran la vista.
- **Escena:** pausa mientras se desliza. Con varios jugadores no se les sujeta a la pantalla, para que puedan cruzar.
- **Editor:** *Cámara* en Propiedades y la rejilla de pantallas.
- **Pruebas:** Lua (`test_camera.lua`) y bot (`screen_camera`, con captura a mitad del deslizamiento).

**Cómo quedó el mapa del nivel (hecho, rama `feature/level-map`).** Ver [mapa.md](mapa.md).
- `core/map.lua` y `core/kit/game/level_map.lua`. Modos `always`, `explore`, `item` e `item+explore`; actualización `realtime` o `rest`; brújula; minimapa y mapa completo con BTN3.
- **Objetos nuevos:** mapa, brújula y banco, con dibujos CC0. `Level.draw_objects` dibuja los objetos en el juego; de paso arregla la meta, que antes no se veía.
- **Queda para el mundo de salas (4c):** las zonas (cada una con su mapa), el mapa del mundo y el reveal `map` "en otra sala".
- **Quedan para el inventario:** las marcas que pone el jugador, las tiendas y vendedores, y comprar el mapa con monedas.

**Cómo quedó el mundo de salas (hecho, rama `feature/world`).** Ver [mundos.md](mundos.md).
- `core/world.lua`, `core/kit/game/world_play.lua`, editor de mundos (`tools/world-editor.py`, con la pestaña "Juego") y entradas y salidas por zona en el editor de niveles.
- **Salidas por los bordes:** van en el mundo. Sin entrada, se llega por el borde contrario a la misma altura.
- **Transiciones:** `slide`, `fade` y `cut`.
- **El mapa grande es el del mundo,** y el objeto Mapa vale por zona.
- **Las salas no se completan por quedarse sin enemigos.**
- **Mundo de ejemplo:** `demo_mundo`.
- **La persistencia** (el mundo recuerda), las habilidades y el guardado quedan para el punto 5.

**Ejemplo para probarlo todo:** un pequeño **Zelda** (`games/zelda_poc`, vista desde arriba, cámara por pantallas, mundo de salas, mapa con niebla). Necesita dibujos de vista cenital (Shaia está dibujada de lado; vale para una prueba, pero para un juego de verdad habría que buscar un pack con las cuatro direcciones).

**Cómo quedó el ejemplo (decisión, rama `feature/zelda-demo`).** No se hace un juego aparte (`games/zelda_poc`), sino un **mundo de demostración dentro de `game_poc`**: `demo_zelda` (ver [mundos.md](mundos.md)).
- **Por qué:** un segundo juego tendría que copiar todo el código de juego de `game_poc` (jugador, enemigos, combate, escenas, mapa, mundos: unas 3000 líneas). Usagi no carga código de fuera de la carpeta del juego, y ese código no está en `core/`. Duplicarlo sería arrastrar una mala decisión.
- **El momento de un segundo juego es el punto 8** (`games/shmup`): entonces se decide qué parte del código de juego pasa a `core/` para que la compartan los dos.

## Modo backtracking (metroidvania) (decidido)

Un **modo de juego** que usa el mundo de salas y el mapa (sección anterior) y les añade la **persistencia** (el mundo recuerda), las **mejoras que abren caminos** y los **puntos de guardado**. Estilo Metroid, Castlevania: Symphony of the Night o Hollow Knight.

- **Mundo = salas conectadas.** Cada sala es un nivel del editor. Sus **salidas** (los bordes de la sala o puertas) llevan a otra sala y a un punto de entrada concreto. Al cruzar una salida hay una transición: fundido o desplazamiento de pantalla.
- **El mundo recuerda.** Una puerta abierta sigue abierta al volver. Un objeto recogido no reaparece y un jefe vencido no vuelve. Los enemigos normales sí reaparecen al volver a entrar en la sala (configurable por personaje).
- **Habilidades que abren caminos.** Recoger una mejora (doble salto, disparo, deslizarse, una llave de color...) activa ese control del personaje (pestaña Controles del editor de personajes). Las salas tienen obstáculos que solo se pasan con cierta habilidad: el mundo se recorre varias veces y cada vuelta llega más lejos.
- **Mapa** (pantalla aparte o esquina): las salas visitadas, dónde estás, salidas sin explorar y marcas (`reveal` en modo `map`).
- **Puntos de guardado:** un objeto del nivel. Al tocarlo se guarda la partida (`usagi.save`): sala, posición, habilidades y estado del mundo. Al morir se vuelve al último.

```json
// data/worlds/<mundo>.json
{ "name": "La mazmorra", "start": { "room": "entrada", "entry": "inicio" },
  "rooms": { "entrada": { "level": "entrada", "map": [0, 0, 2, 1] },
             "pasillo": { "level": "pasillo", "map": [2, 0, 3, 1] } } }
// en la sala (nivel):
"entries": [ { "id": "inicio", "x": 64, "y": 320 } ],
"exits":   [ { "edge": "right", "to": "pasillo", "entry": "desde_entrada" },
             { "door": "puerta_norte", "to": "torre", "entry": "abajo" } ]
```

`map` es la posición y el tamaño de la sala en la rejilla del mapa del mundo.

**Estado del mundo** (en `State.world` y en el guardado): salas visitadas, mecanismos persistentes (`"persistent": true`), objetos recogidos, habilidades obtenidas, jefes vencidos y último punto de guardado.

**Piezas:**
- **`core/world.lua`:** cargar el mundo, cambiar de sala con transición, y guardar y cargar el estado persistente.
- **Objetos nuevos en el editor de niveles:** entrada, salida, punto de guardado y mejora.
- **Escena `map`.**
- **Editor de mundos** (`tools/world-editor.py` o una pestaña del editor de niveles): salas como rectángulos en una rejilla, conectadas con flechas. Avisa de las salidas sin conectar y de las salas inalcanzables.
- **Cámara** limitada a la sala.
- **Personajes:** opción "reaparece al volver a la sala".

**Pruebas:**
- Lua: cambio de sala, persistencia y habilidades.
- Escenario con un **bot de ruta** (secuencia de intenciones): ir a la sala B, pulsar un botón, volver a A y pasar por la puerta.
- Prueba del editor de mundos.
- Guía para niños: "Haz un mundo para explorar".

**Cómo quedó (hecho, rama `feature/metroidvania`).** Ver [metroidvania.md](metroidvania.md).
- Memoria por sala: mecanismos persistentes, objetos cogidos y enemigos que no reaparecen. Acciones a distancia `"sala:id"`.
- Habilidades `locked` con mejoras y llaves (puertas con cerradura).
- Puntos de guardado con `usagi.save`, volver al último al perder todas las vidas, y *Continuar* en el título.
- Mundo de ejemplo `demo_metroid`.
- Bot de ruta y escenarios con contrapruebas.
- **Cambios respecto a lo de arriba:**
  - no hay escena `map` aparte: el mapa del mundo es el mapa grande (BTN3);
  - las "salidas sin explorar" en el mapa y la marca `reveal` `map` en otra sala quedan para más adelante;
  - la puntuación vuelve a cero al volver a un punto de guardado (la partida guardada es el mundo, no los puntos).

## Sólidos que se mueven: plataformas móviles y bloques que caen (apuntado)

- **Plataformas que se mueven:** recorren un camino de puntos (ida y vuelta, en bucle o al pisarlas) y **llevan encima** al jugador y a los enemigos. Si se mueven en vertical u horizontal, el pasajero se mueve con ellas.
- **Bloques que caen:** tiemblan un momento al pisarlos y caen; reaparecen al cabo de un rato (opcional).
- **Física:** un tipo nuevo de "sólido que se mueve" en `core/physics.lua` y `core/tilemap.lua`:
  - se mueve antes que los personajes;
  - arrastra a los que están encima (se detecta por el contacto de los pies);
  - empuja a los que tiene delante;
  - si aplasta a uno contra una pared, decide qué pasa (daño o pararse).
- **Editor:** un mecanismo nuevo, con el camino dibujado con puntos, la velocidad y la espera en cada punto. Se puede activar con un disparador ("cuando pises el botón, la plataforma empieza a moverse").
- **Pruebas:** el jugador se queda encima de una plataforma que se mueve en horizontal y en vertical, no la atraviesa al bajar rápido, y un bloque cae al pisarlo.

**Cómo quedó (hecho, rama `feature/moving-solids`).** Ver [disparadores.md](disparadores.md), sección 2b.
- Mecanismos `platform` y `falling` (en `core/mechanisms.lua`) y física en `core/physics.lua`: `level.solids`, `Physics.carry`, aterrizaje barrido y `solid_below`.
- **Cambio respecto a lo de arriba:** de momento solo se pisan desde arriba. **No empujan de lado ni aplastan** (eso pide sólidos por todos los lados y decidir qué pasa al aplastar). Queda apuntado.
- **Editor:** pinceles nuevos, camino con Mayús + clic y quitar puntos en el panel.
- **Pruebas:** Lua (`test_solids.lua`), editor, y bot (`platform_ride`, `falling_block`).

## Sigilo (estilo Metal Gear) (apuntado)

Sobre la vista desde arriba, la cámara por pantallas, el mundo de salas, el mapa, los disparadores (puertas con tarjeta) y las cinemáticas (conversaciones por radio con retratos), el sigilo añade:

- **Rutas de patrulla:** los enemigos recorren una lista de puntos, con espera y dirección en cada uno. Se dibujan en el editor de niveles con puntos unidos (como las plataformas que se mueven).
- **Cono de visión en las 4 u 8 direcciones**, con distancia y apertura. La **línea de visión se corta con las paredes** (un rayo contra el mapa de baldosas: `Tilemap.ray`). El modo debug ya tiene "visión de enemigos": se extiende al cono.
- **Fases de alarma globales:**
  - **normal;**
  - **alerta ("!"):** todos los guardias van hacia ti, aparecen refuerzos y suena una música propia;
  - **evasión:** te buscan donde te vieron por última vez, con un contador;
  - **vuelta a normal.**

  Son datos en `State`, se configuran por nivel y las ve el modo debug.
- **Ruido:** disparar o correr hace ruido en un radio; los guardias que lo oyen van a investigar.
- **Esconderse:** zonas (hierba alta, cajas) en las que no se te ve si no te mueves.
- **Inventario y equipo:** objetos que se recogen (tarjetas de nivel 1, 2, 3, raciones...) y se eligen. Las puertas piden una tarjeta (condición de disparador "lleva X").
- **Comportamiento nuevo** en el catálogo: `sentinel` (centinela), con ruta, cono, reacción al ruido y fases de alarma, configurable en el editor de personajes.
- **Pruebas:** con la línea de visión cortada por una pared, el guardia no te ve; las fases de alarma cambian con sus tiempos; un escenario de juego en el que el bot pasa por detrás de un guardia sin ser visto (y otro en el que le ven y salta la alerta).
- **Ejemplo:** `games/stealth_poc`, o una parte de `games/zelda_poc`.

**Cómo quedó (hecho, rama `feature/stealth`).** Ver [sigilo.md](sigilo.md).
- `core/stealth.lua` y `Tilemap.ray`.
- Comportamiento `sentinel`: ruta, cono, ruido y alarma del nivel.
- Hierba alta que esconde. Tarjetas y raciones. Condiciones de disparador `alarm` y `requires`.
- Rutas en el editor con Ctrl + clic. Nivel de ejemplo `demo_sigilo`.
- Escenarios en parejas con contraprueba.
- **Lo que quedaba (hecho, rama `feature/stealth-extras`):**
  - inventario con objeto equipado (`core/kit/game/inventory.lua`);
  - música de alerta (`stealth.alert_music`);
  - buscar camino (`core/pathfind.lua`, con el tamaño de quien camina);
  - llamadas por radio (cinemáticas con `"style": "radio"`).

## Cinemáticas y diálogos (decidido; después del editor de personajes)

Al llegar a cierto punto de un nivel (o al empezar o terminar), el juego se detiene y se reproduce una **cinemática**: retratos grandes de los personajes hablando cada uno desde un lado de la pantalla, cuadros de texto, ilustraciones a pantalla completa, animaciones, música propia y transiciones. Sirve para la presentación de un jefe ("¡No pasarás!"), los diálogos de un RPG o la secuencia de "¡Nivel superado!".

**Material disponible:** `shaia_ver06_01/` (ahora en `games/game_poc/assets/licensed/picopico/`) trae 18 **caras** de Shaia de 64×64 (expresiones: retratos de diálogo, ampliados ×3 o ×4) y 4 **ilustraciones** de 640×360 (justo la pantalla del juego). Licencia: lee el fichero de licencias de assets (`docs/tecnica/licencias-de-assets.md`); se empaquetan en `sprites.png`.

### Formato: `src/data/cutscenes/<id>.json`

Una lista de **pasos** que se ejecutan en orden:

```json
{ "id": "jefe_esqueleto", "music": "jefe", "steps": [
  { "do": "fade_out", "time": 0.5 },
  { "do": "letterbox", "on": true },
  { "do": "portrait", "side": "left", "image": "shaia_face_03", "name": "Shaia" },
  { "do": "say", "side": "left", "text": "¿Quién anda ahí?" },
  { "do": "portrait", "side": "right", "image": "esqueleto_face", "name": "Rey Esqueleto" },
  { "do": "say", "side": "right", "text": "¡Nadie sale vivo de mi mazmorra!" },
  { "do": "shake", "time": 0.4, "intensity": 4 },
  { "do": "illustration", "image": "shaia_illust_02", "time": 2 },
  { "do": "fade_in", "time": 0.5 },
  { "do": "music", "track": "jefe", "loop": true },
  { "do": "end" }
]}
```

**Pasos previstos:**
- **Texto:**
  - `say`: cuadro de texto con el nombre de quien habla, letra a letra y con sonido; espera a que se pulse un botón (o `auto` segundos);
  - `portrait`: retrato a la izquierda o a la derecha; quien no habla se ve más oscuro.
- **Imagen y pantalla:**
  - `illustration`: imagen a pantalla completa;
  - `fade_in` / `fade_out`, `letterbox` (bandas negras de cine), `shake` y `flash` (los efectos de Usagi);
  - `title`: texto grande en el centro ("¡NIVEL SUPERADO!", "JEFE FINAL").
- **Sonido:** `music` (cambiar o parar la música) y `sfx`.
- **Personajes:** `move` (mover un personaje del nivel a un punto, con su animación), `anim` (cambiar su animación) y `face` (girarlo).
- **Control:** `camera` (llevar la cámara a un punto o personaje), `wait` y `end`.

### Cuándo se disparan

- **Disparadores:** la acción `cutscene` del sistema de disparadores (ver la sección anterior).
- **Del nivel:** `"on_start"` (al empezar) y `"on_finish"` (al tocar la meta, antes de pasar a la escena de resultado) en el JSON del nivel.
- **De un personaje:** `"intro"` en un jefe (al aparecer en pantalla) y `"defeat"` (al morir).

### Piezas

- **`core/cutscene.lua`:** reproductor de pasos, genérico y basado en datos. Mientras se reproduce, la escena no actualiza a los enemigos y el jugador recibe `Controls.none()`. Su estado es solo datos en `State` (paso actual y tiempo), para que funcione la recarga en vivo.
- **Nuevo tipo de recurso, "imágenes"** (retratos e ilustraciones): `assets/images.json`, empaquetadas en `sprites.png` como los decorados (dibujadas con `gfx.sspr`), con escala.
- **Texto:** la fuente de Usagi (5×7, a escala 2) cubre las tildes y la ñ. Para los diálogos se puede cocer una fuente más bonita con `usagi font bake`.
- **Música:** un `.ogg` por cinemática en `src/music/`. Hacen falta pistas propias (por ejemplo, hechas con 1BITDRAGON) o de terceros; en ese caso, lee el fichero de licencias de assets (`docs/tecnica/licencias-de-assets.md`) y apúntalas allí.
- **Editor:** `tools/cutscene-editor.py`, con la lista de pasos (añadir, quitar, reordenar), un formulario por paso y una **vista previa** que reproduce la cinemática en el propio editor (retratos, texto letra a letra, fundidos). El disparador se coloca en el editor de niveles y se elige su cinemática de una lista.
- **Pruebas:** escenario de juego que entra en un disparador y comprueba que se reproduce la cinemática y que el control vuelve al jugador al terminar; prueba de humo del editor de cinemáticas.
- **Guía para niños:** página "Haz que los personajes hablen".

**Cómo quedó (hecho, rama `feature/cutscenes`).** Ver [cinematicas.md](cinematicas.md).
- `core/cutscene.lua`, `core/kit/game/cutscene_play.lua`, `assets/images.json` (empaquetado en `sprites.png`) y el editor de cinemáticas con vista previa.
- Se lanzan con disparadores, `on_start` y `on_finish`, e `intro` y `defeat`. Nivel de ejemplo `demo_cinematica`.
- **Cambios respecto a lo de arriba:**
  - retratos e ilustración CC0 propios para el repositorio y la guía (las caras de Shaia solo en local);
  - la vista previa del editor usa un simulador en Python;
  - no se ha cocido una fuente propia: la de Usagi tiene tildes, y la fuente personalizable es el punto 9;
  - la animación de un personaje durante la cinemática (paso `anim`) queda para cuando haga falta.

**Orden general:** ver `docs/tecnica/hoja-de-ruta.md`.
