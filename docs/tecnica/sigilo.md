# Sigilo (estilo Metal Gear)

Ver sin ser visto en la vista desde arriba:
- **centinelas** que patrullan y ven con un **cono** que las paredes cortan;
- **esconderse** en la hierba alta;
- **alarma** con fases;
- **ruido**;
- **tarjetas** para las puertas.

Ejemplo: el nivel `demo_sigilo`.

## 1. Ver (`core/stealth.lua`)

**El cono.** `Stealth.in_cone(ojo, dirección, distancia, apertura, x, y)`. Un punto está dentro si está a menos de la distancia y el ángulo con la dirección en la que mira es menor que la mitad de la apertura. Se compara el coseno: `(d · dir) / (|d| |dir|) >= cos(apertura / 2)`. Así no hace falta calcular ángulos.

**Las paredes cortan la vista.** `Tilemap.ray(tm, x0, y0, x1, y1)` recorre el segmento a pasos de un cuarto de baldosa y mira si algún punto cae en una celda sólida o una pendiente. Los suelos y las plataformas no tapan.

**¿Te ve?** `Stealth.can_see` mira **tres puntos** del cuerpo (cabeza, centro y pies) y basta con ver uno. Así, asomar la cabeza por encima de una caja también cuenta.

**Esconderse.** Un suelo con `"hide": true` en `elements.json` (la **hierba alta**) esconde a quien está **quieto** encima, con los pies. Moviéndose, se le ve. Lo calcula `Stealth.hidden` y la escena lo apunta en `p.hidden`.

## 2. La alarma

Es **del nivel**, no de cada guardia (`State.level.alarm`):

```
normal ──(un centinela te ve)──► alerta ──(nadie te ve durante alert_time s)──► evasión
   ▲                               ▲                                               │
   └────────(acaba evasion_time)───┼──────────────(te vuelven a ver)───────────────┘
```

| Fase | Qué hacen los centinelas |
|---|---|
| normal | patrullan su ruta |
| **alerta** | todos van a por ti, más deprisa: a ti si te ven, o a donde te vieron por última vez |
| **evasión** | van a donde te vieron y miran alrededor |

Mientras alguien te ve, la alerta se alarga (`Stealth.raise` pone su tiempo a cero). Arriba se ve `ALERTA! 4.2` o `EVASION 6.0`.

Por nivel, `"stealth": {"alert_time": 5, "evasion_time": 8, "shot_noise": 260}`.

**Disparadores:**
- la condición `"when": "alarm"` (`"phase": "alert"`) salta al entrar en esa fase. Sirve para traer **refuerzos** (`spawn`), sonidos...;
- la opción `"requires": "key_card1"` hace que un disparador solo salte si llevas esa tarjeta.

## 3. Ruido

Disparar hace ruido en un radio (`shot_noise` px). Un centinela que lo oye en fase normal (stat `hearing` = 1) va a mirar ("?"), mira alrededor y vuelve a su ruta.

## 4. El centinela (`core/kit/entities/enemies/sentinel.lua`, comportamiento `sentinel`)

- **Ruta:** en el nivel, el objeto del centinela lleva `"route": [[x, y], ...]` (baldosas) y `"wait"` (segundos en cada punto, mirando alrededor). Recorre los puntos en bucle.
- **Sin ruta:** se queda en su sitio mirando hacia `"dir"` (`up`, `down`, `left`, `right`).
- **Stats:** `sight` (distancia del cono), `fov` (apertura en grados), `hearing`, y vida, puntos y daño.
- **Física `top`:** `speed` (patrulla) y `alert_speed` (en alerta).
- **Se mueve** con `Tilemap.move_top` (las paredes lo paran). No busca camino: si una pared se interpone, se queda ahí. El modo debug dibuja su cono (lleno si te ve).
- **Personaje de ejemplo:** `centinela` (caja azul oscura).

## 5. Objetos

| Objeto | Qué hace |
|---|---|
| Tarjeta de nivel 1, 2, 3 | da `key_card1`... Las puertas con **Cerradura** "tarjeta 1" se abren al tocarlas con ella. |
| Ración | una vida más |

Las llaves, tarjetas y mejoras también sirven en niveles sueltos (fuera de un mundo): se guardan en `State.stats.abilities` mientras dura la partida.

## 6. En el editor de niveles

- **Hierba alta:** en *Suelos (se pisan)* de la vista desde arriba.
- **Centinela:** en *Enemigos*. Con él elegido:
  - **Ctrl + clic** en el nivel añade puntos a su **ruta** (línea azul, numerada);
  - en el panel de la derecha se quitan, y se eligen la espera y hacia dónde mira sin ruta.
- **Puertas:** *Cerradura* con tarjeta 1, 2 o 3.

## 7. Pruebas

**Lua** (`test_stealth.lua`, y `test_mechanisms.lua` para `requires` y `alarm`):
- el rayo contra las paredes;
- el cono;
- no ver tras una pared ni al escondido;
- esconderse (quieto en la hierba alta);
- las fases de la alarma y el ruido.

**Bot, en parejas con contraprueba** (los niveles están en `tests/game/levels/`; las variantes, en `fixtures.json` con `replace_tiles`):

| Escenario | |
|---|---|
| `stealth_wall` / `stealth_open` | cruza por delante de un centinela que mira hacia él: con un muro en medio no salta la alerta y llega a la meta (`forbid_alarm`); sin el muro, salta (`expect_alarm`) |
| `stealth_hide` / `stealth_exposed` | quieto delante de un centinela: en la hierba alta no le ve; sin hierba, sí |
| `stealth_demo` | el nivel de ejemplo funciona, con captura de los conos |

