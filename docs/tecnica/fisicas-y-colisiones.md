# Física y detección de colisiones

Cómo se mueven los personajes de `usagi-core` y cómo se detecta que chocan. Está pensado para quien no ha hecho nunca un videojuego: empieza por los conceptos básicos y luego entra en el código. Si Lua te resulta extraño, lee antes [guia-lua.md](guia-lua.md).

Archivos implicados:
- `core/physics.lua`: gravedad y plataformas (librería común a todos los juegos).
- `core/platformer.lua`: correr y saltar (aceleración, salto variable, coyote time, jump buffer).
- `core/tilemap.lua`: física contra los mapas de baldosas de los niveles del editor (ver [niveles.md](niveles.md)).
- `games/game_poc/src/entities/player.lua`: lo propio de Shaia (agacharse, disparar, animarse).
- `games/game_poc/src/game/combat.lua`: balas, golpes y vidas.

---

## 1. Antes de nada: cómo funciona un videojuego

### 1.1 El bucle de juego

Un videojuego no espera eventos como una web o una API. Repite sin parar, unas 60 veces por segundo, el mismo ciclo:

```
┌──────────────────────────────────────────────────────┐
│ 1. leer mandos      ¿qué teclas están pulsadas?      │
│ 2. actualizar       mover a todos un poquito,        │
│                     comprobar choques, sumar puntos  │
│ 3. dibujar          borrar la pantalla y pintarlo    │
│                     todo en su nueva posición        │
└──────────────────────────────────────────────────────┘
          ↑                                  │
          └──────── repetir (~60 veces/s) ───┘
```

Cada vuelta es un **frame** (fotograma). El movimiento es una ilusión: el personaje "salta" porque en cada frame se dibuja unos píxeles más arriba que en el anterior.

En Usagi escribes dos funciones y el motor las llama en cada frame:
- `_update(dt)`: lógica (pasos 1 y 2).
- `_draw(dt)`: dibujo (paso 3).

En este proyecto, `games/game_poc/src/main.lua` las reenvía a la escena activa (título, nivel lateral, etc.).

### 1.2 `dt`: el tiempo entre frames

`dt` (*delta time*) son los segundos transcurridos desde el frame anterior, normalmente unos 0,0167 s (1/60). **Todas las velocidades se multiplican por `dt`**:

```lua
p.x = p.x + p.vx * dt     -- vx está en píxeles por SEGUNDO
```

Si el ordenador va lento y salen 30 frames por segundo en vez de 60, `dt` se duplica y el personaje avanza el doble en cada frame. Así recorre la misma distancia por segundo en cualquier máquina. Sin `dt`, el juego iría a cámara lenta en un PC lento y acelerado en uno rápido.

Usagi limita `dt` a un máximo de 0,1 s. Así, si el juego se congela un momento (por ejemplo, al cambiar de ventana), los personajes no dan un salto enorme al volver.

### 1.3 Coordenadas: el eje Y va hacia abajo

```
(0,0) ──────────── x crece ───────────→ (640,0)
  │
  │   En pantalla, y = 0 es ARRIBA.
  y   Subir significa RESTAR a y.
crece Una velocidad vy negativa es ir hacia arriba (saltar);
  │   una vy positiva es caer.
  ↓
(0,360)
```

El juego mide 640×360 píxeles, pero el nivel (el **mundo**) es más grande: el nivel lateral mide 3200×360. Todas las posiciones se guardan en coordenadas del mundo. La **cámara** decide qué trozo del mundo se ve, y al dibujar se convierte de mundo a pantalla con `Camera.sx(cam, x)` y `Camera.sy(cam, y)`, que básicamente hacen `x - cam.x`.

---

## 2. El cuerpo: una caja invisible

Para la física y las colisiones **no se usa el dibujo** del personaje, sino una caja invisible alineada con los ejes, llamada AABB (*axis-aligned bounding box*): un rectángulo que nunca gira.

```
      sprite de 256×256 (casi todo transparente)
   ┌───────────────────────────────┐
   │                               │
   │          ┌─────┐  ← caja de   │
   │          │  ☺  │    colisión  │
   │       ⟋  │ /|\ │    40×112    │
   │          │  |  │              │
   │          │ / \ │              │
   └──────────┴─────┴──────────────┘
              ↑ los pies de la caja coinciden con los del dibujo
```

