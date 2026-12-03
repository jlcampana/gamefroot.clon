# Iluminación de los niveles

Un nivel puede tener un **ambiente** (día, atardecer, noche, oscuridad o uno a medida) y **luces**:
- puntuales, como una antorcha o una lámpara;
- focos, que son un cono de luz;
- las que llevan los personajes encima.

Las luces pueden parpadear. Todo lo pinta un **shader** de postproceso.

## 1. El formato

```json
"lighting": {
  "enabled": true,
  "ambient": { "preset": "night" },
  "lights": [
    { "id": "antorcha_1", "type": "point", "x": 600, "y": 280, "radius": 170,
      "color": [255, 170, 90], "intensity": 1.1, "flicker": 0.2 },
    { "id": "foco_1", "type": "spot", "x": 1200, "y": 20, "radius": 320, "color": [200, 220, 255],
      "intensity": 1, "direction": 90, "cone": 40, "softness": 0.4 } ] }
```

| Ambiente (`preset`) | Color | Fuerza |
|---|---|---|
| `day` | blanco | 1 (sin cambio) |
| `dusk` (atardecer) | naranja rosado | 0,75 |
| `night` | azul | 0,35 |
| `dark` | casi negro | 0,08 |
| `custom` | `color` | `strength` |

**Luces:** `x`, `y` (píxeles del mundo), `radius`, `color`, `intensity` y `flicker` (0..1: cuánto parpadea). Los focos (`spot`) llevan además:
- `direction`, en grados (0 = derecha, 90 = abajo);
- `cone`, la apertura en grados;
- `softness` (0..1), el borde suave.

**Luces que llevan los personajes:** el campo `light` del personaje, `{radius, color, intensity, flicker, offset_x, offset_y}` (en el editor de personajes, pestaña General: *Lleva una luz*, radio, intensidad y parpadeo). Shaia lleva una luz cálida suave, que solo se nota en los niveles con iluminación.

## 2. La fórmula

```
color final = color × min(1, ambiente × fuerza + Σ luz)
luz = color_luz × intensidad × (1 − d/radio)² × cono
```

La caída `(1 − d/r)²` es suave: mucha luz en el centro que se apaga hacia el borde. El **cono** de un foco es un `smoothstep` entre el coseno del borde y uno más estrecho (según `softness`). La luz **multiplica**: un cielo azul oscuro sigue siendo oscuro junto a una antorcha, y lo que es claro se ilumina.

## 3. El shader (`core/shaders/core_lighting.fs`)

Es un shader de **postproceso**: Usagi lo aplica a la imagen entera al final de cada fotograma (`gfx.shader_set`). Detalles:

- **Lo genera `scripts/gen-lighting-shader.py`**, en GLSL 330 (escritorio) y GLSL ES 100 (`_es.fs`: web y Raspberry Pi). Usagi no admite *arrays* de uniforms, así que cada luz tiene los suyos (`u_light0`…`u_light15`, `u_color0`…, `u_spot0`…) y el bucle está **desenrollado**: 16 llamadas escritas una a una. Por eso se genera. Máximo **16 luces** a la vez (`Lighting.MAX`).
- **`tools/sync-core.sh` lo copia** a `games/<juego>/src/shaders/` (en `.gitignore`), igual que `core/`.
- **Coordenadas:** las luces se pasan en **píxeles de pantalla** (ya restada la cámara). En el shader, la posición del píxel es `(fragTexCoord.x, 1 − fragTexCoord.y) × resolución`: la textura del juego llega con el eje Y invertido. Se comprobó con una captura de la ventana.
- **El interfaz no se oscurece.** El shader es un postproceso: Usagi lo aplica a la imagen entera al final del fotograma, después de dibujarlo todo. Por eso, cada parte del interfaz apunta su caja mientras se dibuja con **`Lighting.ui(x, y, w, h)`**, y `Lighting.apply` la manda al shader como una de sus zonas `u_ui0` … `u_ui7`, que deja tal cual. Lo hacen el marcador (sus barras y la línea de bombas, arma y monedas), el minimapa, los avisos ("PUNTO DE CONTROL"...), las pistas ("ARRIBA: tienda"), el título del nivel, la tienda, el inventario y el aviso de alarma del sigilo. Caben `Lighting.MAX_UI` (8); si hay más, las que sobran se juntan con la última. El mapa grande y las cinemáticas quitan la luz del todo. **Un interfaz nuevo que se dibuje en un nivel con luz tiene que llamar a `Lighting.ui`**: si no, se verá oscuro.

## 4. En el juego (`core/lighting.lua`)

En cada fotograma, la escena (`M.apply_lighting`):
1. reúne las luces del nivel (menos las apagadas por un disparador) y las de los personajes (`Lighting.collect`);
2. les aplica el **parpadeo**, una suma de senos distinta para cada luz que se queda entre `1 − flicker` y 1;
3. quita las que no tocan la pantalla y, si quedan más de 16, se queda con las **más cercanas al centro**;
4. pasa los uniforms (`Lighting.apply`).

Sin iluminación, en una **cinemática** o con el **mapa grande** abierto, se quita el shader (`Lighting.off`).

**Disparadores:** la acción `light`:
- `{"action": "light", "preset": "dark"}` cambia el ambiente (un apagón);
- `{"action": "light", "target": "antorcha_3", "on": false}` apaga una luz del nivel (con `true`, la enciende).

**Modo debug (F2):** la tecla **L** quita y pone la iluminación.

**Limitaciones:**
- el shader ilumina **toda la imagen** por igual: no se puede decir "esta capa de fondo no recibe luz";
- las capturas F8 / GIF de Usagi y las de `gfx.get_px` (las del arnés de pruebas) son de la imagen **sin** shader.

## 5. En el editor de niveles

- **Iluminación…** (panel izquierdo, modo Delante): activarla, el ambiente y, a medida, su color y su fuerza.
- **Pincel Luces:**
  - *Luz* y *Foco* se ponen con un clic (en el centro de la baldosa) y se mueven arrastrando;
  - a la derecha, su nombre, radio, intensidad, parpadeo, color y, en un foco, dirección, apertura y borde suave;
  - en el nivel se ve su alcance (círculo o cono).
- **Ver iluminación:** el nivel se dibuja **como en el juego**, con la misma fórmula hecha con Pillow (`levelmech.light_layer`):
  - cada luz es un degradado radial `(1 − d/r)²`, coloreado;
  - el de los focos, recortado con un sector suavizado;
  - se suman sobre el ambiente y se multiplican por la imagen.

  Desmarcada, se ven los colores normales para editar.

## 6. Pruebas

- **Lua** (`test_lighting.lua`):
  - ambientes;
  - el parpadeo, en su rango;
  - las luces en pantalla (las de fuera, las apagadas, el máximo, la más cercana primero y la que sigue a un personaje);
  - la fórmula (caída, tope en 1, foco delante y no detrás).
- **Editor:**
  - poner y mover una luz;
  - la vista previa, clara junto a la luz y oscura lejos;
  - guardarla.
- **Bot, con la ventana de verdad.** El escenario lleva `window_shot`: `run-in-container.sh` captura la **ventana** con `import` en ese segundo, con el shader incluido. `window_check` compara el brillo de dos puntos de la pantalla del juego (`tests/game/window_check.py`).

  | Escenario | |
  |---|---|
  | `lighting_window` / `lighting_off` | nivel oscuro con una luz: el sitio de la luz es mucho más claro (x96); con la iluminación apagada, los dos sitios se ven igual |
  | `lighting_demo` | el nivel de ejemplo `demo_noche` (antorchas, foco, apagón por disparador) se completa |
