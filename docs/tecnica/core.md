# El core de usagi-core

`core/` es la **librería Lua común a todos los juegos**: física, cámara, niveles, personajes, mapa, sigilo, cinemáticas... Lo que no es de un juego concreto. Esta página es el mapa: qué módulos hay, qué hace cada uno y dónde se explica en detalle.

Para lo que es del motor (las funciones `gfx.*`, `input.*`, `sfx.*`...), mira la [referencia de Usagi](usagi/usagi-reference.md).

## Cómo se usa

Usagi no puede cargar código de fuera de la carpeta del juego. Por eso `core/` se **copia** dentro de cada juego, en `games/<juego>/src/core/`:
- `tools/sync-core.sh` hace la copia;
- `tools/dev.sh` la hace al arrancar y cada medio segundo mientras juegas;
- `tools/export.py` la hace antes de exportar.

La copia está en `.gitignore`: **se edita solo `core/`**, nunca la copia. En el juego, un módulo se carga con `require("core.<módulo>")`, por ejemplo `require("core.physics")`.

`core/` tiene dos partes:
- **`core/*.lua`**: piezas sueltas que no saben nada de jugadores ni enemigos. Por ejemplo, la física mueve "un cuerpo".
- **`core/kit/`**: el **código de juego** compartido, con el jugador, los enemigos, las escenas y las reglas. Usa las piezas de `core/`. Un juego nuevo (`tools/new-game.py`) es casi solo datos más el kit. Ver [kit.md](kit.md).

Las reglas de la arquitectura (estado en `State`, instancias como datos planos, recarga en vivo...) están en [CLAUDE.md](../../CLAUDE.md), "Reglas de esta arquitectura".

## Los módulos de `core/`

### El mundo y la física

| Módulo | Qué hace | Se explica en |
|---|---|---|
| `physics.lua` | `Physics.step(cuerpo, nivel, dt)`: gravedad, plataformas, sólidos que se mueven (`carry`, `push`) | [fisicas-y-colisiones.md](fisicas-y-colisiones.md) |
| `platformer.lua` | el movimiento de plataformas: correr con aceleración, salto variable, coyote time, doble salto | [fisicas-y-colisiones.md](fisicas-y-colisiones.md) |
| `tilemap.lua` | el mapa de baldosas: sólidas, de un sentido, pendientes, suelos; autotiling; cambiar baldosas en vivo; moverse por él | [niveles.md](niveles.md) |
| `level.lua` | cargar un nivel del editor y dibujar su fondo, decorados y baldosas | [niveles.md](niveles.md) |
| `parallax.lua` | capas de fondo que se mueven más despacio que el mundo | [niveles.md](niveles.md) |
| `camera.lua` | la cámara: sigue al jugador, por pantallas, fija o avanzando sola (autoscroll); `Camera.sx/sy` pasan del mundo a la pantalla | [fisicas-y-colisiones.md](fisicas-y-colisiones.md), [autoscroll.md](autoscroll.md) |
| `world.lua` | mundos de salas: niveles conectados por salidas, transiciones, memoria de las salas | [mundos.md](mundos.md), [metroidvania.md](metroidvania.md) |
| `map.lua` | el mapa del nivel: rejilla, niebla, minimapa y mapa completo, marcas | [mapa.md](mapa.md) |
| `pathfind.lua` | buscar camino (A*) para que un enemigo rodee las paredes | [ia-enemigos.md](ia-enemigos.md) |

### Personajes y dibujo

