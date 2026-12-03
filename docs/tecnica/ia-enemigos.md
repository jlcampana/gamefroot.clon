# IA de los enemigos y nivel de dificultad

Cómo "piensan" los enemigos de `usagi-core` y cómo la dificultad del juego ajusta ese comportamiento. Conviene haber leído antes [fisicas-y-colisiones.md](fisicas-y-colisiones.md) (bucle de juego, `dt` y cajas de colisión) y, si Lua es nuevo para ti, [guia-lua.md](guia-lua.md).

Archivos implicados:
- `core/kit/entities/enemies/`: un archivo por **comportamiento** (IA), más `init.lua` (el registro) y `base.lua` (la clase base).
- `games/game_poc/src/data/characters/*.json`: los **enemigos concretos** (esqueleto, arpía...): qué IA usan, con qué números y con qué sprite. Se hacen con el editor de personajes (sección 5).
- `core/kit/game/difficulty.lua`: los niveles de dificultad.

**IA y enemigo no son lo mismo.** La IA es el *código* que decide (patrullar, perseguir, embestir). El enemigo es un *personaje*: una IA con sus números (vida, velocidad, visión) y su dibujo. El esqueleto y el "esqueleto rápido" usan la misma IA, `guard`, con otros números.

---

## 1. Qué significa "IA" en un videojuego

Aquí "IA" no tiene nada que ver con redes neuronales ni con aprendizaje automático. En casi todos los juegos de acción, la IA de un enemigo son **unas pocas reglas simples**, comprobadas en cada frame, que dan la *sensación* de que el enemigo piensa.

Además, el objetivo **no es que el enemigo gane**. Un enemigo que apunta perfecto y reacciona al instante es fácil de programar y nada divertido. El objetivo es que sea **legible** (el jugador entiende lo que va a hacer), **justo** (avisa antes de atacar) y **vencible** (tiene puntos débiles). Buena parte del trabajo consiste en hacer que el enemigo sea *peor* de forma interesante.

## 2. El ciclo: percibir → decidir → actuar

En cada frame, cada enemigo hace tres cosas, aunque a veces alguna sea trivial:

```
  percibir                   decidir                    actuar
  ¿dónde está el jugador?    ¿qué hago ahora?           mover, atacar,
  ¿me ha disparado?   ───→   ¿cambio de plan?    ───→   cambiar de animación
  ¿he llegado al borde?
```

En el código, todo pasa en la función `update(e, ctx, dt)` de la clase del enemigo:
- `e` es el enemigo: una tabla de datos con su posición, vida, estado...
- `ctx` (*contexto*) es lo que puede "ver" del mundo:
  ```lua
  ctx = {
    players = {...},   -- todos los jugadores
    player = ...,      -- el jugador activo MÁS CERCANO a este enemigo
    level = ...,       -- el nivel (tamaño, plataformas o mapa de baldosas)
    mode = "side",     -- "side" o "top"
    difficulty = ...,  -- el preset de dificultad (sección 6)
    friendly_fire = false,
  }
  ```
- `dt` son los segundos desde el frame anterior.

Para el **sigilo** hay un comportamiento más, `sentinel` (centinela), con ruta de patrulla, cono de visión cortado por las paredes, ruido y una alarma compartida por todo el nivel (`ctx.alarm`, `ctx.noises`): ver [sigilo.md](sigilo.md).

Las escenas llaman a `Enemies.update_all(lista, ctx, dt)`, que busca la clase de cada enemigo por su campo `behavior` (la IA de su personaje) y llama a su `update`. Antes, le pone en `ctx.player` el jugador activo que tiene más cerca (`Group.nearest`): así una IA piensa siempre en "el jugador", aunque haya varios ([varios-jugadores.md](varios-jugadores.md)). Si no queda ningún jugador, el enemigo no se actualiza. Después, la clase base elige la animación de la **pose** que dice la IA (`pose(e)`: "patrol", "alert"...) según el mapa de su personaje.

---

## 3. Las IA actuales, de más simple a más complejo

