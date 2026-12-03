# Modo metroidvania: el mundo recuerda, habilidades y guardado

Sobre los [mundos de salas](mundos.md), estilo Metroid, Castlevania: Symphony of the Night o Hollow Knight:
- **el mundo recuerda**: puertas abiertas, objetos cogidos, jefes vencidos;
- **habilidades** que abren caminos;
- **puntos de guardado**: al perder todas las vidas se vuelve al último.

## 1. El mundo recuerda (`core/world.lua`, memoria)

`State.world.memory[sala]` guarda, al **salir** de cada sala (`WorldPlay.remember`):

| Qué | Cómo se marca |
|---|---|
| **Mecanismos** (puertas, grupos, pinchos, plataformas...) | `"persistent": true` en el mecanismo (casilla *Recuerda su estado* en el editor de niveles). Los demás vuelven a su estado inicial al volver. |
| **Objetos recogidos** (mejoras, llaves, mapa, brújula) | siempre: no reaparecen |
| **Enemigos que no reaparecen** (un jefe) | `"respawn": false` en el personaje (casilla *Reaparece al volver a la sala*, desmarcada, en el editor de personajes). Los demás reaparecen al volver a entrar. |

Al **entrar** en una sala (`WorldPlay.restore_room`):
1. se quitan los objetos ya cogidos;
2. los mecanismos persistentes recuperan su estado y `Mechanisms.sync` pone sus celdas;
3. no se crean los enemigos muertos que no reaparecen.

**Acciones a distancia.** Un disparador puede actuar sobre un mecanismo de **otra sala** del mismo mundo con `"target": "sala:id"`: "el botón de la torre abre la puerta de la entrada". Si la sala no es la actual, la operación se apunta en su memoria (`World.remote_op`) y se aplica al entrar en ella. En el editor, la lista *Sobre* ofrece esos mecanismos. Solo los de las salas de los mundos donde está el nivel, porque los nombres de sala solo son únicos dentro de su mundo.

## 2. Habilidades que abren caminos

El mundo dice qué habilidades hay que **conseguir**:

```json
"locked": ["double_jump", "shoot", "crouch"]
```

Hasta coger su **mejora**, el jugador no puede usarlas, aunque su personaje sepa. `WorldPlay.can`, en `core/kit/entities/player.lua`, las quita de la intención; el doble salto se quita de su física.

**Al conseguir el doble salto**, el personaje tiene al menos un salto en el aire, aunque su física no lo tuviera. Fuera de un mundo, o sin `locked`, todo depende solo del personaje.

**Objetos** (con dibujo CC0):

| Objeto | Da |
|---|---|
| Mejora: doble salto / disparar / agacharse | `double_jump`, `shoot`, `crouch` |
| Llave roja / azul | `key_red`, `key_blue` |

Las habilidades se guardan en `State.world.abilities` y con la partida. El objeto Mapa y la Brújula, en un mundo, también se apuntan ahí (`map:zone:<zona>`, `compass`) para que no se pierdan al volver a un punto de guardado.

**Puertas con cerradura.** Una puerta con `"key": "red"` (*Cerradura* en el panel) se abre sola al tocarla **con la llave roja**. Si además es persistente, sigue abierta para siempre.

## 3. Puntos de guardado

El objeto **Punto de guardado** (`"save": true`):
- **Al tocarlo** (al empezar a tocarlo, no en cada fotograma), `WorldPlay.save` guarda con `usagi.save`, en `State.save.worlds[mundo]`:
  - el estado del mundo (`World.snapshot`: sala, memoria, salas visitadas y habilidades);
  - su posición.

  `usagi.save` solo admite claves de texto o listas, así que los índices se guardan como texto y `World.restore` los recupera.
- **Al perder todas las vidas** en un mundo con partida guardada, en vez de "GAME OVER", `WorldPlay.respawn_at_save`:
  - vuelve al punto de guardado;
  - con vidas nuevas y los mismos jugadores;
  - con el mundo como estaba al guardar.
- **En el título**, *Continuar: ...* sale para cada mundo con partida guardada.

## 4. Mundo de ejemplo: `demo_metroid`

Dos salas, con `"locked": ["double_jump"]`:
- **El muro:** se empieza aquí. Un muro de 5 baldosas, que **solo se pasa con doble salto**, y la meta detrás.
- **La cueva:**
  - la mejora de doble salto;
  - un punto de guardado;
  - la llave roja y una puerta roja persistente.

`tools/dev.sh game_poc --world demo_metroid`.

## 5. Pruebas

**Lua** (`test_world.lua`):
- la memoria (persistentes, objetos y enemigos);
- las operaciones a distancia;
- las habilidades bloqueadas;
- guardar y cargar.

**Bot de ruta.** El escenario trae `"route"`, una secuencia de tramos con movimiento y saltos cada X segundos (`jump_every`), para hacer un doble salto de verdad.

| Escenario | Qué comprueba |
|---|---|
| `metroid_upgrade` | va a la cueva, coge el doble salto, vuelve y pasa el muro hasta la meta |
| `metroid_locked` / `metroid_unlocked` | una heroína **con doble salto propio** no pasa el muro con el doble salto bloqueado, y sí sin bloquear (misma ruta: la pareja demuestra el bloqueo) |
| `metroid_persist` / `metroid_forget` | abre la puerta roja con la llave, se va y vuelve: abierta si es persistente, cerrada si no |
| `metroid_save` | toca el punto de guardado, pierde la última vida (`fall_at`) y vuelve a jugar desde allí (`expect_respawn`), sin game over |

Los mundos de prueba se crean con `tests/game/fixtures.json` (`"worlds"`: copiar un mundo cambiando el nivel de sus salas o sus campos).

**Editores:**
- personajes: no reaparece;
- mundos: habilidades bloqueadas;
- niveles: persistente, cerradura y destinos `sala:id`.
