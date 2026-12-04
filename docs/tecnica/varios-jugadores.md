# Varios jugadores y fuego amigo

Cómo juegan de 1 a N personas a la vez en la misma pantalla: de dónde lee cada una sus controles, dónde se guardan las vidas y los puntos, qué hace la cámara, a quién atacan los enemigos y cuándo una bala hiere a un compañero.

## 1. La configuración: `data/game.json`

```json
{ "players": { "max": 4, "friendly_fire": false, "shared_lives": false } }
```

| Campo | Qué hace |
|---|---|
| `max` | cuántos pueden unirse, **de 1 a 4** (el marcador tiene sitio para cuatro: dos arriba y dos abajo; un número mayor se queda en 4). Con `1`, no hay pantalla de unirse: se juega como siempre. Con el teclado caben dos (cada uno con su mitad); el tercero y el cuarto necesitan un mando cada uno (Usagi parcheado). |
| `friendly_fire` | **fuego amigo**: ¿las balas de un jugador hieren a los demás? Un nivel puede cambiarlo con su propio `"friendly_fire": true/false` (un nivel "todos contra todos"). |
| `shared_lives` | `true`: unas vidas para todo el grupo (empieza con las del primer jugador). `false`: cada uno las suyas. |

La lee `core/config.lua` (`Config.game()`, `Config.friendly_fire(datos_del_nivel)`). Lo que falta lo completa `Config.DEFAULTS`, así un juego sin archivo funciona con un jugador.

## 2. El problema de los mandos en Usagi

Usagi traduce el teclado y los mandos a **acciones** (`input.held(input.LEFT)`, `input.pressed(input.BTN1)`...). Es cómodo: el jugador puede remapear las teclas y cualquier mando funciona sin configurar nada. Pero **junta todos los dispositivos en uno**: si hay dos mandos conectados, los dos mueven lo mismo, y no hay forma de saber cuál se ha pulsado. Para un jugador es perfecto; para varios, no.

Por eso cada jugador lee de una **fuente** (`game/controls.lua`, `Controls.read(source)`):

| Fuente | Teclas | Notas |
|---|---|---|
| `"any"` | las acciones de Usagi: flechas o WASD, Z (saltar), X (disparar); cualquier mando | la de un jugador; remapeable desde el menú de pausa |
| `"keys1"` | flechas; saltar `.`; disparar `-` | mitad derecha del teclado |
| `"keys2"` | W A S D; saltar F; disparar G | mitad izquierda del teclado |
| `"pad:N"` | el mando N (cruceta, stick izquierdo, botones; con el remapeo del menú de pausa) | solo con nuestro Usagi parcheado (`input.gamepads()`, `input.held(acción, N)`) |

Las mitades del teclado leen **teclas directas** (`input.key_held(input.KEY_F)`): no pasan por las acciones, así que no se mezclan con los demás, pero tampoco se pueden remapear. `"any"` sí se mezcla con todo: por eso **solo puede usarse si juega una persona**. La pantalla de unirse lo impide.

Las intenciones llevan, además de lo de siempre, `left_pressed`, `right_pressed` y `shoot_pressed`, que usan los menús.

## 3. Unirse: `core/kit/scenes/join.lua`

Si `max > 1`, al elegir un nivel en el título aparece **"¿Quién juega?"**:
- cada fuente se une pulsando su botón de **saltar**;
- ya dentro, **izquierda/derecha** cambia de personaje: los jugadores que pueden salir en la vista del nivel y, después, los dibujos extra de `players.sprites` (abajo);
- el jugador 1 pulsa **disparar** para empezar.

Con un solo jugador sale **"Elige personaje"** si hay donde elegir (más de un personaje jugador o dibujos extra): el jugador ya está dentro, ve su dibujo en grande y empieza con saltar o disparar.

Deja en `State.members` la lista `{ {source, character, sprite}, ... }` y pasa a la escena `level`. Un dibujo extra se juega con el script (personaje) del inicio del nivel: `character` va vacío y solo cambia `sprite`.

**Dibujos para elegir y desbloquear** (`core/kit/game/unlocks.lua`). En `data/game.json`:

```json
"players": { "max": 1, "sprites": [ {"sprite": "abejorro", "unlock": "clear"}, {"sprite": "robot"} ] }
```

Sin `unlock`, se puede elegir desde el principio. Con `"unlock": "clear"`, al **pasarse el juego** (terminar el último nivel o los créditos); si el juego tiene «Nueva partida» (`info.start`), hay que haber empezado por ella. Hasta entonces sale en silueta, con «???», y no deja empezar con él. Lo ganado se guarda en la partida guardada (`save.unlocked`) y el resultado avisa: «¡Nuevo personaje: …!». En el editor web, en ⚙ Juego › Personajes para elegir.

## 4. Los datos de la partida

```lua
State.stats = {
  players = {                       -- uno por jugador, por su número (slot)
    { character = "shaia", source = "keys1", lives = 3, score = 1200, out = false, ... },
    { character = "conejo", source = "keys2", lives = 0, score = 300, out = true, ... },
  },
  shared_lives = false,
  shared = nil,                     -- { lives, max_lives } con vidas compartidas
}
```

`core/kit/game/player_stats.lua`:
- `PlayerStats.ensure(members)` crea la partida;
- `add_score(s, slot, puntos)` suma los puntos a quien mata (con vida extra cada N puntos);
- `lose_life(s, slot)` quita una vida; devuelve `true` si ese jugador se queda **fuera** (`out`);
- `game_over(s)`: la partida acaba cuando no queda nadie;
- `total_score(s)`: el récord es del grupo.