¿Por qué no usar el dibujo tal cual?
- El sprite de Shaia mide 256×256 pero casi todo es transparente. Además, la espada sobresale y no debería contar para recibir golpes.
- Comparar rectángulos es rapidísimo; comparar píxeles, lentísimo.
- La caja no cambia aunque la animación sí, así que el movimiento es estable.

Un cuerpo es una tabla con estos campos:

```lua
{
  x = 100, y = 200,   -- esquina SUPERIOR IZQUIERDA de la caja, en el mundo
  w = 40,  h = 112,   -- ancho y alto
  vx = 0,  vy = 0,    -- velocidad en píxeles/segundo
  on_ground = false,  -- ¿está pisando algo? (lo calcula la física)
}
```

El dibujo se coloca a partir de la caja: el centro del cuerpo y los pies del sprite (`anchor_x` y `foot_y` en `data/anims/shaia.json`) se alinean con el centro y la base de la caja. Lo hace `Anim.draw`, al que llama `Player.draw`.

---

## 3. Dar física a un personaje: receta

La física está separada en dos responsabilidades:

| Quién | Qué decide |
|---|---|
| **El personaje** (jugador o IA) | Sus *intenciones*: "quiero correr a la derecha", "quiero saltar". Lo traduce a velocidad (`vx`, y `vy` al saltar). |
| **La física** (`Physics.step`) | Lo que el mundo impone: la gravedad tira hacia abajo, el suelo frena, no se puede salir del nivel. |

Pasos para que cualquier personaje tenga física:

**1. Crea su cuerpo** (una vez, al empezar el nivel):
```lua
local body = { x = 100, y = 0, w = 40, h = 112, vx = 0, vy = 0, on_ground = false }
```

**2. En cada frame, decide su velocidad:**
```lua
body.vx = intent.move_x * RUN_SPEED        -- move_x vale -1, 0 o 1
if intent.jump and body.on_ground then     -- solo se salta desde el suelo
  body.vy = -JUMP_SPEED                    -- negativo = hacia arriba
end
```

**3. Llama a la física**, que mueve el cuerpo y lo deja bien colocado:
```lua
local landed = Physics.step(body, LEVEL, dt)
```

**4. Usa el resultado:**
- `body.on_ground`: si está en el suelo (para permitir saltar o elegir la animación).
- `landed`: si *acaba* de aterrizar en este frame (para un sonido o una nube de polvo).

Para un enemigo es igual, pero la "intención" sale de su IA en vez del mando.

---

## 4. Qué hace `Physics.step` por dentro

### 4.1 Gravedad

```lua
b.vy = math.min(b.vy + gravity * dt, max_fall)
```

La gravedad es una **aceleración**: no mueve directamente, sino que cambia la velocidad. En cada frame la velocidad hacia abajo crece un poco (1200 px/s cada segundo). Por eso al saltar el personaje sube rápido, frena, se detiene un instante arriba y cae cada vez más rápido. Así se consigue la curva de un salto:

```
            · · ·          ← en lo alto vy = 0
         ·         ·
       ·             ·
      ·               ·
     ·                 ·   ← cae cada vez más rápido
  ───┴─────────────────┴───  suelo
   salta             aterriza
   (vy = -520)
```

`max_fall` (600 px/s) es la **velocidad terminal**: el límite de velocidad de caída, para que una caída larga no se vuelva incontrolable.

El orden importa: primero se actualiza la velocidad y después, con la velocidad nueva, la posición. Se llama Euler semiimplícito y es el método estándar en juegos porque es simple y estable.

### 4.2 Movimiento horizontal

```lua
b.x = util.clamp(b.x + b.vx * dt, 0, level.world_w - b.w)
```

Se mueve y se limita (`clamp`) para no salir por los bordes del nivel.

### 4.3 Movimiento vertical y aterrizaje

Este es el paso delicado. Al caer, el cuerpo puede **pasarse** de la plataforma entre un frame y el siguiente:

```
 frame anterior        frame actual
   ┌──┐
   │  │                      ← antes los pies estaban por encima
   └──┘ prev_bottom
 ════════ plataforma (plat.y)   ┌──┐
                                │  │  ← ahora los pies están por debajo:
                                └──┘    la ha cruzado → aterrizar
```

