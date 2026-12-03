# Autoscroll: la vista de los matamarcianos

En un matamarcianos (*shoot 'em up*, "shmup") como 1942 o los de Toaplan, el jugador no decide hacia dónde avanza el nivel: **la pantalla avanza sola** y la nave tiene que sobrevivir dentro de ella. Los enemigos entran en **oleadas**, siguen **trayectorias** y disparan **patrones** de balas.

Esta es la tercera vista de los niveles, junto a `side` (lateral) y `top` (desde arriba):

```json
"view": { "mode": "autoscroll", "direction": "up", "speed": 40 }
```

- `direction`: hacia dónde avanza la cámara: `up` (vertical, el clásico), `down`, `left` o `right` (horizontal, como Gradius).
- `speed`: píxeles por segundo. Un nivel de 3600 px de alto a 40 px/s dura 81 s.

Prueba el nivel **Demo: nave (autoscroll)** de `game_poc`. Avanza hacia la derecha, tiene oleadas, torretas y una nave nodriza al final. O desde la terminal:

```
tools/dev.sh game_poc --level demo_nave
```

## 1. La cámara avanza sola (`core/camera.lua`)

El modo `"autoscroll"` de la cámara:

- **Empieza** al principio del mundo en la dirección del avance. Hacia arriba, abajo del todo; hacia la derecha, a la izquierda del todo.
- **Avanza** `scroll_speed` px/s en cada `Camera.follow` y suma lo recorrido en `cam.travel`. Es el "reloj" del nivel: las oleadas y los disparadores miran cuánto se ha avanzado, no el tiempo.
- **En el otro eje sigue al jugador**, si el mundo es más grande que la pantalla. Un nivel vertical algo más ancho que la pantalla se mueve un poco de lado cuando la nave va a un borde, como en muchos arcades.
- **Se para al final.** `Camera.scroll_done(cam)` es `true` cuando ya no queda recorrido. Ahí suele esperar el jefe.
- `cam.scroll_speed` se puede cambiar en cualquier momento. La acción de disparador `scroll` lo hace: `{"action": "scroll", "speed": 0}` para la cámara (para un jefe a mitad de nivel) y otra con `speed: 60` la vuelve a poner en marcha.

**El jugador va dentro de la pantalla.** En cada fotograma, la escena:

1. Mueve la cámara.
2. **Lleva a los jugadores con ella**: les suma lo que se ha movido la cámara. Así, sin tocar los controles, la nave se queda en el mismo sitio de la pantalla.
3. Mueve a cada jugador con su intención (`Player.update_autoscroll`).
4. Lo mete dentro con `Camera.keep_inside`, que empuja la caja hasta que cabe en la pantalla.

Si el nivel tiene paredes (baldosas sólidas), el borde de la pantalla puede empujar la nave contra una. Entonces queda **aplastada**: `Player.crushed` mira si el centro de la nave ha acabado dentro de algo sólido. Pierde una vida y reaparece, como al caerse por un agujero en la vista lateral.

## 2. La nave del jugador

`Player.update_autoscroll` mueve en **8 direcciones y sin inercia**: suelta los controles y se para al momento. Es lo normal en el género, porque esquivar balas necesita precisión.

Física de la vista `autoscroll` (`data/physics/<id>.json`, pestaña Física del editor de personajes):

| Valor | Qué es |
|---|---|
| `speed` | velocidad normal (px/s) |
| `focus_speed` | velocidad **manteniendo saltar**: más despacio, para pasar entre balas |

**Dispara hacia delante**, hacia donde avanza la cámara, en abanico. Stats del personaje:

| Stat | Qué es |
|---|---|
| `shoot_cooldown` | s entre disparos (manteniendo disparar, dispara solo) |
| `shot_count` | balas por disparo (2 = doble, 3 = triple...) |
| `shot_spread` | grados del abanico |
| `bullet_speed`, `bullet_damage` | como en las otras vistas |

Si el sprite tiene las poses `left` y `right` (inclinarse), se usan al moverse de lado en un avance vertical.

La **sombra** (`core/shadow.lua`) en esta vista va debajo del centro de la nave y desplazada abajo a la derecha, como si volara por encima del suelo. Con `"style": "pattern"` (trama) queda muy de 16 bits.

## 3. Oleadas (`core/waves.lua`)

```json
"waves": [
  { "at": 300, "enemy": "avispa", "count": 5, "interval": 0.3,
    "path": "sine", "lane": 0.7, "after": "leave" }
]
```

"Cuando la cámara haya avanzado **300 px**, entran **5 avispas**, una cada **0,3 s**, haciendo **eses** por el carril **0,7**."

| Campo | Qué es |
|---|---|
| `at` | px recorridos (`cam.travel`) |
| `enemy` | id del personaje (uno con la IA `path`) |
| `count`, `interval` | cuántos y cada cuánto |
| `path` | trayectoria: un nombre o una lista de puntos |
| `lane` | por dónde entran, de 0 a 1 (en un avance vertical: 0 = izquierda, 1 = derecha) |
| `lane_step` | (opcional) cada enemigo de la oleada entra un poco más allá: formación en diagonal |
| `after` | qué hace al acabar la trayectoria |

`Waves.update` va mirando `cam.travel` y, para cada oleada que toca, mete en una cola los `count` enemigos con su momento de salida. La escena los crea con `spawn_wave_enemy`, que los pone en el primer punto de su trayectoria.

**¿Por qué por distancia y no por tiempo?** Porque la oleada tiene que coincidir con el escenario: "cuando aparezca el puente, salen los aviones". Si la cámara se para (un jefe), las oleadas también esperan.

Para lo demás que deba pasar en un punto del recorrido (cambiar la música, un aviso, parar la cámara) está el disparador `scroll`:

```json
{ "id": "jefe", "when": "scroll", "distance": 2200,
  "do": [ {"action": "music", "name": "jefe"}, {"action": "scroll", "speed": 0} ] }
```

## 4. Trayectorias (`core/paths.lua`)

Una trayectoria es una lista de puntos **en coordenadas de pantalla**, no del mundo. ¿Por qué? Porque una formación de aviones tiene que cruzar la pantalla igual aunque el fondo avance. Si los puntos fueran del mundo, la cámara se "comería" la trayectoria mientras avanza.

Cada fotograma, el enemigo avanza `speed * dt` píxeles por la línea de puntos (`Paths.at(puntos, distancia)` dice dónde está). Su posición en el mundo es la de la cámara más la de la pantalla.

Trayectorias hechas (`"path": "<nombre>"`):

| Nombre | Qué hace |
|---|---|
| `straight` | cruza en línea recta |
| `sine` | cruza haciendo eses |
| `dive` | entra un poco y se para (con `after: "dive"`, se lanza hacia el jugador) |
| `loop` | entra, da una vuelta y vuelve por donde ha venido |
| `swoop` | entra por un lado, baja en curva y sale por el otro |

Están pensadas para un avance hacia arriba. En coordenadas `(u, v)`, `u` es cuánto ha entrado desde el borde de delante (0 a 1) y `v` es de lado a lado. `Paths.to_screen` las gira para las demás direcciones: en un nivel hacia la derecha, entran por la derecha.

También vale una lista propia: `"path": [[180, -20], [180, 200], [60, 320], [-30, 320]]`.

**Al acabar** (`after`):

- `leave`: sigue recto en la última dirección y, al salir de la pantalla, desaparece **sin dar puntos** (se ha escapado).
- `dive`: se lanza en línea recta hacia donde está el jugador.
- `stay`: se queda en el último punto, disparando. Sirve para un enemigo grande.

## 5. Enemigos nuevos

### IA `path` (trayectoria)

La de las oleadas. Si se pone a mano en el nivel (sin oleada), espera quieto hasta que aparece en pantalla y empieza su trayectoria desde ahí.

### IA `turret` (torreta)

**Fija al fondo:** está en coordenadas del mundo, así que el fondo la trae y se la lleva. Gira el cañón hacia el jugador y dispara mientras se ve. Cuando el fondo la saca de la pantalla, desaparece. Sirve también en las vistas `side` y `top`.

Las dos son solo **datos** en el editor de personajes: la "avispa", el "abejorro", la "torreta" y la "nodriza" de `game_poc` no tienen código propio.

## 6. Patrones de disparo (`core/patterns.lua`)

Cualquier enemigo puede disparar: la clase base (`Enemy.shoot`) lee estos stats. Las IA que disparan (por ahora `path` y `turret`) la llaman en su `update`.

| Stat | Qué es |
|---|---|
| `shot_rate` | s entre ráfagas (0 = no dispara) |
| `shot_delay` | s hasta la primera, desde que aparece en pantalla (para que no dispare nada más entrar) |
| `shot_pattern` | `aimed` (apuntado), `fan` (abanico fijo), `ring` (anillo) o `spiral` (espiral) |
| `shot_count` | balas por ráfaga |
| `shot_spread` | grados del abanico (`aimed` y `fan`) |
| `shot_angle` | hacia dónde (`fan`, `ring`, `spiral`): 0 = derecha, 90 = abajo, 180 = izquierda, 270 = arriba |
| `shot_spin` | grados por segundo que gira la espiral |
| `shot_speed` | velocidad de las balas |

Los ángulos son **de pantalla**: la `y` crece hacia abajo (como en `gfx`), así que 90° es abajo y no arriba como en clase de mates.

`Patterns.directions` es una función pura: recibe el patrón, la posición, el objetivo y el tiempo, y devuelve las direcciones. No crea balas, así que se prueba sin el motor (`tests/lua/test_autoscroll.lua`).

**La espiral** es un anillo que empieza en `shot_angle + shot_spin * t`. Disparando cada poco tiempo, cada anillo sale un poco girado respecto al anterior, y el conjunto dibuja una espiral. Es el clásico de los jefes de los *bullet hell*.

**Dificultad** (`core/kit/game/difficulty.lua`): `shot_rate` (en fácil se dispara menos a menudo) y `shot_speed` (balas más lentas o más rápidas).

Las balas de los enemigos duran más que las del jugador en las otras vistas y, en un autoscroll, desaparecen al salir de la pantalla (`Combat.update_bullets`): lo que se va ya no vuelve.

## 7. Cuándo se completa el nivel

Si el nivel tiene meta, al tocarla. Si no (lo normal en un matamarcianos), cuando se cumplen las tres cosas:

1. la cámara ha llegado al final;
2. ya han salido todas las oleadas;
3. no queda ningún enemigo (el jefe del final incluido).

## 8. Pruebas

- **Lua** (`tests/lua/test_autoscroll.lua`): la cámara avanza, se para al final y con velocidad 0, `keep_inside`, los cuatro patrones, las trayectorias en dos direcciones y las oleadas.
- **Bot** (`tests/game/scenarios/autoscroll_*.json`): en `autoscroll_clear`, el bot se queda atrás, se alinea con el enemigo más cercano y dispara hasta completar `demo_nave` (en modo invencible). La contraprueba `autoscroll_hit`: una nave quieta acaba perdiendo una vida.
- **Editor de personajes** (`tests/gui/character_editor_smoke.py`): la IA `path` ofrece la vista `autoscroll` y los stats de elegir de una lista (el patrón).

## 9. En el editor de niveles

- **Nuevo nivel…** → *Autoscroll*: todo de fondo, tan ancho (o alto) como la pantalla del juego (`game_width`/`game_height` de su `usagi.conf`) y 8 pantallas de largo. Avanza hacia arriba si la pantalla es vertical y hacia la derecha si es horizontal.
- **Propiedades…**: dirección y velocidad del avance.
- **Paleta:** *Fondo (no choca)* (los suelos), *Paredes*, los personajes con la vista `autoscroll` y el pincel **Oleada**.
- **Oleadas:** clic con el pincel pone una oleada cuyo `at` hace que el borde de delante de la pantalla pase por ese punto (`levelmech.at_from_point`). Se ve como una línea roja a lo ancho del nivel y se arrastra para cambiar `at`. Elegida, sale el marco de la pantalla en ese momento (`wave_camera`) y su trayectoria. Con *a mano (puntos)*, **Mayús + clic** dentro del marco añade un punto en px de pantalla. Clic derecho en la línea, con el pincel elegido, la borra.
- `tools/levelmech.py` tiene la copia en Python de las trayectorias hechas (`path_points`, `_preset_uv`, `to_screen`): **si cambias `core/paths.lua`, cambia también esa copia** (está en la lista de "cosas que deben coincidir" de CLAUDE.md).
- Prueba: `tests/gui/level_editor_smoke.py` (nivel `smoke_nave`).

Página para niños: [¡Haz un matamarcianos!](../mapachil/naves.md).

## 10. El juego `games/shmup`

Un matamarcianos vertical (360×640, `sprite_size` 128) hecho **solo con datos**: el kit, los personajes y los niveles. Sin código propio.

- **Misión 1: el archipiélago** (`mision1`): 12×150 baldosas, hacia arriba a 50 px/s. Diez oleadas (avispas, avispas tiradoras, abejorros), torretas en las islas, un tramo estrecho entre rocas y la nave nodriza al final (espiral de 5 balas cada 0,22 s, 80 golpes).
- **Dibujos propios** (CC0): `tools/gen-ships.py`.
- **Título** en `data/game.json` (`"info": {"title": ...}`, también en la pestaña Juego del editor de mundos).
- **Pruebas:** `shmup_title`, `shmup_mision1` (el bot la completa) y `shmup_balas`, la de **rendimiento**: tres jefes con espirales de 10 balas cada 0,06 s, más de 1000 balas a la vez; la lógica de cada fotograma tarda unos 3 ms de media (en el contenedor). También `tests/gui/shmup_editors_smoke.py` (los editores con este juego).

```
tools/pack-sprites.py --game shmup
tools/dev.sh shmup                    # o: tools/dev.sh shmup --level mision1
```

## 11. Mejoras de arma, bombas, jefes con fases y multiplicador

**Mejoras de arma.** Un enemigo con el stat **`drop`** (`"power"` o `"bomb"`; en el editor de personajes, "Suelta al morir") deja ese objeto al morir (`Combat.killed` lo pone en `g.drops`; `game/pickups.lua` los recoge y los dibuja). La mejora `power` sube el **nivel del arma** del jugador, hasta su stat `max_power`: cada nivel dispara 2 balas más, en un abanico más abierto. **Al perder una vida, el arma vuelve al nivel 1** (`PlayerStats.on_hurt`).

**Bombas.** Stat **`bombs`** del personaje jugador: las que tiene al empezar (la mejora `bomb` da una más). El **botón del mapa** (que en un matamarcianos no se usa) lanza una (`M.bomb` en la escena):
- borra las balas enemigas de la pantalla;
- hace `bomb_damage` a los enemigos que se ven (los puntos cuentan);
- da 2 s de invulnerabilidad, un destello y un temblor.

**Jefes con fases.** Cualquier personaje enemigo puede llevar en su JSON:

```json
"phases": [ { "at": 0.66, "stats": { "shot_pattern": "ring", "shot_count": 14, "shot_rate": 0.6 } },
            { "at": 0.33, "stats": { "shot_pattern": "spiral", "shot_rate": 0.12, "shot_spin": 110 } } ]
```

Cuando su vida baja de esa fracción (`Enemy.check_phases`, desde `on_hit`), cambia esos stats, parpadea, tiembla la pantalla y espera un momento antes de volver a disparar (`delay`, por defecto 0,6 s). Las fases se aplican una vez y en orden; un golpe muy fuerte puede saltarse varias. Como son solo stats, sirven para cualquier IA (otra velocidad, otra visión...). La nave nodriza de `shmup` tiene dos. En el **editor de personajes**, pestaña Comportamiento, sección **Fases (jefes)**: "Añadir fase", el porcentaje de vida en el que empieza y, con "Añadir un cambio", qué stat cambia y a qué valor (con su deslizador o su lista, como arriba). Las fases se guardan ordenadas de más vida a menos (el orden en que las aplica el juego); al cambiar de comportamiento, se quitan los cambios de stats que el nuevo no tiene.

**Multiplicador de puntos.** Con `"score": {"chain": true, "chain_time": 1.5, "max_multiplier": 8}` en `game.json`, cada enemigo derribado menos de `chain_time` s después del anterior sube el multiplicador (x2, x3... hasta `max_multiplier`). Sus puntos se multiplican (`PlayerStats.add_kill`). Si pasa el tiempo sin derribar nada, o si recibes un golpe, vuelve a x1.

**Marcador.** Debajo de la barra, en pequeño, se ven las bombas, el nivel del arma y el multiplicador (solo lo que use el juego).

**Pruebas:**
- **Lua:** `test_score_chain.lua` (multiplicador, sin él, lo que quita un golpe) y `test_phases.lua` (cambiar de fase una vez y en orden, saltar varias).
- **Bot:**
  - `shmup_bomb`: entre unas 950 balas, la bomba deja unas 60;
  - `shmup_bomb_none`: su contraprueba, sin bombas no pasa nada;
  - `shmup_boss_phases`: la nodriza llega a la fase 2;
  - `shmup_power`: el bot coge una mejora y el arma sube.