| IA (`behavior`) | Personaje de `game_poc` que la usa |
|---|---|
| `walker` | `caminante` (caja naranja) |
| `flyer` | `arpia` |
| `chaser` | `perseguidor` (caja morada) |
| `guard` | `esqueleto` |

Los números que salen abajo (velocidad, visión, tiempos) son los **valores por defecto** de cada IA. Cada personaje los cambia con los suyos.

### 3.1 `Walker`: patrulla (sin percepción)

Va de un lado a otro entre dos límites. No sabe que existes:

```lua
function Walker.update(e, ctx, dt)
  Walker.super.update(e, ctx, dt)   -- la base aplica e.x = e.x + e.vx * dt
  if e.x < e.min_x then             -- ¿ha llegado al límite izquierdo?
    e.x = e.min_x
    e.vx = e.speed                  -- media vuelta: ahora hacia la derecha
  elseif e.x > e.max_x then
    e.x = e.max_x
    e.vx = -e.speed
  end
end
```

Es el clásico Goomba de Mario: un obstáculo en movimiento. Aun así funciona, porque obliga al jugador a medir el momento de pasar.

### 3.2 `Flyer` (la arpía): movimiento con una fórmula

Hereda la patrulla del `Walker` y le suma una ondulación vertical con la función seno:

```lua
e.wave = e.wave + dt * e.wave_speed
e.y = e.base_y + math.sin(e.wave) * e.amplitude
```

`math.sin` va y viene suavemente entre -1 y 1. Multiplicado por `amplitude` (32 px), el enemigo sube y baja 32 px alrededor de su altura base, y `wave_speed` (3) controla la rapidez de la oscilación. Los dos son física del personaje (`data/physics/arpia.json`).

`e.wave` empieza en un valor **aleatorio** (`math.random() * math.pi * 2`). Si no, todos los voladores ondularían sincronizados, como en un desfile, y se notaría que son una máquina. Un poco de aleatoriedad es un recurso muy barato para que los enemigos parezcan vivos.

### 3.3 `Chaser`: percibir y perseguir

Primera IA que **percibe**: tiene un radio de visión y, si estás dentro, va hacia ti.

```lua
-- PERCIBIR: ¿está a menos de `sight` píxeles?
if util.vec_dist_sq(me, target) < e.sight * e.sight then
  -- DECIDIR Y ACTUAR: dirección hacia el jugador, a velocidad constante
  local dir = util.vec_normalize({ x = target.x - me.x, y = target.y - me.y })
  e.vx, e.vy = dir.x * e.speed, dir.y * e.speed
else
  e.vx, e.vy = 0, 0
end
```

Las matemáticas:
- `target - me` es un **vector**: una flecha que va del enemigo al jugador. Su longitud es la distancia entre ellos.
- **Normalizar** es dejar la flecha con longitud 1 sin cambiar su dirección. Así, multiplicar por `speed` da siempre la misma velocidad, estés cerca o lejos.
- La distancia se compara **al cuadrado** (`dist² < sight²`) para no calcular raíces cuadradas, que son caras. El resultado es el mismo.

Este comportamiento se llama ***seek*** (buscar), el más básico de los *steering behaviors* (comportamientos de dirección). Su contrario es *flee* (huir): restar en vez de sumar.

### 3.4 `Guard`: máquina de estados

El `Guard` (la IA del esqueleto) tiene "planes" distintos según la situación. Es la técnica más usada en juegos de acción y se explica en la sección siguiente.

Con `shot_rate` mayor que 0 (los stats `shot_*`, como la torreta), además **dispara** mientras patrulla o está aturdido, nunca mientras avisa o embiste. Lo normal es 0. Un jefe lo cambia en una de sus **fases** (`phases`: al bajar su vida, cambian sus stats; ver [autoscroll.md](autoscroll.md), sección 11). Así es el Rey Esqueleto de Kiko ([capítulo 9](../mapachil/kiko/capitulo-09.md)): primero solo embiste, luego lanza huesos y al final tres a la vez.

---

## 4. Máquinas de estados

### 4.1 La idea

