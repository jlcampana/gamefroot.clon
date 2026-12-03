# Disparadores, trampas y mecanismos

Un sistema general de **"cuando pase X, haz Y"** para los niveles:
- unos pinchos que salen al pasar por un sitio;
- una puerta que se abre al pisar un botón;
- un puente que aparece;
- un enemigo que sale de la nada;
- la cámara que te enseña lo que acaba de cambiar.

Todo se monta en el editor de niveles, sin programar.

## 1. Las piezas

| Pieza | Qué es | Dónde está el código |
|---|---|---|
| **Mecanismo** | algo del nivel con nombre y estado: puerta, pinchos, grupo de baldosas, botón, punto donde aparece un personaje | `core/mechanisms.lua` |
| **Disparador** (*trigger*) | una condición (entrar en una zona, pulsar un botón...) y una lista de acciones | `core/triggers.lua` |
| **Acción** | lo que hace un disparador: abrir una puerta, sacar los pinchos, sonar, enseñar algo... | `core/kit/game/actions.lua` |
| **Reveal** | "mira lo que ha pasado": la cámara viaja, corta o una flecha apunta al mecanismo | `core/reveal.lua` |

Los **datos** están en el JSON del nivel, en `"mechanisms"` y `"triggers"`, en coordenadas de **baldosas**. El **estado** de la partida está en `State.level.mech` y `State.level.trig`, y son solo datos: así sobreviven a la recarga en vivo.

## 2. Mecanismos

```json
"mechanisms": [
  { "id": "puerta_1", "type": "door", "tiles": [[40, 8], [40, 9]], "state": "closed", "open": "slide_up" },
  { "id": "puente_1", "type": "group", "state": "hidden", "tiles": [{"x": 10, "y": 9, "t": "wood"}] },
  { "id": "pinchos_1", "type": "spikes", "x": 30, "y": 9, "length": 3, "state": "hidden",
    "cycle": {"out": 1, "hidden": 2} },
  { "id": "boton_1", "type": "button", "x": 20, "y": 9, "press": "both" },
  { "id": "salida_1", "type": "spawner", "x": 50, "y": 9, "character": "caminante" }
]
```

| Tipo | Estados | Acciones | Cómo funciona |
|---|---|---|---|
| `door` | `closed` / `open` | `open`, `close`, `toggle` | Cerrada, sus celdas son **sólidas**. Al abrirse se mete hacia arriba (`slide_up`) o se desvanece (`fade`) en 0,4 s, y **deja de chocar al terminar**. Al cerrarse, choca al momento. |
| `group` | `visible` / `hidden` | `show`, `hide`, `toggle` | Unas baldosas normales (de cualquier tipo) que se ponen y quitan del mapa: puentes, muros secretos, suelos que desaparecen. |
| `spikes` | `hidden` / `out` | `extend`, `retract`, `toggle` | Fuera, hacen daño al tocarlos. Con `cycle`, salen y entran solos (segundos fuera y dentro). La base se ve siempre: es la pista de que ahí hay una trampa. |
| `button` | `up` / `down` | `press`, `release` | Se pulsa al **pisarlo** o al **dispararle** (`press`: `both`, `step`, `shot`). Se queda pulsado. Lo escuchan los disparadores con `"when": "button"`. |
| `spawner` | — | `spawn` | Hace aparecer un personaje enemigo con los pies en esa baldosa. |
| `platform`, `falling` | ver la sección 2b | `start`, `stop`, `toggle` / `drop` | Sólidos que se mueven. |

**Baldosas que cambian en vivo.** `core/tilemap.lua` tiene dos funciones:
- `Tilemap.set(tm, x, y, baldosa)` pone una baldosa;
- `Tilemap.clear(tm, x, y)` la quita.

La colisión queda al día en el mismo fotograma, y se recalcula el autotiling de la celda y de la de debajo: si quitas un trozo de suelo, al de abajo le sale la hierba.

Las celdas de una puerta son de un tipo especial, `{ kind = "solid", mech = "puerta_1" }`: chocan como cualquier pared, pero `Tilemap.draw` no las dibuja. Las dibuja `Mechanisms.draw`, que puede animarlas.

**Dibujos.** Puertas, pinchos y botones se dibujan con primitivas (`rect_fill`, `tri_fill`), como las sombras: no ocupan sitio en `sprites.png` y se animan sin fotogramas.

**Daño.** `Mechanisms.hazards` devuelve las cajas de los pinchos que están fuera. La escena hace daño (`Combat.hurt_player`) a los jugadores que las tocan, con la invulnerabilidad de siempre tras el golpe, y en modo invencible no.

## 2b. Sólidos que se mueven: plataformas y bloques que caen