Por eso se guarda dónde estaban los pies **antes** de mover (`prev_bottom`) y se comprueba si el borde superior de la plataforma ha quedado entre la posición anterior y la nueva. Esto se llama **barrido** (*swept collision*). Si solo miraras si la caja "está dentro" de la plataforma, un cuerpo rápido sobre una plataforma fina (12 px) podría atravesarla sin que ningún frame lo detecte.

Las condiciones para aterrizar en una plataforma son:
1. **Está cayendo** (`vy >= 0`). Si sube, no se le frena.
2. **Se solapan en horizontal:** `b.x + b.w > plat.x` y `b.x < plat.x + plat.w`.
3. **Antes estaba por encima:** `prev_bottom <= plat.y`.
4. **Ahora está a la altura del borde o por debajo:** `b.y + b.h >= plat.y`.

Si se cumplen, se **corrige** la posición: se le pone justo encima (`b.y = plat.y - b.h`), con `vy = 0` y `on_ground = true`.

`on_ground` se pone a `false` al principio de cada paso y solo vuelve a `true` si este frame se ha aterrizado. Mientras el personaje está quieto encima, la gravedad lo empuja un poco hacia abajo, la comprobación vuelve a detectar la plataforma y lo deja en su sitio, así que sigue "en el suelo". Si sale caminando por el borde, deja de solaparse en horizontal y empieza a caer.

### 4.4 Plataformas de un solo sentido

Como solo frenan desde arriba (condiciones 1 y 3), se pueden **atravesar saltando desde abajo y por los lados**, como en Mario o Sonic. El suelo es otra plataforma más, que ocupa todo el ancho del nivel.

### 4.5 ¿Por qué mover X e Y por separado?

Si mueves en diagonal de golpe y chocas con una esquina, no sabes si has chocado con el suelo o con la pared. Al resolver un eje cada vez, cada choque tiene una única respuesta clara. Ahora mismo solo hay choques en Y, pero cuando haya paredes (sección 7) se resolverán en el paso de X.

---

## 5. El salto del jugador

Correr y saltar lo hace `core/platformer.lua` (`Platformer.move`), reutilizable por cualquier personaje de cualquier juego. Sus valores no están en el código: son la sección `"side"` de la física del personaje jugador (`games/game_poc/src/data/physics/shaia.json`) y se ajustan con los sliders de la pestaña **Física** del editor de personajes (`tools/character-editor.py`). Con el juego abierto en modo desarrollo, al guardar se aplican al momento.

**Física de todos los personajes, por vista.** Cada personaje, jugador o enemigo, tiene su `data/physics/<id>.json` con una sección por cada vista en la que puede salir: `{"side": {...}, "top": {"speed": 160}}`. El jugador usa en `side` los parámetros de esta tabla; los enemigos, los de su IA (velocidad, gravedad, embestida, ondulación...: ver [ia-enemigos.md](ia-enemigos.md)). El código lee la sección con `Characters.physics(id, vista, valores_por_defecto)` (`core/characters.lua`).

| Parámetro | Valor | Qué hace |
|---|---|---|
| `run_speed` | 180 px/s | velocidad máxima al correr |
| `ground_accel` | 1800 px/s² | cuánto tarda en alcanzarla (aquí 0,1 s) |
| `ground_decel` | 2400 px/s² | cuánto tarda en pararse al soltar; bajo = resbala, como en hielo |
| `air_accel` | 1200 px/s² | cuánto se puede corregir la dirección en el aire |
| `gravity` | 1200 px/s² | cuánto acelera la caída |
| `jump_speed` | 520 px/s | impulso inicial hacia arriba |
| `jump_cut` | 180 px/s | subida máxima al soltar el botón |
| `max_fall` | 600 px/s | velocidad terminal |
| `coyote_time` | 0,08 s | margen para saltar después de salir de un borde |
| `jump_buffer` | 0,10 s | margen para pulsar saltar antes de tocar el suelo |
| `air_jumps` | 0 | saltos extra en el aire: 1 = doble salto |

La **caja de colisión** (40×112, 68 agachada) no es física: es del personaje (`"size"` en `data/characters/shaia.json`).