Una **máquina de estados finitos** (FSM, *finite state machine*) divide el comportamiento en **estados**. El enemigo está siempre en uno solo, y cada estado tiene:
- **qué hace** mientras está en él,
- **cuándo pasa a otro** (las *transiciones*).

El ciclo del guardia:

```
                  ve al jugador                    pasan 0,6 s
   ┌────────┐  (o recibe un disparo)  ┌────────┐               ┌────────┐
   │ PATROL │ ──────────────────────→ │ ALERT  │ ────────────→ │ CHARGE │
   │ camina │                         │ se para│               │ embiste│
   └────────┘                         │ apunta │               │ rápido │
        ↑                             │  "!"   │               └────────┘
        │                             └────────┘                    │
        │          pasan 1,2 s        ┌─────────┐   pasan 0,9 s     │
        └──────────────────────────── │ RECOVER │ ←─────────────────┘
                                      │ aturdido│
                                      │   "?"   │
                                      └─────────┘
```

| Estado | Qué hace | Animación del esqueleto |
|---|---|---|
| `patrol` | camina entre dos límites | caminar |
| `alert` | se para, se gira hacia ti y muestra "!" | preparar la espada |
| `charge` | embiste a 300 px/s en una dirección fija | estocada |
| `recover` | se queda quieto y muestra "?" | caído y levantándose |

¿Por qué no escribirlo todo con `if` anidados? Con dos o tres comportamientos se puede, pero se vuelve imposible de seguir enseguida. Con estados:
- cada estado es simple y se lee por separado;
- las transiciones son explícitas y fáciles de cambiar;
- depurar es trivial: basta con imprimir el estado actual;
- encaja con las animaciones: un estado, una animación.

### 4.2 Cómo está programada (`core/kit/entities/enemies/guard.lua`)

Dos campos de datos bastan:

```lua
e.state = "patrol"   -- estado actual (un texto)
e.state_t = 0        -- segundos que lleva en ese estado
```

Una función para cambiar de estado, que reinicia el reloj:

```lua
local function set_state(e, state)
  e.state = state
  e.state_t = 0
end
```

Y en `update`, un bloque por estado:

```lua
e.state_t = e.state_t + dt

if e.state == "patrol" then
  e.vx = e.facing * e.speed
  if sees(e, p) then set_state(e, "alert") end

elseif e.state == "alert" then
  e.vx = 0
  face_player(e, p)
  if e.state_t >= e.alert_time * reaction then
    e.charge_dir = e.facing          -- fija la dirección AHORA
    set_state(e, "charge")
  end

elseif e.state == "charge" then
  e.vx = e.charge_dir * e.charge_speed
  if e.state_t >= e.charge_time then set_state(e, "recover") end

elseif e.state == "recover" then
  e.vx = 0
  if e.state_t >= e.recover_time * reaction then set_state(e, "patrol") end
end

-- ACTUAR: misma física que el jugador, con la gravedad del personaje
Physics.step(e, ctx.level, dt, { gravity = e.gravity, max_fall = e.max_fall })
```

`e.alert_time`, `e.charge_time`, `e.recover_time`, `e.sight` y `e.sight_height` son **números del personaje** (`stats` en `data/characters/esqueleto.json`); `e.speed`, `e.charge_speed` y `e.gravity`, de su **física** (`data/physics/esqueleto.json`). La IA no tiene ningún número fijo: así, un "esqueleto rápido" es solo otro archivo de datos.

La **pose** del guardia es su estado: `Guard.pose(e)` devuelve `e.state`, y el personaje dice qué animación va con cada una (`"alert": "windup"`).

La IA solo decide la **velocidad** (`e.vx`); la física (gravedad, suelo, plataformas) la aplica `Physics.step`, igual que al jugador. Es la separación de la sección 3 de [fisicas-y-colisiones.md](fisicas-y-colisiones.md): la intención por un lado y lo que impone el mundo por otro.

### 4.3 Percepción: ¿me ve?