```json
{ "id": "plataforma_1", "type": "platform", "x": 10, "y": 6, "w": 3,
  "path": [[10, 6], [18, 6], [18, 3]], "speed": 60, "wait": 0.5,
  "loop": "pingpong", "start": "always" },
{ "id": "bloque_1", "type": "falling", "x": 20, "y": 7, "w": 2, "shake": 0.5, "respawn": 3 }
```

| Tipo | Campos | Estados y acciones |
|---|---|---|
| `platform` | `w` (ancho en baldosas), `path` (puntos por donde pasa su esquina de arriba a la izquierda, en baldosas), `speed` (px/s), `wait` (s en cada punto), `loop` (`pingpong`: ida y vuelta; `loop`: del último vuelve al primero; `once`: se para en el último) y `start` (`always`; `step`: al pisarla; `trigger`: con la acción `start`) | `moving` / `stopped`; acciones `start`, `stop`, `toggle` |
| `falling` | `w`, `shake` (s que tiembla), `respawn` (s hasta que vuelve; 0 = no vuelve) | `idle` → al pisarlo `shaking` → `falling` → `gone` → (vuelve) `idle`; acción `drop` |

**No son baldosas: son cajas.** Una plataforma que se mueve no encaja en la rejilla del mapa. `Mechanisms.solids` da cada fotograma la lista de sólidos que se mueven: su caja ahora y la del fotograma anterior (`prev_x`, `prev_y`). La escena la pone en `level.solids` y la física la usa (`core/physics.lua`):

1. **Primero se mueven los sólidos** (`Mechanisms.update`, al principio del fotograma).
2. **Después, cada personaje viaja con el suyo:** `Physics.carry(b, solids)` mueve al cuerpo lo mismo que se ha movido el sólido sobre el que estaba (`b.ground_solid`, que puso la física en el fotograma anterior).
3. **Después se mueve el personaje** (`Physics.step`). Al final comprueba si ha aterrizado en un sólido: como en las plataformas de un solo sentido, los pies tenían que estar **por encima** antes y ahora están **en el borde o por debajo**.

   "Por encima de qué": del más bajo de los dos bordes, el de antes y el de ahora.
   - Si la plataforma **sube** hacia alguien que cae, se compara con el borde de antes. Si no, la plataforma "saltaría" por encima de sus pies y la atravesaría.
   - Si **baja**, con el de ahora. El que va encima ya ha bajado con ella (paso 2), y con el borde de antes parecería que viene de abajo.

Los caminantes no ven un borde en mitad de una plataforma (`Physics.solid_below` en `Enemy.ledge_ahead`), y las sombras se apoyan en ellas.

**Empujar y aplastar.** Normalmente se pisan desde arriba, como las plataformas de un solo sentido, y por debajo y por los lados se atraviesan. Pero hay dos casos en los que **empujan**:
- una plataforma con **`"push": true`** (en el editor, "Empuja de lado y aplasta contra las paredes");
- un bloque mientras **cae**.

Entonces hay un paso más entre el 2 y el 3: **`Physics.push(b, solids, level)`**. Si el sólido se ha metido en el cuerpo al moverse, lo saca por donde iba el sólido:
- si iba de lado, el cuerpo queda pegado a su borde;
- si bajaba, debajo del sólido;
- si subía, encima (y desde ahí lo lleva).

Si después del empujón el cuerpo sigue metido en algo sólido (una baldosa, otro sólido o el borde del mundo; `Physics.blocked`), está **aplastado**. Un jugador pierde una vida y reaparece, como al caerse por un agujero (`p.crushed`). Un enemigo muere, sin dar puntos.

**¿Por qué opcional?** Una plataforma que empuja cambia el nivel: lo que antes se atravesaba ahora te arrastra. Así los niveles que ya había siguen igual, y la prensa que aplasta es una decisión de quien hace el nivel. Lo que no hacen: frenar a un personaje que **camina** contra ellas cuando están quietas. Solo empujan cuando se mueven ellas.

Pruebas: `test_solids.lua` (empuja de lado; sin `push` no; contra una pared aplasta; un bloque que cae aplasta y uno quieto no) y los escenarios del bot `solids_crush` y `solids_no_crush` (niveles `tests/game/levels/test_aplastar.json` y `test_no_aplastar.json`).

## 3. Disparadores

```json
"triggers": [
  { "id": "trampa", "when": "player_enters", "zone": [28, 6, 2, 4], "once": true,
    "do": [ {"action": "extend", "target": "pinchos_1", "delay": 0.3},
            {"action": "sfx", "name": "trap"} ] },
  { "id": "abrir", "when": "button", "button": "boton_1",
    "do": [ {"action": "open", "target": "puerta_1"},
            {"action": "reveal", "target": "puerta_1", "mode": "auto", "time": 1.0} ] }
]
```

