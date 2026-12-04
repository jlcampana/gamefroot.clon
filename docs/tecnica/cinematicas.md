# Cinemáticas y diálogos

Escenas en las que el juego se para y los personajes hablan:
- retratos a los lados y texto letra a letra;
- ilustraciones a pantalla completa, fundidos, bandas de cine y títulos;
- sonido y música;
- la cámara y los personajes se mueven.

Sirven para presentar a un jefe, para los diálogos o para el "¡NIVEL SUPERADO!".

## 1. El formato: `src/data/cutscenes/<id>.json`

```json
{ "name": "El rey esqueleto", "steps": [
  { "do": "letterbox", "on": true },
  { "do": "camera", "target": "rey_esqueleto", "time": 1 },
  { "do": "portrait", "side": "left", "image": "conejo", "name": "Conejo" },
  { "do": "say", "side": "left", "text": "¿Quién anda ahí?" },
  { "do": "portrait", "side": "right", "image": "rey_esqueleto", "name": "Rey Esqueleto" },
  { "do": "say", "side": "right", "text": "¡Nadie sale vivo de mi castillo!" },
  { "do": "shake", "time": 0.4, "intensity": 4 },
  { "do": "title", "text": "¡A LUCHAR!", "time": 1.2 },
  { "do": "letterbox", "on": false },
  { "do": "end" } ] }
```

`cutscenes/index.json` lo mantiene el editor de cinemáticas.

| Paso | Campos | Qué hace |
|---|---|---|
| `say` | `side`, `text`, `auto` | cuadro de texto con el **nombre** de quien habla (el de su retrato), **letra a letra** (40 por segundo). Espera a que se pulse **saltar o disparar**; un botón a mitad enseña la frase entera. Con `auto`, pasa solo esos segundos después de escribirse. |
| `portrait` | `side`, `image`, `name` | retrato a la izquierda o a la derecha (sin `image`, se quita). Quien no habla se ve **más oscuro**. |
| `illustration` | `image`, `time` | imagen a pantalla completa; con `time` dura eso y se quita, y sin él se queda (otro paso sin `image` la quita) |
| `title` | `text`, `time` | texto grande en el centro |
| `fade_out` / `fade_in` | `time` | a negro / desde negro |
| `letterbox` | `on` | bandas negras de cine |
| `shake`, `flash` | `time`, `intensity` | temblor / destello |
| `music` | `track`, `loop` | cambia la música (sin `track`, la para) |
| `sfx` | `name` | un sonido |
| `camera` | `target` (`player` o un personaje) o `x`, `y`; `time` | la cámara viaja hasta allí |
| `move` | `who`, `x`, `time` | un personaje anda hasta esa x |
| `face` | `who`, `dir` | lo gira |
| `wait` | `time` | espera |
| `end` | | termina (también al acabarse los pasos) |

## 2. Cómo funciona (`core/cutscene.lua`)

**El reproductor** es genérico y basado en datos. Su estado (paso actual, tiempo, texto escrito, retratos, fundido...) es solo datos en `State`, así que sobrevive a la recarga en vivo. `Cutscene.update(st, def, dt, avanzar, ganchos)`:
- ejecuta seguidos todos los pasos **instantáneos** (retratos, bandas, sonidos...) en el mismo fotograma;
- se detiene en los que llevan tiempo o esperan un botón;
- cuando una pulsación cierra una frase, **se gasta**: no enseña entera la frase siguiente.

**Texto letra a letra con tildes.** Un texto en Lua es una lista de bytes, y en UTF-8 la "é" ocupa dos. Para no cortar una letra por la mitad, `Cutscene.visible_text` y `Cutscene.length` cuentan **caracteres** con el patrón `[%z\1-\127\194-\244][\128-\191]*`: un byte de inicio seguido de sus bytes de continuación.

**Lo que toca el mundo** (cámara, personajes, sonido, efectos) no lo hace el reproductor, sino unas funciones que le da la escena (**ganchos**, `core/kit/game/cutscene_play.lua`). Así `core/` no depende del juego.

**Imágenes** (retratos e ilustraciones): `assets/images.json`. Cada una tiene un archivo y una escala. Los retratos se pintan del tamaño del cuadro de retrato, sea cual sea la imagen: 192 px por la escala del juego (`Config.px(192)`: 576 px en Kiko, a 1080p). Las ilustraciones se **estiran a toda la pantalla**: se pueden empaquetar pequeñas (las de Kiko miden 320×180, con `"scale": 1`, y se ven ×6) y así ocupan poco en `sprites.png`. `Cutscene.draw_image` es pública: el título la usa para el logotipo (`"info": {"logo": ...}` en `game.json`, que se dibuja a su tamaño). Durante una cinemática, el título del nivel (`show_title`) espera: sale al acabar. El empaquetador las mete en `sprites.png` y escribe sus posiciones en `src/data/images.json`; el juego las dibuja con `gfx.sspr_ex`. Las que faltan se dibujan como un recuadro con su nombre.

