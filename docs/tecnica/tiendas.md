# Monedas y tiendas

Un juego puede tener **monedas** para coger y **vendedores** que las cambian por cosas: el mapa de la zona, la brújula, una ración, una llave, una mejora... Como en Zelda o en Hollow Knight.

## Las monedas

- **Objeto Moneda** (`"pickup": "coin"`, con `"value"`: cuántas vale, 1 por defecto). Se pone con el editor de niveles, como cualquier objeto.
- **Que las suelte un enemigo:** el stat **`drop`** de su personaje, con el valor `"coin"` ("Suelta al morir" → "una moneda" en el editor de personajes).
- Son **del grupo**: `State.stats.coins` (`PlayerStats.add_coins` y `spend_coins`). Se ven en el marcador, debajo de los puntos del jugador 1 ("MONEDAS 12"), cuando hay alguna.

## Los vendedores

Un vendedor es un objeto del nivel con `"shop": true` en `elements.json` (en `game_poc`, el **Puesto del vendedor**). En el nivel lleva su lista:

```json
{ "type": "shop", "x": 1344, "y": 320,
  "items": [ {"item": "life", "price": 5},
             {"item": "compass", "price": 8},
             {"item": "ability:key_red", "price": 20} ] }
```

- **`item`** es lo mismo que el `pickup` de un objeto: `map`, `compass`, `life`, `power`, `bomb`, `ability:<nombre>`... Se puede vender cualquier cosa que se pueda coger, porque la tienda da lo comprado con la misma función que los objetos del suelo (`Pickups.give`).
- **`price`**: cuántas monedas cuesta.
- **`once`**: se vende **una sola vez** en la partida. El mapa, la brújula y las habilidades se venden una vez siempre, porque no tiene sentido comprarlos dos veces. Las raciones o las bombas se pueden comprar varias veces, salvo con `once`.

**En el juego:** al tocar al vendedor sale "ARRIBA: tienda". Dentro, el juego se para:
- arriba y abajo eligen;
- **saltar** compra;
- **disparar** (o el botón del mapa) sale.

Lo que no se puede comprar sale en gris, y al intentarlo avisa: "faltan monedas", "agotado" o "ya lo tienes".

**En el editor de niveles:** pon el objeto **Vendedor (tienda)** y haz clic en él. A la derecha está su lista: qué vende (un desplegable con todo lo que se puede coger), el precio y la casilla "una vez". "Añadir artículo" pone uno nuevo y "−" lo quita.

## Por dentro (`core/kit/game/shop.lua`)

- `Shop.can_buy(stats, nivel, vendedor, artículo)` dice si se puede comprar, y si no, por qué.
- `Shop.buy` cobra, apunta lo vendido "una vez" (`State.stats.sold`, por nivel, vendedor y artículo) y da el objeto.
- `Shop.update` abre la tienda junto al vendedor y la maneja; mientras está abierta devuelve `true` y la escena para el juego, como con el mapa.
- `Shop.draw` dibuja la tienda con `core/text.lua`, así que vale con cualquier fuente.

La entrada tiene ahora también **`down_pressed`** (abajo, pulsado en este fotograma) para los menús.

## Pruebas

- **Lua** (`tests/lua/test_shop.lua`): comprar cobra y da el objeto; sin monedas, ni compra ni cobra; lo que se vende una vez se agota (y otro vendedor sí lo tiene).
- **Bot:** `shop` (coge 6 monedas, abre la tienda y compra una ración) y su contraprueba `shop_no_coins` (sin monedas, no puede).
- **Editor de niveles:** elegir un vendedor enseña su lista; "Añadir artículo".

La demo `demo_side` tiene 8 monedas y un vendedor de raciones y brújulas.
