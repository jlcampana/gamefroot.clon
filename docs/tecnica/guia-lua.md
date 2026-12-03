# Lua para este proyecto

Guía rápida para alguien que ya programa en otros lenguajes y nunca ha usado Lua. Solo cubre lo que aparece en el código de `games/game_poc/src/`, con ejemplos sacados de él. La referencia completa es el [manual de Lua 5.5](https://www.lua.org/manual/5.5/).

Lua es un lenguaje pequeño, dinámico (sin tipos declarados) y muy usado para programar juegos. Usagi lleva Lua 5.5 dentro: no hace falta instalar nada para ejecutar el juego.

## 1. Variables: `local` o global

```lua
local speed = 90       -- variable local: solo existe en este archivo o bloque
State = {}             -- sin "local": variable GLOBAL, visible desde todos los archivos
```

En Lua, **cualquier variable sin `local` es global**, incluso dentro de una función. Es la causa de error más típica: olvidar `local` crea un global sin querer. Las convenciones del proyecto:

- `local` para casi todo.
- Globales **solo** a propósito y con mayúscula: `State` (el estado del juego), `SwitchScene` (la función de cambiar de escena).
- Constantes en MAYÚSCULAS: `local GRAVITY = 1200`.

El editor (extensión `sumneko.lua`) avisa si creas un global en minúsculas.

## 2. Tipos básicos

| Tipo | Ejemplo | Nota |
|---|---|---|
| `nil` | `nil` | "nada". Una variable sin asignar vale `nil`. Equivale a `null`. |
| `boolean` | `true`, `false` | Solo `nil` y `false` son falsos. **El `0` y `""` son verdaderos.** |
| `number` | `42`, `3.14` | Enteros y decimales comparten tipo. |
| `string` | `"hola"` | Se concatenan con `..`: `"Score: " .. score`. |
| `table` | `{ x = 1 }` | La única estructura de datos (ver abajo). |
| `function` | `function() end` | Las funciones son valores: se guardan en variables y tablas. |

Operadores que cambian respecto a otros lenguajes:
- distinto es `~=` (no `!=`),
- los lógicos son `and`, `or` y `not`,
- `x and a or b` funciona como el ternario `x ? a : b` (siempre que `a` no sea `false` ni `nil`):
  ```lua
  local color = b.from == "player" and gfx.COLOR_YELLOW or gfx.COLOR_ORANGE
  ```
- `#lista` devuelve la longitud de una lista.
- `%` es el módulo; con negativos devuelve un valor positivo (`-3 % 10 == 7`). El parallax lo aprovecha.

## 3. Tablas: la única estructura de datos

Una tabla hace a la vez de diccionario, de array y de objeto.

```lua
-- Como diccionario / objeto (claves de texto):
local player = { x = 10, y = 20, facing = 1 }
player.x = player.x + 5      -- igual que player["x"]
player.lives = 3             -- se pueden añadir campos en cualquier momento
player.lives = nil           -- y borrarlos asignando nil

-- Como lista: OJO, los índices empiezan en 1, no en 0.
local bullets = {}
table.insert(bullets, b)     -- añade al final
local first = bullets[1]
table.remove(bullets, 1)     -- quita la posición 1
```

Las tablas se pasan **por referencia**: si una función recibe `p` y hace `p.x = 5`, cambia la tabla original. Toda la física del proyecto se basa en esto: `Physics.step(body, ...)` modifica el `body` que le pasas.

## 4. Bucles

```lua
for i = 1, 10 do ... end                 -- de 1 a 10, ambos incluidos
for i = #list, 1, -1 do ... end          -- hacia atrás (para borrar mientras recorres)
for i, e in ipairs(enemies) do ... end   -- recorre una lista en orden: i = índice, e = elemento
for k, v in pairs(stats) do ... end      -- recorre todas las claves de una tabla, sin orden
while x < 10 do ... end
```

`_` es el nombre habitual para lo que no se usa: `for _, e in ipairs(list)`.

**¿Por qué recorrer hacia atrás para borrar?** Al quitar el elemento 3, los siguientes se desplazan una posición. Hacia delante te saltarías uno; hacia atrás no. Lo verás en `Enemies.update_all` y en `Combat.resolve`.

## 5. Funciones

```lua
local function clamp(v, lo, hi) ... end    -- función local

function Player.update_side(p, intent, level, dt, bullets) ... end  -- función guardada en la tabla Player

local w, h = usagi.measure_text("hola")    -- pueden devolver varios valores
```

Si a una función le pasas menos argumentos de los que espera, los que faltan valen `nil`. Si le pasas más, los sobrantes se ignoran.

## 6. Módulos: `require`

Cada archivo es un módulo: crea una tabla, le pone funciones y la devuelve al final.

```lua
-- core/kit/game/player_stats.lua
local PlayerStats = {}
function PlayerStats.new() return { lives = 3, score = 0 } end
return PlayerStats

-- en otro archivo:
local PlayerStats = require("game.player_stats")   -- el punto equivale a una carpeta
State.stats = PlayerStats.new()
```

`require("entities.enemies")` carga `core/kit/entities/enemies/init.lua` cuando hay una carpeta con ese nombre. Lua guarda en caché cada módulo: aunque varios archivos lo pidan, solo se ejecuta una vez.

En Usagi, el código se carga **siempre** con `require`, nunca con `dofile` ni `io`, porque esos fallan en la versión web y en los ejecutables exportados.

## 7. "Clases" y herencia (metatablas)

Lua no tiene clases. Se imitan con **metatablas**: una tabla puede tener otra asociada que dice qué hacer cuando buscas una clave que no existe. Con `__index` le dices "si no está aquí, búscala en esta otra tabla", y eso es la herencia:

```lua
local Enemy = {}
function Enemy.update(e, ctx, dt) ... end

local Walker = setmetatable({}, { __index = Enemy })
-- Walker no define update, así que Walker.update encuentra Enemy.update.
```

`core/class.lua` (la librería común, ver CLAUDE.md) lo envuelve: `local Walker = class.new(Enemy)` y luego `Walker.super.update(...)` para llamar a la versión de la base.

**Por qué en este proyecto las instancias NO llevan metatabla.** Usagi recarga el código al guardar un archivo, sin reiniciar el juego. Si un enemigo apuntara a su clase con una metatabla, seguiría usando la clase vieja después de la recarga. Por eso:
- **Instancias:** tablas de datos con un campo `behavior = "walker"` (y `kind`, el personaje: `"caminante"`).
- **Clases:** tablas con las funciones.
- El registro (`core/kit/entities/enemies/init.lua`) busca la clase por `behavior` en cada frame, y siempre encuentra la versión actual.

## 8. `:` y `.`

Verás `obj:metodo(x)` en código de Lua ajeno: equivale a `obj.metodo(obj, x)`, es decir, pasa el propio objeto como primer argumento (`self`). En este proyecto **no** se usa: siempre se escribe `Player.update(p, ...)` con el cuerpo como argumento explícito, porque los datos y las funciones van separados.

## 9. Extras de Usagi

- `+=`, `-=`, `*=`, `/=` y `%=` no son Lua estándar: Usagi los traduce antes de ejecutar. Solo funcionan como **sentencia al principio de línea**, no dentro de un `if ... then x += 1 end`.
- Las funciones del motor son globales en minúscula: `gfx` (dibujar), `input` (mandos), `sfx` y `music` (sonido), `util` (matemáticas y colisiones), `effect` (temblores, destellos) y `usagi` (información y guardado). Las firmas están en `games/game_poc/src/meta/usagi.lua` y el editor las autocompleta.
- `pcall(f, ...)` ejecuta `f` y captura los errores en lugar de detener el juego (se usa al leer los `data/anims/*.json`: si falta uno, el juego sigue y dibuja rectángulos).
- `assert(cond, "mensaje")` lanza un error si `cond` es falso. Es muy útil en un lenguaje dinámico para detectar pronto un `nil` inesperado.