**Aceleración.** La velocidad no salta de 0 a 180: se acerca poco a poco con `util.approach(vx, objetivo, aceleración × dt)`. Con aceleración muy alta el control es "seco" (Mega Man); con baja, el personaje tiene inercia (Mario).

**Coyote time y jump buffer: dos trucos de "game feel".** El jugador cree que pulsa justo a tiempo, aunque llegue unos milisegundos tarde o pronto. Sin estos márgenes, el juego parece injusto:
- **Coyote time:** se puede saltar hasta 0,08 s *después* de salir del borde de una plataforma. El nombre viene del coyote de los dibujos animados, que corre en el aire antes de caer.
- **Jump buffer:** si pulsas saltar hasta 0,1 s *antes* de tocar el suelo, el salto se recuerda y ocurre al aterrizar.

**Altura máxima del salto.** Por física básica, `altura = velocidad² / (2 × gravedad) = 520² / 2400 ≈ 112 px`. Ese es el máximo que puede subir (justo su altura). Al diseñar un nivel, las plataformas deben estar a menos de 112 px por encima de donde se salta, o serán inalcanzables.

**Tiempo hasta lo más alto:** `velocidad / gravedad = 520 / 1200 ≈ 0,43 s`.

**Para ajustar el salto:**
- más alto: sube `jump_speed`;
- más "flotante" (más tiempo en el aire con la misma altura): baja `gravity` y baja `jump_speed` en proporción;
- más seco y rápido: sube los dos.

**Doble salto.** Con `air_jumps = 1`, al pulsar saltar en el aire se vuelve a dar el impulso completo (`vy = -jump_speed`), una vez. Se recarga al tocar el suelo (`air_jumps_left`). Solo cuenta una pulsación nueva: el *jump buffer* no lo gasta al caer de un borde.

**Salto variable.** Si sueltas el botón mientras sube, la velocidad de subida se limita a 180 px/s y el salto se queda corto. Así un toque es un saltito y mantener el botón es un salto completo:

```lua
if not intent.jump_held and b.vy < -t.jump_cut then
  b.vy = -t.jump_cut
end
```

**Agacharse.** La caja pasa de 112 a 68 de alto. Como `y` es la parte de arriba, hay que bajar `y` lo mismo (44 px) para que los pies se queden en el sitio. Agachada no corre ni salta, y sus balas salen más bajas.

**Controles por personaje.** El personaje dice qué puede hacer (`"controls": {"move", "jump", "crouch", "shoot"}`). `Player` quita de la intención lo que no tenga: un personaje sin `shoot` nunca dispara aunque se pulse el botón.

**Vista desde arriba (`Player.update_top`).** No hay gravedad ni plataformas. La velocidad es la de la sección `"top"` de su física (`speed`). Un detalle: si pulsas derecha y abajo a la vez, el vector (1, 1) mide √2 ≈ 1,41, así que en diagonal irías un 41 % más rápido. Por eso se normaliza (`util.vec_normalize`) a longitud 1 antes de multiplicar por la velocidad.

---

## 6. Colisiones entre personajes

La física de arriba resuelve **personaje contra escenario**. Los choques **entre personajes** (balas, enemigos, jugador) se comprueban aparte, en `Combat.resolve` (`games/game_poc/src/game/combat.lua`), con funciones de Usagi.

### 6.1 Rectángulo con rectángulo

Dos cajas se solapan si se solapan **a la vez** en X y en Y:

```
  ┌──────┐
  │  A   │           solapan en X: A.x < B.x + B.w  y  B.x < A.x + A.w
  │   ┌──┼───┐       solapan en Y: A.y < B.y + B.h  y  B.y < A.y + A.h
  └───┼──┘   │
      │  B   │       los dos ciertos → chocan
      └──────┘
```

```lua
if util.rect_overlap(enemy, player) then ... end
```

Si dos cajas solo se tocan por el borde (una termina en x=100 y la otra empieza en x=100), **no** cuenta como choque.

### 6.2 Círculo con rectángulo (balas)

Las balas son círculos `{x, y, r}`. Para saber si tocan una caja, se busca el punto de la caja más cercano al centro del círculo y se mira si está a menos de `r`:

```lua
if util.circ_rect_overlap(bullet, enemy) then ... end
```