Cada **cuerpo** de jugador (`core/kit/entities/player.lua`) lleva su `slot` y su `out`. En el nivel están todos en `State.level.players`. Un jugador fuera ya no se mueve, no se dibuja y no choca. Al pasar de nivel (`next`), sigue fuera.

## 5. La escena de juego con varios

`core/kit/scenes/level.lua`, en cada frame:
1. mueve a cada jugador activo con su fuente;
2. mueve a los enemigos;
3. resuelve el combate;
4. mira quién se ha caído;
5. coloca la cámara.

**Inicios.** Cada jugador empieza en el objeto `player` del nivel con su `"slot"` (sin `slot`, es el 1). Si su número no tiene inicio, aparece junto al del 1, un poco a la derecha. El personaje es el que se eligió al unirse; sin pantalla de unirse, el del inicio.

**La cámara encuadra al grupo** (`core/group.lua`):
- `Group.box(players)` es la caja que contiene a todos los activos, y la cámara la sigue como si fuera un personaje. Con uno solo es su caja, y la cámara mira por delante de él como siempre.
- `Group.keep_on_screen` mantiene a todos dentro de la pantalla. El que se queda atrás es **arrastrado** por el borde, como en *New Super Mario Bros.*, y el que va delante no puede escaparse. En `side`, solo en horizontal: en vertical te puedes caer por un agujero.
- **Pantalla partida:** Usagi no tiene transformaciones de cámara ni recortes, así que habría que dibujarlo todo dos veces con dos cámaras y tapar la mitad. Queda como posible mejora.

**Caerse.** Pierde una vida y reaparece encima de otro jugador que esté en el suelo o, si no hay, en su inicio.

## 6. Los enemigos van a por el más cercano

Las IA de los enemigos están escritas para "el jugador" (`ctx.player`). En lugar de cambiarlas todas, `Enemies.update_all` le da a cada enemigo, justo antes de pensar, **el jugador activo que tiene más cerca** (`Group.nearest`). Si no queda nadie, se quedan quietos. La visión del modo debug hace lo mismo.

## 7. Combate y fuego amigo

`core/kit/game/combat.lua`:
- cada bala sabe **quién la disparó** (`owner` = slot), y los puntos son para él;
- balas contra jugadores: `Group.can_hurt(owner, slot, friendly_fire)`:

  | La bala es de... | ¿Hiere al jugador? |
  |---|---|
  | un enemigo | sí |
  | el mismo jugador | nunca |
  | otro jugador | solo con fuego amigo |

- los enemigos hacen daño a todos los jugadores que tocan;
- los jugadores no se hacen daño al tocarse ni se empujan, para que no se atasquen.

## 8. El editor de niveles

En el modo **Delante**, debajo de "Decorados delante de los personajes", está **Inicio del jugador nº**. Al poner un inicio, es el de ese jugador: sustituye al que hubiera de ese mismo número, sea del personaje que sea. Encima de cada inicio se ve su número (`J1`, `J2`...).

## 9. Pruebas

- **Lua** (`tests/lua/test_group.lua`):
  - el enemigo elige al más cercano;
  - el encuadre de la cámara;
  - arrastrar al que se queda atrás;
  - las reglas del fuego amigo;
  - la configuración.
- **Editor:** dos inicios, del jugador 1 y del 2.
- **Bot** (`tests/game/scenarios/`):
  - `two_players_ff`: con fuego amigo, las balas del J1 hieren al J2, que está quieto delante;
  - `two_players_no_ff`: sin fuego amigo, no le hieren;
  - `join_screen`: la pantalla de unirse.

  Los escenarios aceptan `"players": [{"source": "any"}, {"source": "idle"}]`; la fuente `"idle"` del bot se queda quieta.

## 10. Un mando por jugador: el parche de Usagi

`patches/usagi/v1.3.3/0002-input-per-gamepad.patch` (lo compila `scripts/build-usagi-patched.sh`; ver [herramientas.md](herramientas.md), sección 3b) añade a Usagi:

```lua
input.gamepads()                 --> {1, 2}: los mandos conectados (desde 1)
input.held(input.LEFT, 2)        --> solo el mando 2
input.pressed(input.BTN1, 1)     --> solo el mando 1
input.held(input.LEFT)           --> como siempre: teclado y todos los mandos
```

Con número de mando se usan las mismas asignaciones de siempre (cruceta, stick con su zona muerta, botones con la familia de cada mando y el remapeo del menú de pausa), pero solo de ese mando; el teclado no cuenta.

`game/controls.lua` mira si existe `input.gamepads` y, si existe, la pantalla de unirse ofrece una fuente `"pad:N"` por mando conectado. Así, con el parche, puede haber 4 jugadores con 4 mandos (o mezclar mandos y mitades del teclado).

**Cómo se hizo** (`src/input.rs` de Usagi):
- la parte de los mandos de `action_down` / `action_pressed` / `action_released` se separa en funciones de **un** mando;
- `InputState::sample` guarda, además de lo de siempre, una máscara de acciones por mando;
- en Lua, el número de mando es un argumento opcional: el validador de argumentos de Usagi aprende el tipo `"number?"`.

Lleva pruebas de Rust (máscaras por mando, el menú de pausa no deja escapar pulsaciones, argumento opcional), y se ha comprobado desde Lua con el juego en marcha: `input.gamepads()` responde, `input.held(acción, 1)` funciona y un mando que no es un número da un error claro. **Falta probarlo con mandos de verdad.**

**Límite:** los juegos **exportados** para otras plataformas usan las plantillas oficiales de Usagi, sin el parche. Allí, varios jugadores solo con el teclado repartido, hasta que Usagi lo acepte (`docs/tecnica/usagi/propuestas/usagi-input-per-gamepad.md`).