```lua
local function sees(e, p)
  local dx = (p.x + p.w / 2) - (e.x + e.w / 2)        -- distancia horizontal (con signo)
  local dy = math.abs((p.y + p.h) - (e.y + e.h))      -- diferencia de altura de los pies
  local in_front = dx * e.facing > 0                  -- ¿estás en el lado al que mira?
  return in_front and math.abs(dx) < e.sight and dy < e.sight_height
end
```

Tres condiciones que imitan la vista real:
- **Delante:** si te acercas por la espalda, no te ve. `dx * e.facing > 0` es positivo solo si `dx` y `facing` tienen el mismo signo.
- **Cerca:** a menos de `sight` (300 px).
- **A su altura:** si estás en una plataforma alta, no te ve. Esto da al jugador formas de evitarlo.

Hay una percepción más: **reaccionar a un evento**. Si le disparas mientras patrulla, se gira y pasa a alerta (`Guard.on_hit`). Sin esto, podrías matarlo por la espalda sin que hiciera nada, y se notaría tonto.

### 4.4 Diseño justo: aviso y castigo

Dos detalles convierten un ataque frustrante en uno divertido:

- **Aviso (*telegraph*).** El estado `alert` existe solo para avisar. Durante 0,6 s el guardia se para, prepara la espada y muestra "!". Es el tiempo que tiene el jugador para reaccionar: saltar, alejarse o disparar. Un ataque sin aviso se siente injusto aunque sea esquivable.
- **Dirección fijada.** Al empezar la embestida se guarda `charge_dir`, y el guardia **no corrige** después. Si saltas o te apartas, pasa de largo. Si te siguiera durante la embestida, sería imposible de esquivar.
- **Ventana de castigo.** Tras embestir, el guardia se queda 1,2 s aturdido (`recover`). Es la recompensa por esquivar bien: un momento para atacarle sin riesgo.

Este patrón (aviso → ataque comprometido → vulnerabilidad) es el corazón del diseño de enemigos y jefes en casi todos los juegos de acción.

### 4.5 Consejos para tus propias máquinas de estados

- **Mide el tiempo en segundos (`state_t`), no en frames.** Así el comportamiento no depende de la velocidad del ordenador.
- **Añade algo de azar** para que no sea predecible del todo, por ejemplo un tiempo de alerta entre 0,5 y 0,8 s:
  `e.alert_t = e.alert_time * (0.8 + math.random() * 0.4)`, calculado al entrar en el estado.
- **Depura imprimiendo las transiciones.** Un `print(e.state, "->", state)` dentro de `set_state` muestra en la terminal todo lo que decide. Las pruebas de este proyecto lo hacen así.
- **Dibuja la percepción en modo desarrollo:** `if usagi.IS_DEV then gfx.line(...) end` para ver el alcance de visión mientras ajustas.
- **Si el enemigo necesita muchos estados** (un jefe con fases), cada estado puede ser una tabla con funciones `enter`, `update` y `exit`, en lugar de un `if/elseif` largo.

---

## 5. Enemigos hechos con datos

### 5.1 Un enemigo nuevo con una IA que ya existe (sin programar)

Con el **editor de personajes** (`tools/character-editor.py`, ver [herramientas.md](herramientas.md), sección 6b):
1. *Nuevo…* (o *Duplicar…* un enemigo parecido), con un id como `esqueleto_rapido`.
2. Elige su **comportamiento** (la IA), su **sprite** (o una caja de color) y su caja de colisión.
3. En **Animaciones**, qué animación del sprite va con cada pose de la IA.
4. En **Comportamiento**, sus números: vida, puntos, daño, visión, tiempos...
5. En **Física**, cómo se mueve: velocidad, gravedad, embestida...
6. Guarda. Ya sale en la paleta del editor de niveles, en "Enemigos".

Lo que se guarda (`data/characters/<id>.json` y `data/physics/<id>.json`) está explicado en herramientas.md. El juego lo crea así (`Enemies.spawn` en `core/kit/entities/enemies/init.lua`):

```
valores por defecto de la IA (Guard.stats, Guard.physics.side)
   + stats del personaje (data/characters/<id>.json)
   + su física en la vista del nivel (data/physics/<id>.json → "side")
   × dificultad (core/kit/game/difficulty.lua)
   → e.speed, e.hp, e.sight, e.alert_time...
```

