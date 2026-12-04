# El kit de juego (`core/kit/`)

`core/` empezó siendo una librería de piezas: física, cámara, mapas, animación... Por encima, cada juego tenía su "código de juego": el jugador, los enemigos, el combate, las vidas, las escenas... Al llegar el segundo juego (el matamarcianos), ese código se iba a copiar entero. Por eso ahora vive en **`core/kit/`**: un juego hecho con usagi-core reutiliza el kit y solo pone lo suyo.

## Qué hay en el kit y qué pone cada juego

| | Dónde | Qué es |
|---|---|---|
| **Kit** | `core/kit/scenes/` | título (con logotipo, "Nueva partida" y la lista de niveles opcional), "¿Quién juega?" / "Elige personaje", la escena de juego (`level`), los créditos del final (`credits`, `data/credits.json`), el resultado |
| | `core/kit/game/` | la entrada (`controls.lua`), vidas y puntos, combate, marcador, dificultad, acciones de los disparadores, objetos, mapa, mundos, cinemáticas, el menú de pausa propio (`pause.lua`: solo sale sin el de Usagi, como en la web y el APK de Android, [exportar.md](exportar.md)) |
| | `core/kit/entities/` | el jugador, las balas, los enemigos (todas las IA) |
| **El juego** | `games/<juego>/src/main.lua` | qué escenas registra (las del kit y las suyas) y sus IA propias (`Enemies.register`) |
| | `games/<juego>/src/game/controls.lua` | **el punto de enganche de la entrada**: qué teclas y mandos mueven al jugador. Normalmente es una línea, `return require("core.kit.game.controls")` (la entrada del kit: teclado, mitades del teclado y mandos); para cambiarla, se copia aquí y se edita. Las pruebas del juego lo sustituyen por el bot. |
| | `games/<juego>/src/data/`, `assets/` | personajes, niveles, mundos, cinemáticas, elementos, configuración (`game.json`)... |

Como el resto de `core/`, el kit se **copia** dentro de cada juego (`tools/sync-core.sh`, a `src/core/kit/`), porque Usagi no carga código de fuera de la carpeta del juego. Se edita solo en `core/kit/`.

En Lua: `require("core.kit.scenes.level")`, `require("core.kit.entities.enemies")`... Y el kit pide al juego `require("game.controls")`.

## Una IA solo de un juego

```lua
-- games/shmup/src/main.lua
local Enemies = require("core.kit.entities.enemies")
Enemies.register("torreta", require("enemies.turret"))
```

Si la IA sirve a más de un juego, va al kit (`core/kit/entities/enemies/`) y a la tabla `behaviors` de `init.lua`. En los dos casos, se describe en el `assets/behaviors.json` del juego para que el editor de personajes la ofrezca.

## Por qué así

- **No copiar código:** un arreglo en el combate o en el jugador vale para todos los juegos.
- **Un enganche pequeño:** solo la entrada (`game.controls`) es del juego. Es lo que más cambia de un juego a otro y lo que sustituyen las pruebas.
- **Datos, no código:** lo que distingue a un juego (sus personajes, niveles, reglas en `game.json`) son datos que hacen sus editores.

## Los juegos que lo usan

- **`game_poc`** (640×360): plataformas, vista desde arriba, mundos de salas, metroidvania, sigilo, cinemáticas, iluminación.
- **`shmup`** (360×640, vertical): un matamarcianos (vista `autoscroll`, [autoscroll.md](autoscroll.md)). Su `main.lua` es el mismo que el de `game_poc` y su `game/controls.lua` es una línea: **no tiene código propio**, todo son datos (personajes, niveles con oleadas, `game.json` con su título). Sus dibujos los hace `tools/gen-ships.py`.

Que el segundo juego no necesite código es la prueba de que el kit sirve para géneros distintos. Lo que solo tenga sentido en un juego (una escena o una IA propias) iría en su `src/` y se registraría desde su `main.lua`.