## 8. Música de la alerta

`"stealth": {"alert_music": "jefe"}` en el nivel: al saltar la alerta suena esa pista. Sigue en la evasión y, al volver a la calma, vuelve la del nivel (`Music.back_to_level`, [musica-del-juego.md](musica-del-juego.md)). Prueba: `stealth_music`.

## 9. Buscar camino (`core/pathfind.lua`)

Antes, un centinela que iba hacia un ruido o hacia ti se quedaba atascado si había una pared en medio. Ahora, si la línea recta está tapada (`Tilemap.ray`), busca un camino con **A*** sobre la rejilla del mapa y lo sigue punto a punto. Lo recalcula cada medio segundo (`REPATH`) y, si el objetivo se ha movido más de una baldosa, antes, pero no más de una vez cada 0,2 s (`MIN_REPATH`).

- **8 direcciones**, pero en diagonal solo si las dos celdas de al lado están libres: así no corta la esquina de una pared.
- **Su tamaño cuenta.** Los pies de un centinela miden 40 px y las baldosas 32: por el centro de una celda rozaría la pared de al lado. `Pathfind.find(..., size)` solo usa las celdas donde cabe (centrado o desplazado un poco) y coloca cada punto del camino donde cabe. Pasa por un hueco de 2 baldosas, pero no por uno de 1.
- Se busca y se sigue desde los **pies**, que es lo que choca en la vista desde arriba.
- Stat **`pathfind`** (1 por defecto; 0 = en línea recta, como antes).
- **Rendimiento.** Lo hacen varios centinelas a la vez, cada pocos fotogramas, así que tiene que ser barato:
  - las celdas pendientes van en un **montículo** (heap): sacar la mejor no obliga a recorrer toda la lista;
  - dónde cabe el centinela en cada celda (`spot`, hasta 9 pruebas con varias baldosas cada una) se calcula **una vez por búsqueda**, y no una por cada vecino que la mira;
  - si **no hay camino**, no se vuelve a buscar hasta pasado `REPATH`.
- **El fallo que hubo.** Si no había camino, el centinela lo buscaba en **cada fotograma**, y cada búsqueda repetía `spot` miles de veces. Con 3 centinelas, la demo de sigilo gastaba unos 14 ms por fotograma solo en eso y el juego iba a tirones. Ahora gasta 0,23 ms de media.
- Pruebas:
  - `test_pathfind.lua`: recto, rodear, esquinas, sin salida y tamaño;
  - `stealth_path`: dispara detrás de una pared, y el centinela la rodea y le alcanza;
  - `stealth_path_off`: con `pathfind` = 0, se atasca;
  - **`stealth_perf`**: la lógica de la demo, con los centinelas persiguiendo, tarda menos de 3 ms por fotograma (la opción `perf` del arnés).

## 10. Radio

Una cinemática con **`"style": "radio"`** (y `"frequency": "140.85"`) se dibuja como el códec de Metal Gear:
- pantalla oscura;
- los dos retratos arriba, en marcos verdes (un hueco sin nadie, con interferencias);
- la frecuencia en medio, con barras de señal que se mueven mientras alguien habla;
- el texto debajo y líneas de barrido por encima.

Los pasos son los de siempre (`portrait`, `say`...). Se lanza como cualquier cinemática: con `on_start` del nivel o con la acción `cutscene` de un disparador ("al entrar en esta zona, te llaman"). En el editor de cinemáticas: **Estilo** → radio, y la frecuencia. Ejemplo: `radio_mision`, al empezar `demo_sigilo`. Prueba: `radio_call`.

## 11. Inventario con objeto equipado (`core/kit/game/inventory.lua`)

Con `"inventory": {"enabled": true}` en `game.json`, o `"inventory": true` en el nivel (`demo_sigilo` lo lleva):
- Los objetos son las **llaves y tarjetas** conseguidas y las **raciones**, que ya no dan la vida al momento: se guardan.
- **Saltar** (en la vista desde arriba, que no salta), **pulsado un momento**, pasa al objeto siguiente (al soltarlo); después del último, ninguno. El recuadro **EQUIPO**, abajo a la derecha, enseña el equipado.
- **Saltar mantenido medio segundo** (`Inventory.USE_HOLD`) **usa** el objeto equipado (`Inventory.use`). Una ración da una vida más en ese momento, si te falta alguna. Una tarjeta no se usa así y lo avisa. Se usa una vez por pulsación y, al soltar, no cambia de objeto (`Inventory.press` lleva la cuenta de cada jugador).
- Una puerta con cerradura solo se abre con **su tarjeta equipada**. Si la llevas sin equipar, avisa: "EQUIPA: Tarjeta de nivel 1".
- Una **ración equipada** se gasta sola cuando ibas a perder una vida (`Inventory.absorb`, en `Combat.hurt_player`).

Sin inventario, todo sigue como antes: las llaves abren con llevarlas y las raciones dan la vida al cogerlas.

Las llaves se guardan en las habilidades (`WorldPlay.owned("key_")`), así que se conservan con el mundo; el equipado y las raciones, en `State.stats.inventory`.

Pruebas: `test_inventory.lua` (también pulsar y mantener, y usar con las vidas al máximo), `inventory_use` (equipa una ración y se la come: 3 → 4 vidas) y su contraprueba `inventory_use_short` (solo pulsaciones cortas: no se la come), y los escenarios `inventory_card` (la equipa y pasa), `inventory_card_unequipped` (sin equiparla, la puerta no se abre) e `inventory_off` (sin inventario, abre con llevarla).

## 12. Más adelante

- Marcas del jugador en el mapa, tiendas y monedas (con el inventario).