### 5.2 Una IA nueva (programando)

1. **Crea el archivo** `core/kit/entities/enemies/mi_ia.lua`:
   ```lua
   local class = require("core.class")
   local Enemy = require("entities.enemies.base")

   local MiIA = class.new(Enemy)       -- o class.new(Walker) para heredar su patrulla

   -- Valores por defecto: combate (stats) y movimiento (physics, por vista).
   -- Cada personaje que use esta IA puede cambiarlos.
   MiIA.stats = { hp = 2, points = 250, sight = 200 }
   MiIA.physics = { side = { speed = 80, gravity = 1200, max_fall = 600 } }

   function MiIA.init(e, opts)
     MiIA.super.init(e, opts)
     e.state = "idle"
     e.state_t = 0
   end

   -- Pose actual: la clase base pone la animación que el personaje tenga para ella.
   function MiIA.pose(e)
     return e.state
   end

   function MiIA.update(e, ctx, dt)
     -- percibir, decidir, actuar (con e.speed, e.sight...: nada de números fijos)
   end

   return MiIA
   ```
2. **Regístrala** en `core/kit/entities/enemies/init.lua`, en la tabla `behaviors`:
   `mi_ia = require("entities.enemies.mi_ia"),`
3. **Descríbela** en `games/game_poc/assets/behaviors.json` para que el editor de personajes la ofrezca: etiqueta, vistas, poses y, para cada número de `stats` y de `physics`, su rango (`min`, `max`, `step`, `default`, `unit`, `help`). Mira la de `guard`.
4. **Crea un personaje** que la use (sección 5.1) y ponlo en un nivel.
5. Si su forma de moverse es nueva, añade su simulación a `tools/physicsui.py` para que la pestaña Física la enseñe.

No hace falta dibujar: la clase base anima el sprite del personaje según `pose(e)` y, si no tiene sprite, dibuja una caja de su color. Si quieres añadir algo encima (el "!" del guardia), sobrescribe `draw` y llama primero a `MiIA.super.draw(e, cam)`.

---

## 6. Nivel de dificultad

### 6.1 La idea: mismo código, otros números

La forma más limpia de tener varias dificultades es **no tocar la lógica de la IA**, sino los **parámetros** que usa. Un guardia en "difícil" hace exactamente lo mismo que en "fácil", pero ve más lejos, reacciona antes, corre más y aguanta más golpes.

Lo que hay que evitar es repartir `if difficulty == "hard" then ...` por todo el código: se olvida en algún sitio y se vuelve imposible de ajustar. Aquí todo se concentra en `core/kit/game/difficulty.lua`, como una tabla de **multiplicadores**:

| Parámetro | Fácil | Normal | Difícil | Qué cambia |
|---|---|---|---|---|
| `enemy_speed` | ×0,75 | ×1 | ×1,3 | velocidad de todos los enemigos |
| `enemy_hp` | ×0,5 | ×1 | ×1,5 | disparos para matarlos (mínimo 1) |
| `sight` | ×0,7 | ×1 | ×1,3 | alcance de visión (`Chaser`, `Guard`) |
| `reaction` | ×1,6 | ×1 | ×0,6 | tiempo de aviso y de aturdimiento del `Guard` |
| `score` | ×0,5 | ×1 | ×1,5 | puntos por enemigo (más riesgo, más premio) |

Las **vidas** no están aquí: son del personaje jugador, una cifra por dificultad (`"lives": {"easy": 5, "normal": 3, "hard": 2}`, pestaña Controles del editor de personajes). Así, cada jugador puede tener las suyas.

Un multiplicador de 1 es "sin cambios", así que el preset `normal` es justo el juego tal como está diseñado. Para retocar la dificultad basta con cambiar estos números, y gracias a la recarga en vivo se puede hacer con el juego en marcha.

### 6.2 Cómo llega a cada enemigo

