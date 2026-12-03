# La música del juego

Qué pista suena en cada momento: en la pantalla de título, en cada nivel, en las cinemáticas y cuando lo pide un disparador. Para **hacer** música (trackers, conversión a `.ogg`), mira [trackers.md](trackers.md) y `tools/pack-music.py` ([herramientas.md](herramientas.md)).

## Las pistas

Una pista es un archivo de `src/music/` del juego. Su nombre, sin la extensión, es lo que se escribe en los datos: `src/music/aventura.wav` es la pista `aventura`. `tools/pack-music.py` deja ahí los archivos a partir de los originales de `assets/music/`.

**Usagi solo reproduce una pista a la vez** (`music.loop`, `music.play`, `music.stop`). Si se pide otra, la anterior se corta.

## Dónde se elige

| Dónde | Campo | Editor |
|---|---|---|
| Pantalla de título | `"info": {"music": "aventura"}` en `data/game.json` | editor de mundos, pestaña Juego |
| Los créditos del final | `"music": "final"` en `data/credits.json` | a mano (o el script del juego) |
| Un nivel | `"music": "aventura"` en el nivel; `"none"` = silencio; sin el campo, **sigue la que sonaba** | editor de niveles, *Propiedades…* |
| Una cinemática | paso `{"do": "music", "track": "drama"}` (sin `track`, se para) | editor de cinemáticas |
| Un disparador | acción `{"action": "music", "name": "jefe"}` | editor de niveles, panel del disparador |

## Cómo funciona (`core/kit/game/music.lua`)

El módulo recuerda en `State.music` qué suena (`current`) y cuál es la del nivel (`level`):

- **`Music.play(pista)`** no vuelve a empezar la pista si ya está sonando. Así, al pasar de un nivel a otro (o de una sala a otra de un mundo) con la misma música, sigue sin cortes.
- **`Music.for_level(datos)`**: al empezar un nivel. Con `"music"`, la pone; sin el campo, la que sonaba pasa a ser la del nivel.
- **Cinemáticas:** su paso `music` cambia lo que suena (`Music.play`), pero no la del nivel. Al acabar la cinemática, `Music.back_to_level()` vuelve a la del nivel. Si la cinemática no la había cambiado, no hace nada: no la empieza otra vez.
- **Disparadores:** la acción `music` cambia **la del nivel** (`Music.set_level`): la música del jefe sigue sonando después de una cinemática.

**¿Por qué no se guarda la pista en el nivel y ya?** Porque hay cosas que la cambian por el camino (el jefe, una cinemática) y otras que tienen que respetar ese cambio. Separar "lo que suena" de "la del nivel" resuelve los dos casos con una regla.

## Pistas de demostración

`tools/gen-music.py --game <juego>` genera bucles cortos de chiptune propios (CC0), para probar sin música con licencia:
- `game_poc`: `aventura` (título y niveles de plataformas) y `jefe` (el Rey Esqueleto, la demo de la nave);
- `shmup`: `mar` (título y misión 1) y `nodriza` (la pone un disparador `scroll` al llegar el jefe).

Son `.wav` de 8 bits a 11025 Hz: suenan "a consola antigua" y ocupan poco (unos 90 KB cada uno). Las notas se escriben como texto en `SONGS` (`"E5 . G5 - ..."`: `.` alarga la nota anterior y `-` es silencio).

## Pruebas

- **Lua** (`tests/lua/test_music.lua`): no se vuelve a empezar una pista; sin el campo se sigue; `"none"` la para; tras una cinemática vuelve la del nivel; la de un disparador sobrevive a una cinemática.
- **Bot:** `music_title`, `music_level` y `shmup_music` (opción `expect_music` del arnés).
