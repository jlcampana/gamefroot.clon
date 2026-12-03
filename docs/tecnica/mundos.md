# Mundos de salas

Un **mundo** son niveles del editor (**salas**) conectados por **salidas**:
- un Zelda, donde cada sala es una o varias pantallas de la vista desde arriba;
- un metroidvania;
- un juego lineal dividido en zonas.

Al salir de una sala se pasa a otra con una transición. Las vidas y los puntos se conservan.

## 1. El formato

`src/data/worlds/<mundo>.json` (lo crea el **editor de mundos**; `worlds/index.json` lista los mundos):

```json
{ "name": "La mazmorra", "transition": "slide", "character": "shaia",
  "start": { "room": "entrada", "entry": "inicio" },
  "zones": { "sotano": { "name": "El sótano", "color": "DARK_BLUE" } },
  "rooms": {
    "entrada": { "level": "entrada", "map": [0, 0, 2, 1], "zone": "sotano",
                 "exits": [ {"edge": "right", "to": "pasillo"} ] },
    "pasillo": { "level": "pasillo", "map": [2, 0, 3, 1], "zone": "sotano" } } }
```

| Campo | Qué es |
|---|---|
| `transition` | `slide` (la pantalla vieja sale y entra la nueva, como Zelda), `fade` (fundido a negro) o `cut` |
| `character` | personaje si la sala no tiene inicio del jugador |
| `start` | sala de inicio y, opcional, la entrada |
| `zones` | grupos de salas con nombre y color en el mapa del mundo. El objeto **Mapa** vale para la zona entera. |
| `rooms.<id>.level` | el nivel del editor que es esa sala |
| `rooms.<id>.map` | su sitio en la rejilla del mapa del mundo: `[x, y, ancho, alto]` |
| `rooms.<id>.exits` | salidas por los **bordes**: `{"edge": "left"/"right"/"top"/"bottom", "to": sala, "entry": opcional}` |

**En el nivel de cada sala** (editor de niveles, categoría *Mundo de salas*):

```json
"entries": [ { "id": "inicio", "x": 64, "y": 320 } ],
"exits":   [ { "zone": [30, 6, 2, 3], "to": "torre", "entry": "abajo" } ]
```

- **Entradas:** sitios con nombre por los que se llega (x es el centro, y los pies).
- **Salidas por zona:** una puerta o una cueva. Se sale al entrar en la zona.

## 2. Cómo se sale y por dónde se llega (`core/world.lua`)

**Salidas por un borde.** Los jugadores no pueden salirse del mundo, porque la física los frena en el borde. Por eso se sale **tocando el borde y empujando hacia fuera**: `World.exit_hit` mira la posición y la intención (`move_x`, `move_y`). Por abajo también se sale **cayendo**: con una salida abajo, caerse no quita una vida.

**Por dónde se llega** (`World.arrival`):
- con `entry`, a esa entrada del nivel nuevo;
- sin ella, por el **borde contrario a la misma altura** (o la misma x, en vertical). Se sale por la derecha a 300 px del suelo y se aparece por la izquierda a 300 px. Así funciona Zelda, sin tener que poner entradas.

**Transiciones** (`World.start_transition` y `World.update_transition`, en `State.world.transition`):

| | Cómo |
|---|---|
| `fade` | se oscurece (0,35 s), se cambia de sala y se aclara |
| `slide` | se cambia de sala al empezar y, durante 0,35 s, se dibujan **las dos**: la vieja sale por el lado contrario y la nueva entra (solo fondo, baldosas y objetos) |
| `cut` | al momento |

Mientras dura la transición, el juego se para.

**Las salas no se completan por quedarse sin enemigos**, como pasa con un nivel suelto sin meta. Una sala se completa con su meta; si no tiene, se sale de ella por sus salidas.

## 3. En el juego (`core/kit/game/world_play.lua`)

`State.world = { name, room, visited, transition, arrive }`:
- **El título** lista los mundos (`Mundo: ...`). Las salas sin inicio del jugador no salen como niveles sueltos.
- **Al entrar en una sala**, `WorldPlay.arrive` coloca a los jugadores donde se llega, uno al lado de otro.
- **En cada fotograma**, `WorldPlay.check_exits`: el primer jugador que sale se lleva a todos.
- **El mapa grande**, en un mundo, es el **mapa del mundo**: cada sala, un rectángulo con el color de su zona. Se ven las salas visitadas (`explore`), las de las zonas cuyo Mapa tienes (`item`) o todas. La actual parpadea. El minimapa sigue siendo el de la sala.
- `tools/dev.sh game_poc --world demo_mundo` empieza directamente en un mundo.

**Mundo de ejemplo:** `demo_mundo`, con tres salas laterales (`mundo_prado_1`, `mundo_prado_2` y `mundo_cueva`), dos zonas, transición `slide`, el objeto Mapa y un banco en la segunda sala, y la meta en la cueva.

**Demo estilo Zelda:** `demo_zelda`. Tres salas de la vista desde arriba, de 2×2 pantallas cada una (`zelda_entrada`, `zelda_bosque` y `zelda_templo`), con:
- **cámara por pantallas** dentro de cada sala;
- **transición `slide`** entre salas, por huecos en los muros de los bordes;
- **mapa `item+explore` con brújula `item`**: el Mapa está en el bosque y la Brújula en el templo;
- **dos zonas:** el exterior y el templo.

`tools/dev.sh game_poc --world demo_zelda`.

## 4. El editor de mundos (`tools/world-editor.py`)

**Pestaña Mundo:**
- **Las salas** son rectángulos en la rejilla del mapa, del color de su zona (★ = la de inicio). Arrastrándolas se mueven.
- **La sala elegida** (a la derecha): su nivel, su tamaño en el mapa, su zona y sus **salidas por los bordes**, con la sala a la que llevan y la entrada (de las del nivel de destino).
- **Botones:** *Añadir sala…*, *Quitar sala*, *Empezar aquí* y *Zonas…*.
- **Flechas:** continuas para las salidas por un borde y de puntos para las de zona (que salen de los niveles).
- **Avisos**, abajo:
  - niveles que no existen;
  - salidas a salas que no existen;
  - entradas que no existen;
  - salas a las que **no se puede llegar** desde la de inicio (con un recorrido del grafo de salidas).

**Pestaña Juego** (`data/game.json`): jugadores (cuántos, fuego amigo, vidas compartidas) y mapa (si hay, cómo se consigue, cuándo se apunta, brújula, minimapa).

*Probar* guarda y abre el juego en el mundo.

**El código:**
- las funciones de datos no dependen de la ventana (`new_world`, `add_room`, `rename_room`, `set_edge_exit`, `problems`), y la prueba las usa directamente;
- la ventana es `WorldEditor`.

## 5. Pruebas

- **Lua** (`test_world.lua`):
  - salidas por borde (empujando y cayendo) y por zona;
  - dónde se llega;
  - las tres transiciones.
- **Editores:**
  - `world_editor_smoke.py`: crear un mundo, añadir y conectar salas, los avisos, renombrar, guardar y la pestaña Juego;
  - `level_editor_smoke.py`: entradas y salidas.
- **Bot:**
  - `world_rooms` llega de sala en sala hasta la cueva, con una captura a mitad del desplazamiento (`shot_on_room_change`);
  - `world_clear` completa el mundo.

## 6. Modo metroidvania

La memoria del mundo, las habilidades que abren caminos y los puntos de guardado están en [metroidvania.md](metroidvania.md).