```
título: el jugador elige con ← →
   │
   ▼
State.difficulty = "hard"         ← solo el nombre (se guarda en save.json)
   │
   ├──→ PlayerStats.new(id, nombre) → vidas iniciales: lives[nombre] del personaje jugador
   │
   ├──→ Enemies.spawn(...)        → al CREAR cada enemigo:
   │        scale_stats:          speed, hp y points multiplicados
   │        scale_after_init:     sight multiplicado
   │
   └──→ ctx.difficulty            → en CADA FRAME:
            el Guard multiplica alert_time y recover_time por `reaction`
```

Hay dos momentos distintos:
- **Al crear el enemigo** se ajustan los valores que no cambian durante su vida (velocidad, vida, visión).
- **En cada frame** se leen los que intervienen en decisiones (tiempos de reacción), a través de `ctx.difficulty`.

### 6.3 Qué parámetros pesan más en la dificultad percibida

No todos los números se notan igual. De más a menos efecto, más o menos:
1. **Tiempo de reacción y de aviso.** Es lo que decide si un ataque se puede esquivar. Bajar el aviso de 0,6 a 0,36 s cambia muchísimo la sensación.
2. **Recursos del jugador:** vidas, tiempo de invulnerabilidad tras un golpe, energía.
3. **Cantidad de enemigos a la vez.** Dos enemigos fáciles juntos son más difíciles que uno difícil.
4. **Velocidad de los enemigos.**
5. **Vida de los enemigos.** Subirla mucho hace el juego más largo y tedioso, no más difícil. Úsala con moderación.

Ideas para ampliarlo:
- **Enemigos solo en dificultades altas:** un campo en el objeto del nivel, `{ "type": "esqueleto", "x": 900, "min_difficulty": "hard" }`, que la escena `level` respete al crear los enemigos.
- **Comportamientos nuevos en difícil:** por ejemplo, que el guardia encadene dos embestidas. Es un cambio de lógica, así que hazlo con un parámetro del preset (`double_charge = true`), no con un `if` sobre el nombre.

### 6.4 Dificultad dinámica

Otra técnica es que el juego **ajuste la dificultad solo**, según cómo juega la persona (*dynamic difficulty adjustment*). Por ejemplo, si muere tres veces en el mismo tramo, dar un poco más de tiempo de aviso a los enemigos, o soltar una vida extra. Muchos juegos lo hacen de forma discreta (Resident Evil 4, Mario Kart).

Con esta estructura sería sencillo: guardar las muertes recientes en `State` y multiplicar el preset por un factor extra. Si lo haces, que sea **sutil**: si el jugador nota que el juego le "deja ganar", la victoria pierde valor.

### 6.5 Cómo se probó

Con un bot que avanza y dispara solo:
- **Normal:** el guardia pasa a alerta al recibir el primer disparo (4 de vida) y muere antes de embestir.
- **Difícil:** el jugador empieza con 2 vidas, el guardia tiene 6 de vida y embiste a los 0,37 s de verte (0,6 × 0,6).
- **Fácil:** 5 vidas, y el guardia muere con 2 disparos.

Con el bot sin disparar se ve el ciclo completo:
`patrol → alert (0,62 s) → charge (0,92 s) → recover (1,2 s) → patrol`.

---

## 7. Siguientes pasos posibles

- **Enemigos que disparan.** Las balas ya tienen un campo `from = "enemy"`, pero `Combat.resolve` solo comprueba las del jugador contra los enemigos. Habría que añadir el caso contrario (balas enemigas contra el jugador) y un estado `shoot` con su propio aviso.
- **Enemigo que salta** hacia el jugador usando `Physics.step` y un estado `jump`.
- **Muerte con trozos:** el pack del esqueleto incluye trozos de hueso (`debris_*`) para hacer que se desmonte al morir.
- **Rutas en la vista desde arriba.** Cuando haya paredes, el `Chaser` se atascará yendo en línea recta. La solución clásica es el algoritmo **A\*** (*A-star*) sobre una cuadrícula para encontrar un camino.
- **Comportamiento de grupo:** que los enemigos no se amontonen (se repelen entre sí) o que se coordinen (uno distrae y otro ataca).