**Licencias:** las caras e ilustraciones de Shaia son de un pack que no se sube ([licencias-de-assets.md](licencias-de-assets.md)). Para el repositorio hay retratos e ilustración propios, CC0, hechos por `gen-tiles.py`: el conejo, el Rey Esqueleto y un atardecer.

## 3. Cuándo empiezan (`core/kit/game/cutscene_play.lua`)

| Cuándo | Cómo |
|---|---|
| un **disparador** | acción `{"action": "cutscene", "name": "<id>"}` |
| al **empezar** el nivel | `"on_start": "<id>"` en el nivel |
| al **completarlo** | `"on_finish": "<id>"`: se reproduce antes del resultado o del nivel siguiente |
| un **jefe aparece** | `"intro": "<id>"` en su personaje: la primera vez que sale en pantalla. **Hasta entonces espera quieto** (`e.asleep`): con su visión larga, si no, atacaría desde fuera de la pantalla y se presentaría ya lanzado |
| un **jefe muere** | `"defeat": "<id>"` en su personaje |

Mientras dura, el juego se para: los jugadores no se mueven, los enemigos esperan y el minimapa se esconde.

**Ejemplo:** el nivel `demo_cinematica`:
- el **Rey Esqueleto** (`rey_esqueleto`: un esqueleto con más vida, que no reaparece) tiene `intro` (`rey_saluda`, con cámara, retratos, temblor y título) y `defeat` (`rey_derrota`);
- el nivel tiene `on_finish` (`nivel_superado`, con la ilustración del atardecer y fundidos).

## 4. El editor de cinemáticas (`tools/cutscene-editor.py`)

- **A la izquierda**, los **pasos** de la cinemática: `+` añade el tipo elegido detrás del seleccionado, `−` lo quita y ▲ ▼ lo mueven.
- **En el centro**, el **formulario** del paso: lado, texto, imagen (de `images.json`), tiempos...
- **A la derecha**, la **vista previa** a tamaño real: cómo está la pantalla al llegar a ese paso. *Reproducir* la pone en marcha desde el principio, y los textos pasan solos al segundo de escribirse.

**La vista previa** es un **simulador en Python** (`CutsceneSim`) con la misma lógica que `Cutscene.update`: si cambias un paso en Lua, cámbialo también allí. Para que se vean las tildes usa una fuente del sistema (`fc-match`); la de Pillow no las tiene.

**Desde otros editores:**
- **niveles:** la acción "cinemática" de los disparadores, y en *Propiedades…*, la cinemática al empezar y al terminar;
- **personajes:** la cinemática al aparecer y al morir (enemigos).

## 5. Pruebas

- **Lua** (`test_cutscene.lua`):
  - letra a letra contando tildes;
  - un botón enseña la frase entera, y la pulsación no salta la frase siguiente;
  - `auto`, retratos, bandas, título;
  - fundidos y ganchos.
- **Editor** (`cutscene_editor_smoke.py`):
  - la vista previa con retratos y texto;
  - crear, editar, reordenar y guardar;
  - el simulador la reproduce hasta el final.
- **Bot:**
  - `cutscene_boss`: la presentación del jefe se reproduce, el bot la pasa con saltar y vuelve a moverse; con captura del diálogo;
  - `cutscene_finish`: presentación, derrota y final del nivel, en orden, antes del resultado (`expect_cutscenes`).

## Estilo radio

`"style": "radio"` y `"frequency": "140.85"` en la cinemática: se dibuja como una llamada por radio (el códec de Metal Gear), con los retratos arriba en marcos y la frecuencia en medio. Ver [sigilo.md](sigilo.md), sección 10. Las medidas (`Cutscene.radio_layout`) son las mismas en la vista previa del editor (`radio_layout` en `tools/cutscene-editor.py`); `tests/sync/check_text.py` lo comprueba.

**A cualquier resolución.** Los márgenes, las bandas de cine (36 px), el cuadro de texto y los retratos (192 px) van por la escala del juego (`Config.px`, "screen.pixel_scale" de `game.json`). Las medidas del estilo normal las da `Cutscene.layout(ancho, alto, alto_de_línea, k)` y las de la radio `Cutscene.radio_layout(..., k)`, con `k = Config.px(1)`. La vista previa del editor hace lo mismo (`layout` y `radio_layout`, con `spritelib.pixel_scale()`), y `tests/sync/check_text.py` lo comprueba a escala 1 y 3.