**Condiciones** (`when`):

| `when` | Salta cuando... |
|---|---|
| `player_enters` | un jugador **entra** en la zona `zone` = `[x, y, ancho, alto]` (en baldosas). Cuenta al entrar, no mientras está dentro. |
| `button` | se pulsa el botón `button`. |
| `enemies_dead` | no queda ningún enemigo vivo en la zona (o en todo el nivel, si no tiene zona). Solo si había alguno: una zona vacía no salta. |
| `timer` | pasan `seconds` segundos desde que el disparador está activo. Con `once: false` se repite. |
| `start` | al empezar el nivel. |
| `alarm` | la alarma de sigilo entra en la fase `phase` (por defecto `alert`): refuerzos, sonidos... ([sigilo.md](sigilo.md)) |

**Opciones:**
- `requires: "key_card1"` hace que solo salte si se tiene esa habilidad, llave o tarjeta;
- `once` (por defecto `true`) hace que solo salte una vez;
- `enabled: false` lo deja apagado hasta que otro disparador lo active con la acción `enable`. Así se hacen cadenas: "al pulsar el botón, empieza a contar un reloj".

**Acciones** (`do`), en orden, cada una con su `delay` opcional (segundos desde que salta):

| Acción | Campos | Qué hace |
|---|---|---|
| `open` `close` `toggle` `show` `hide` `extend` `retract` `press` `release` `start` `stop` `drop` | `target` | cambia un mecanismo; en un mundo, `"sala:id"` = un mecanismo de otra sala ([metroidvania.md](metroidvania.md)) |
| `spawn` | `target` (un spawner) | hace aparecer su personaje |
| `reveal` | `target`, `mode`, `time` | enseña un mecanismo (sección 4) |
| `enable` / `disable` | `target` (un disparador) | lo activa o lo apaga |
| `sfx` / `music` | `name` | sonido / música |
| `shake` | `time`, `amount` | tiembla la pantalla |
| `flash` | `time` | destello blanco |

`cutscene` (`name`) reproduce una cinemática ([cinematicas.md](cinematicas.md)). `light` cambia el ambiente (`preset`) o enciende y apaga una luz (`target`, `on`) ([iluminacion.md](iluminacion.md)).

**Cómo funciona `core/triggers.lua`:**
1. En cada fotograma mira la condición de cada disparador activo.
2. Al saltar, mete sus acciones en una **cola**, cada una con el momento en que le toca (`ahora + delay`), y ordena la cola por tiempo, conservando el orden en que se escribieron.
3. Ejecuta las que han llegado a su momento.

Este módulo solo sabe hacer `enable` y `disable`. Las demás acciones las ejecuta la función `run(acción)` que le da la escena (`core/kit/game/actions.lua`), así que `core/` no depende de los enemigos ni de los sonidos de cada juego.

## 4. "Mira lo que ha pasado": `reveal`

Si un botón abre una puerta que está lejos, el jugador tiene que enterarse. `core/reveal.lua`:

| Modo | Qué hace | ¿Pausa el juego? |
|---|---|---|
| `pan` | la cámara viaja hasta el mecanismo (0,6 s, suavizado), se queda `time` s y vuelve | sí |
| `cut` | corte directo, `time` s, y vuelta | sí |
| `indicator` | una flecha amarilla parpadea en el borde de la pantalla, apuntando hacia el mecanismo, durante `2 × time` s | no |
| `none` | nada | — |
| `auto` | `pan` si está a menos de dos pantallas; si no, `indicator` | — |

Mientras dura un `pan` o un `cut`, la escena no mueve a nadie: solo la cámara. Al terminar, la cámara vuelve exactamente a donde estaba. El modo `map` (marcarlo en el mapa) llegará con el mapa del punto 4.

## 5. En la escena de juego

`core/kit/scenes/level.lua`, en cada fotograma:
1. si hay un `reveal` que pausa, solo se mueve la cámara;
2. se mueven los jugadores, los enemigos y las balas;
3. `Mechanisms.update`: animaciones, ciclos de los pinchos y botones pisados o disparados;
4. `Triggers.update`, con los jugadores activos, los enemigos y los botones pulsados en este fotograma;
5. el combate, y el daño de los pinchos.

Las puertas y los grupos se dibujan con el mapa (antes que las sombras y los personajes), y la flecha de `reveal` encima de todo.