### 6.3 Otras funciones disponibles

| Función | Para qué |
|---|---|
| `util.circ_overlap(a, b)` | círculo con círculo |
| `util.point_in_rect(p, r)` | ¿el punto (ratón, sensor) está dentro de la caja? |
| `util.point_in_circ(p, c)` | ¿el punto está dentro del círculo? |
| `util.vec_dist_sq(a, b)` | distancia al **cuadrado** entre dos puntos |

`vec_dist_sq` evita calcular la raíz cuadrada, que es cara. Para saber si algo está a menos de 280 px, se compara con 280²:

```lua
if util.vec_dist_sq(me, target) < e.sight * e.sight then  -- Chaser: "¿te veo?"
```

### 6.4 El orden en cada frame

El orden importa: primero se mueve a todos y después se comprueban los choques, todos con las posiciones nuevas.

```
_update(dt) de la escena "level" (según la vista del nivel):
  1. Player.update_side / update_top   mover al jugador (intención + física)
  2. Enemies.update_all                mover a cada enemigo según su clase
  3. Combat.update_bullets             mover balas y quitar las que salen del mundo
  4. Combat.resolve
       a) cada bala del jugador contra cada enemigo:
            impacto → la bala desaparece; el enemigo pierde vida;
            si muere → puntos, mini congelación (hitstop) y sonido
       b) cada enemigo contra el jugador:
            contacto → Player.hurt; si no era invulnerable, pierde una vida;
            sin vidas → escena game_over
  5. Camera.follow                     la cámara alcanza al jugador
```

**Invulnerabilidad.** Tras recibir un golpe, el jugador es intocable durante 1,5 s y parpadea. Sin esto, un enemigo que lo toca le quitaría una vida en *cada frame* (60 vidas por segundo).

**Hitstop.** Al matar a un enemigo, el juego se congela 0,04 s (`effect.hitstop`). Apenas se nota, pero hace que el golpe "pese". Es un truco clásico de *game feel*, que en el sector se llama *juice*.

### 6.5 Rendimiento

Se compara cada bala con cada enemigo: con 10 balas y 7 enemigos son 70 comprobaciones por frame, nada para un ordenador. Si algún día hay cientos de objetos, la técnica habitual es dividir el mundo en celdas (*spatial hash*) y comparar solo los objetos de la misma celda.

---

## 7. Niveles con baldosas: paredes, techos y pendientes

La física simple de este documento usa plataformas que son rectángulos (`level.platforms`); es la más fácil de entender y la que usan las pruebas. Los **niveles del juego**, demos incluidas, se hacen con el editor y usan un mapa de baldosas: `Physics.step` detecta `level.tilemap` y delega en `Tilemap.move`. Esa versión añade:
- paredes y techos;
- plataformas de un sentido y pendientes de 45° y suaves;
- escalones bajos que se suben sin saltar;
- "pegarse" al suelo al bajar una rampa.

Está explicado paso a paso en [niveles.md](niveles.md), sección 6. Los enemigos caminantes también usan esa física allí: se dan la vuelta en paredes y bordes.

**Sólidos que se mueven** (plataformas y bloques que caen): `level.solids`, `Physics.carry` y un aterrizaje "barrido" contra el borde de antes y el de ahora; los que llevan `push` empujan y aplastan (`Physics.push`, `Physics.blocked`). Ver [disparadores.md](disparadores.md), sección 2b.

**Vista desde arriba.** Sin gravedad, `Tilemap.move_top` mueve en X y luego en Y y para cada eje en la pared, mirando solo los **pies** (la franja de abajo de la caja). Ver [niveles.md](niveles.md), sección 4b.

## 8. Limitaciones actuales y cómo ampliarlas

- **No se puede bajar de una plataforma atravesándola** (abajo + salto, como en muchos juegos). Se puede añadir ignorando durante unos frames las celdas `oneway` en `Tilemap.move`.
- **No hay plataformas de un sentido en pendiente.**
- **Pruebas:** `tests/run.sh` comprueba la física de `core/` (aterrizar, paredes, techos, pendientes, salto, coyote time...). Si cambias algo aquí, ejecútalas; si arreglas un fallo, añade una prueba que lo reproduzca (ver [herramientas.md](herramientas.md), sección 8).