| Módulo | Qué hace | Se explica en |
|---|---|---|
| `characters.lua` | los personajes del editor: su física por vista, sus stats y sus vidas | [ia-enemigos.md](ia-enemigos.md) |
| `class.lua` | herencia mínima para las clases de comportamiento (`class.new(base)`) | [ia-enemigos.md](ia-enemigos.md) |
| `anim.lua` | las animaciones de los sprites; elegir la de cada dirección en la vista desde arriba | [sprites-y-animacion.md](sprites-y-animacion.md) |
| `shadow.lua` | sombras automáticas bajo los pies | [sprites-y-animacion.md](sprites-y-animacion.md) |
| `text.lua` | todo el texto: dibujar, medir, partir en líneas, tamaños, la fuente del juego | [fuentes.md](fuentes.md) |
| `lighting.lua` | la iluminación: ambientes, luces y el shader (`core/shaders/`) | [iluminacion.md](iluminacion.md) |
| `group.lua` | varios jugadores: el más cercano, el encuadre de la cámara, el fuego amigo | [varios-jugadores.md](varios-jugadores.md) |

### Lo que pasa en el nivel

| Módulo | Qué hace | Se explica en |
|---|---|---|
| `mechanisms.lua` | puertas, pinchos, botones, grupos de baldosas, spawners, plataformas que se mueven, bloques que caen | [disparadores.md](disparadores.md) |
| `triggers.lua` | los disparadores: "cuando pase X, haz Y" | [disparadores.md](disparadores.md) |
| `reveal.lua` | "mira lo que ha pasado": la cámara enseña lo que ha cambiado | [disparadores.md](disparadores.md) |
| `cutscene.lua` | las cinemáticas: diálogos, retratos, ilustraciones, títulos, cámara | [cinematicas.md](cinematicas.md) |
| `stealth.lua` | el sigilo: conos de visión, paredes que tapan, esconderse, la alarma | [sigilo.md](sigilo.md) |
| `paths.lua` | las trayectorias de los enemigos de los matamarcianos | [autoscroll.md](autoscroll.md) |
| `patterns.lua` | los patrones de disparo: en abanico, en anillo, en espiral... | [autoscroll.md](autoscroll.md) |
| `waves.lua` | las oleadas de los matamarcianos | [autoscroll.md](autoscroll.md) |

### Configuración y desarrollo

| Módulo | Qué hace | Se explica en |
|---|---|---|
| `config.lua` | `data/game.json`, con sus valores por defecto: jugadores, mapa, letras, puntos; `Config.px(n)`, la escala de los tamaños fijos (×3 a 1080p) | [kit.md](kit.md), [fuentes.md](fuentes.md) |
| `debug.lua` | el modo debug (F1): cajas, coordenadas, estados; sus opciones (F2) | [herramientas.md](herramientas.md), "tools/dev.sh" |

## El kit: `core/kit/`

| Carpeta | Qué hay |
|---|---|
| `core/kit/scenes/` | las escenas: el título, unirse (varios jugadores), el nivel (la escena de juego) y el resultado |
| `core/kit/entities/` | el jugador, las balas y los enemigos (una clase por IA: caminante, volador, perseguidor, guardia, centinela, torreta...) |
| `core/kit/game/` | las reglas: controles, combate, marcador, vidas y puntos, objetos, tienda, inventario, mapa en la escena, mundos, cinemáticas, música, dificultad, el título del nivel |

Cada archivo está explicado en [kit.md](kit.md).

## Lo que debe coincidir en Lua y en Python

Algunas cosas del core están también en las herramientas (en Python), para que los editores enseñen lo mismo que el juego. Por ejemplo:
- la física de los saltos, en las simulaciones del editor de personajes;
- el texto, en la vista previa de las cinemáticas;
- las trayectorias, en el editor de niveles.

Si se cambia una, hay que cambiar la otra. La lista completa está en [CLAUDE.md](../../CLAUDE.md), "Cosas que deben coincidir en dos sitios". `tests/run.sh` comprueba las que tienen prueba (`tests/sync/`).

## Pruebas

`tests/run.sh` ejecuta las pruebas de `core/` con Lua 5.5, fuera del motor (`tests/lua/`). `tests/run.sh --game` pone a un bot a jugar escenarios del juego en un contenedor. Cómo funcionan: [herramientas.md](herramientas.md), sección 8.
