# Los efectos de sonido

Los sonidos cortos del juego (saltar, disparar, una moneda, una explosión...) son **propios y de dominio público (CC0)**: los genera un pequeño sintetizador hecho en Python, al estilo de **sfxr**, la herramienta clásica de las *game jams*. No hace falta grabar nada ni buscar sonidos con licencia.

## Cómo funciona

1. Cada sonido es un **JSON de parámetros** en `games/<juego>/assets/sfx/<nombre>.json`. Es el "original", lo que se edita.
2. `tools/gen-sfx.py` (o el editor, al guardar) lo **sintetiza** en `games/<juego>/src/sfx/<nombre>.wav`: mono, 16 bits, 22050 Hz.
3. En el juego, `sfx.play("<nombre>")` suena ese `.wav` (Usagi carga todo lo que hay en `src/sfx/`). Si no existe, no suena nada y no da error.

```sh
tools/gen-sfx.py --game game_poc            # crea los que falten y genera todos los .wav
tools/gen-sfx.py --game game_poc --reset    # vuelve a los sonidos de partida
tools/gen-sfx.py --list                     # los sonidos que pide el código y para qué
tools/sfx-editor.py --game game_poc         # el editor
```

## El sintetizador (`tools/sfxlib.py`)

Un sonido es una onda que se repite muchas veces por segundo (su **tono**, en Hz), con un **volumen** que cambia con el tiempo:

- **Onda:**
  - **cuadrada:** el sonido "de consola";
  - **sierra:** más áspera;
  - **triángulo** y **seno:** más suaves;
  - **ruido:** explosiones, golpes, puertas.
- **Tono:** al empezar (`freq`) y cuánto sube o baja (`slide`, en octavas por segundo: un salto sube, un disparo baja).
- **Envolvente:** cuánto tarda en llegar al máximo (`attack`), cuánto se mantiene (`sustain`, con un golpe extra al empezar: `punch`) y cuánto tarda en apagarse (`decay`).
- **Vibrato** (el tono tiembla), **salto de tono** a mitad (`arp_mult`, `arp_time`: el "tilín" de la moneda), **filtro** de agudos (`lowpass`: suaviza el ruido) y **repeticiones** (`repeat`: la radio, el "no" de error).

Todo son números, así que un sonido se guarda, se retoca y vuelve a salir igual. Los **presets** (moneda, disparo, explosión, mejora, golpe, salto, pitido) dan unos números de partida típicos, con algo de azar. "Parecido" (`sfxlib.mutate`) cambia un poco todos los números, para probar variaciones.

## Los sonidos que pide el código

La lista está en `SOUNDS` de `tools/gen-sfx.py`, con para qué sirve cada uno (`--list`): `jump`, `shoot`, `enemy_shoot`, `hit`, `hurt`, `explode`, `bomb`, `pickup`, `coin`, `eat`, `door`, `spawn`, `shop`, `buy`, `error`, `select`, `mark`, `save`, `rest`, `phase`, `trap` y `radio`. Los dos últimos los piden los datos (un disparador y una cinemática); los demás, el core.

**Si el código empieza a pedir un sonido nuevo**, se añade a `SOUNDS`. `tests/sync/check_sfx.py` busca todos los `sfx.play("...")` del core y los `sfx` de los datos de los juegos, y falla si alguno no está en la lista o no tiene su `.wav` en cada juego.

## El editor (`tools/sfx-editor.py`)

- **Arriba:**
  - el juego y el sonido;
  - **Nuevo…** (con su nombre, que es el de `sfx.play`);
  - **Guardar** (el JSON y el `.wav`);
  - **Escuchar** (espacio).
- **Izquierda:** los presets, **Parecido** y **El de partida** (vuelve al sonido de `gen-sfx.py`).
- **Centro:** la onda y un deslizador por cada número, con su nombre en español.
- **Derecha:** el dibujo de la onda y cuánto dura.

Para escuchar usa el reproductor que haya en el sistema (`paplay`, `pw-play`, `aplay` o, en macOS, `afplay`). Sin ninguno lo avisa, y el sonido se puede escuchar en el juego. Está también en las herramientas compiladas (`bin/tools/sfx-editor`).

## Pruebas

- `tests/sync/check_sfx.py` (dentro de `tests/run.sh`): los sonidos que pide el código existen en todos los juegos.
- `tests/gui/sfx_editor_smoke.py`: presets, deslizadores, guardar (comprueba el JSON y el `.wav`), "el de partida", "nuevo" y escuchar sin reproductor (en el contenedor no hay altavoces).