**Recarga en vivo.** Al guardar el nivel con el juego abierto, el mapa se vuelve a leer del JSON, pero el estado de los mecanismos sigue en `State`. `Mechanisms.sync` vuelve a poner las celdas según ese estado: una puerta abierta no reaparece cerrada.

**Modo debug** (geometría):
- las zonas de los disparadores en azul, en gris si ya saltaron;
- los mecanismos en rosa, con su nombre y su estado.

## 6. En el editor de niveles

En la paleta, en el modo **Delante**, hay dos categorías nuevas: **Mecanismos** (puerta, pinchos, botón, aparece un personaje, grupo de baldosas) y **Disparadores** (zona).

| Pincel | Cómo se usa |
|---|---|
| Puerta | arrastra: ocupa las celdas del rectángulo |
| Pinchos | arrastra en horizontal: lo largos que son |
| Botón, Aparece un personaje | clic en la baldosa |
| Grupo de baldosas | arrastra sobre baldosas **ya pintadas**: salen del nivel y pasan al grupo (al borrar el grupo, vuelven) |
| Plataforma que se mueve | arrastra en horizontal: su ancho. Sale con un camino de dos puntos; **Mayús + clic** en el nivel añade puntos (con la plataforma seleccionada) y en el panel se quitan |
| Bloque que cae | arrastra en horizontal: su ancho |
| Zona | arrastra: la zona de un disparador nuevo (cuando un jugador entra) |

Con uno de estos pinceles:
- **clic sobre uno ya puesto** lo selecciona, y arrastrando se mueve;
- **clic derecho** lo borra, junto con las acciones que lo usaban.

Los nombres se generan solos (`puerta_1`, `pinchos_2`, `disparador_1`). Al cambiar un nombre en el panel, cambian también las referencias.

**Panel de la derecha** (lo seleccionado):
- **Mecanismo:** nombre, estado al empezar y lo propio de su tipo (cómo se abre la puerta, el ciclo de los pinchos, cómo se pulsa el botón, qué personaje aparece). Debajo, qué disparadores lo usan.
- **Disparador:** nombre, condición (y su botón o sus segundos), "solo una vez" y "activo desde el principio". Debajo, la **lista de acciones** (`+`, `−`, ▲, ▼) y, para la elegida, qué hace, sobre qué (solo los mecanismos que la admiten), el retardo y lo propio de cada acción (modo y tiempo de `reveal`, nombre del sonido...).
- **Probar este disparador:** el nivel se dibuja como quedaría después: la puerta abierta, los pinchos fuera, el botón pulsado. Se usa `levelmech.preview_states`.

**Cables:** cada disparador dibuja flechas naranjas desde su zona (o desde su botón) hasta cada mecanismo sobre el que actúa. Así se ve de un vistazo qué activa qué, como en Mario Maker.

El código está en `tools/levelmech.py`: creación, nombres, vista previa, dibujo y el panel `MechPanel`. `tools/level-editor.py` solo lo conecta: pinceles, ratón y render.

## 7. Pruebas

- **Lua** (`tests/lua/test_mechanisms.lua`):
  - baldosas que cambian en vivo, con la colisión y el autotiling;
  - una puerta que para a un cuerpo y lo deja pasar al abrirse;
  - grupos;
  - pinchos con ciclo y su zona de daño;
  - botones (pisar y disparar);
  - disparadores (zona, una vez y cada vez, retardos en orden, botón, temporizador, activar, enemigos muertos);
  - `reveal` (elegir el modo, ir y volver).
- **Editor** (`tests/gui/level_editor_smoke.py`):
  - crear una puerta arrastrando, un botón y una zona;
  - conectarlos;
  - probar el disparador;
  - convertir baldosas en un grupo;
  - renombrar, borrar y guardar.
- **Lua** (`tests/lua/test_solids.lua`):
  - llevar al de encima en horizontal y en vertical (subiendo y bajando);
  - no atravesar la plataforma cayendo deprisa mientras sube;
  - los recorridos `pingpong`, `loop` y `once`, y arrancar al pisarla;
  - el bloque que tiembla, cae, desaparece y vuelve;
  - el borde de una plataforma para los caminantes.
- **Bot** (`tests/game/scenarios/`):
  - `platform_ride`: la jugadora quieta en una plataforma viaja con ella (`expect_min_x`);
  - `falling_block`: el bloque que pisa cae y desaparece (`expect_mech_state`);
  - `button_door`: el bot pisa un botón, la cámara enseña la puerta, la puerta se abre y llega a la meta;
  - `door_blocks`: sin el botón, la puerta lo para (`expect_max_x`);
  - `spikes_hurt`: salen unos pinchos al pasar y pierde una vida (`expect_lives_lost`);
  - `spikes_god`: en modo invencible, no la pierde.
