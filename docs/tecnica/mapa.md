# El mapa del nivel

Un **minimapa** en una esquina y un **mapa completo** que se abre con un botón. Los dos se generan solos a partir del mapa de baldosas, así que no hay que dibujar nada. Cada juego, y cada nivel, decide cómo se consigue el mapa: entero desde el principio, explorando, con un objeto o con las dos cosas, como en Hollow Knight.

## 1. Configuración

En `data/game.json`, para todo el juego:

```json
"map": { "enabled": true, "mode": "explore", "update": "realtime",
         "compass": "always", "minimap": "corner", "cell": 4 }
```

Y en el nivel, lo que cambie solo para él (lo lee `Config.map(datos_del_nivel)`):

```json
"map": { "mode": "item+explore", "update": "rest" }
```

| Campo | Valores |
|---|---|
| `enabled` | `false`: sin mapa |
| `mode` | `always`: se ve entero. `explore`: solo lo que has tenido en pantalla. `item`: nada hasta coger el objeto **Mapa**; entonces, todo. `item+explore`: sin el mapa no ves nada; con él, todo en **tenue** y **con detalle** lo que has visto. |
| `update` | `realtime`: lo visto se apunta al momento. `rest`: queda pendiente hasta que **descansas en un banco** (pulsando arriba encima de él), como los bancos de Hollow Knight. |
| `compass` | `always`: te ves en el mapa. `item`: solo con la **Brújula**. |
| `minimap` | `corner` (arriba a la derecha) u `off` |
| `cell` | tamaño, en baldosas, de cada trozo de la "niebla" (4 = trozos de 4×4) |

## 2. Cómo funciona (`core/map.lua`)

**La rejilla.** `Map.grid(tm)` recorre el mapa de baldosas y apunta el tipo de cada celda: sólida, plataforma, pendiente, suelo pisable o vacía. Se guarda dentro del propio mapa de baldosas y solo se rehace si sus celdas cambian: `Tilemap.set` y `Tilemap.clear` suben `tm.version`. Así, cuando un disparador quita un muro, el mapa lo ve.

**La niebla.** No se apunta celda a celda (sería mucho), sino por **trozos** de `cell × cell` baldosas. En cada fotograma, `Map.see` marca los trozos que tocan la pantalla: lo que has tenido delante. Con `update = "rest"` van a `pending`, y `Map.rest` los pasa a `seen` al descansar.

**Qué se ve.** `Map.chunk_state` dice, para cada trozo, si se ve entero (`full`), tenue (`faint`) o nada (`hidden`), según el modo, lo visto y si tienes el objeto mapa.

**El dibujo.** Dibujar celda a celda serían miles de rectángulos por fotograma. `Map.runs` junta en cada fila las celdas seguidas del mismo tipo y la misma visibilidad, y cada tramo es un solo `rect_fill`: un suelo de 80 baldosas es un rectángulo.

**Marcas:**
- **jugadores** (rosa, parpadean; solo si la brújula lo permite);
- **meta** (amarillo);
- **bancos** (verde);
- lo marcado por un disparador con `reveal` en **modo `map`** (naranja, parpadea).

## 3. En el juego (`core/kit/game/level_map.lua`)

**Objetos nuevos** (en `elements.json`, `objects`, con su dibujo CC0 de `gen-tiles.py`):

| Objeto | Qué hace |
|---|---|
| `map` | al tocarlo, tienes el mapa de este nivel (`State.stats.maps[nivel]`, se conserva en la partida) |
| `compass` | la brújula (`State.stats.compass`): te ves en el mapa con `compass = "item"` |
| `bench` | un banco: encima, **arriba** = descansar (apunta lo visto con `update = "rest"`) |

Los objetos con dibujo (`"decor"` en `elements.json`) ya se dibujan en el juego con `Level.draw_objects`. Antes, la **meta solo se veía en el editor**, y en el juego no salía si no se ponía también la bandera como decorado. Arreglado.

**Controles:**
- **BTN3** (C, o el botón de arriba o el de la izquierda del mando) abre y cierra el **mapa completo**;
- con las mitades del teclado, `,` (derecha) y `H` (izquierda);
- con el mapa abierto, el juego se para y las flechas lo mueven.

## 3b. Marcas del jugador

Con el **mapa completo** abierto (el de un nivel; el del mundo no tiene marcas), hay una **cruz** en el centro:
- **Moverse** mueve el mapa, y con él la cruz.
- **Saltar** pone una marca en la cruz o, si ya hay una a menos de baldosa y media, la quita.
- **Disparar** cambia el color de la próxima marca: rojo, amarillo, verde o azul.

Las marcas se ven en el mapa completo y en el minimapa, más grandes que las del juego y con borde negro.

- **Dónde se guardan:** son **de la partida y de cada mapa**: el del nivel o, en un mundo, el de la zona (`State.stats.map_marks[clave]`, la misma clave que el objeto mapa). Si sales y vuelves, siguen ahí. Como mucho, 20 por mapa.
- **Desactivarlas:** `"map": {"marks": false}` en `game.json` o en el nivel.
- **Cómo funciona:** `Map.toggle_mark` es una función pura (poner o quitar la de cerca, con un máximo). `Map.layout` calcula dónde cae cada celda en la caja; lo usan el dibujo del mapa y la cruz, así que siempre coinciden, también cuando el mapa es más pequeño que la caja y va centrado.
- **Pruebas:** `test_map.lua` (marcas y colocación) y los escenarios `map_marks` (pone 2) y `map_marks_off` (con `marks: false`, ninguna).

## 4. En el editor de niveles

- Los objetos **Mapa del nivel**, **Brújula** y **Banco** salen en la paleta, en *Objetos*.
- En *Propiedades…*:
  - **Mapa** elige el modo para ese nivel (o "como el juego");
  - la casilla "lo visto se apunta al descansar" pone `update = "rest"`.

## 5. Pruebas

- **Lua** (`tests/lua/test_map.lua`):
  - la rejilla, y que se rehace al quitar una baldosa;
  - los cuatro modos, antes y después de tener el mapa;
  - ver la pantalla y descansar;
  - los tramos de dibujo;
  - la brújula.
- **Bot:** `map_item`. En modo `item+explore`, el bot coge el mapa, explora y se abre el mapa completo, con captura. Para eso el arnés tiene `expect_map` y `open_map_at`.
