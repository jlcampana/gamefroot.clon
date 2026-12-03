# Herramientas del proyecto

Todo lo que hay en `scripts/` (mantener el proyecto: instalar, compilar, la documentación) y `tools/` (hacer juegos): para qué sirve cada cosa, cómo se usa y cómo está hecha por dentro, para poder corregirla o ampliarla.

Para los conceptos de juego que manejan (sprites, animación, física, niveles), ver también:
- [sprites-y-animacion.md](sprites-y-animacion.md)
- [fisicas-y-colisiones.md](fisicas-y-colisiones.md)
- [niveles.md](niveles.md)
- [ia-enemigos.md](ia-enemigos.md)

---

## 1. Mapa rápido

| Herramienta | Para qué | Cuándo |
|---|---|---|
| `scripts/install-usagi.sh` | descarga el motor fijado en `.usagi-version` a `bin/usagi` | una vez, o al cambiar de versión |
| `scripts/install-lua.sh` | Lua 5.5 + lua-language-server en `~/.local` | para pruebas y revisar el código |
| `scripts/install-vscode-extensions.sh` | extensiones de VS Code del proyecto | una vez |
| `scripts/install-deps.sh` | dependencias de Python de las herramientas | una vez (`--check` para comprobar) |
| `scripts/gen-lighting-shader.py` | genera el shader de iluminación del core (`core/shaders/core_lighting*.fs`) | al cambiar cuántas luces caben (`MAX_LIGHTS`) o la fórmula ([iluminacion.md](iluminacion.md)) |
| `tools/dev.sh` | arranca un juego con recarga en vivo (y `--debug`, `--level`) | siempre que juegues mientras desarrollas |
| `tools/sync-core.sh` | copia `core/` dentro de cada juego | antes de exportar (dev.sh ya lo hace) |
| `tools/pack-sprites.py` | genera `sprites.png` y los JSON de animaciones y elementos | al cambiar sprites, baldosas o decorados |
| `tools/pack-music.py` | convierte la música de tracker (`.mod`, `.xm`, `.s3m`, `.it`...) de `assets/music/` a `.ogg` en `src/music/` | al añadir o cambiar música |
| `scripts/build-usagi-patched.sh` | compila Usagi con nuestros parches (música `.xm` y `.mod`) en `bin/usagi` | si quieres módulos sin convertir |
| `tools/gen-tiles.py` | dibuja las baldosas y decorados propios (CC0) | al retocar sus colores o formas |
| `tools/anim-editor.py` | editor de animaciones: los dibujos (sprites) | para dibujar o ajustar cómo se mueve un sprite |
| `tools/character-editor.py` | editor de personajes: jugadores y enemigos (sprite + comportamiento + números + física) | para crear o ajustar personajes |
| `tools/level-editor.py` | editor de niveles al estilo Mario Maker | para hacer niveles |
| `tools/gen-ships.py`, `tools/gen-music.py` | naves y fondo del matamarcianos; pistas de música de demostración (CC0) | al retocarlos |
| `tools/fonts.py` | hornea las fuentes del juego (`font.png` y las extra) | al cambiar las fuentes (`game.json`) |
| `tools/world-editor.py`, `tools/cutscene-editor.py` | editores de mundos (y de `data/game.json`) y de cinemáticas | para hacer mundos, configurar el juego y hacer cinemáticas |
| `scripts/docs-html.py` | la documentación (los `.md`) en HTML para el navegador, con los enlaces funcionando, en `html/` (`--open` la abre); comprueba que no hay enlaces internos rotos (`--check`, lo usa `tests/run.sh`) | para leer la documentación cómodamente |
| `scripts/build-tools.sh` (`.ps1` en Windows) | compila todas las herramientas en un ejecutable, `bin/tools/usagi-tools`, que no necesita Python | para usarlas en un ordenador sin Python ni sus librerías |
| `tools/launcher.py` | **lanzador gráfico**: una ventana con un botón para cada herramienta (jugar, editores, preparar, exportar, juego nuevo, documentación) sobre el juego elegido; compilado, se abre con doble clic en `bin/tools/usagi-tools` | para no escribir órdenes en la terminal |
| `tools/new-game.py` | crea un juego nuevo en `games/` con el kit, un personaje, enemigos, un nivel, sonidos y música propios (CC0); pregunta la vista, el tamaño de pantalla y los jugadores | para empezar un juego (guía para niños: `docs/mapachil/primer-videojuego.md`) |
| `tools/export.py` | exporta un juego: Linux/Steam Deck, web (`--serve` para la consola o el móvil), Linux ARM... ([exportar.md](exportar.md)) | para jugarlo en otro aparato |
| `tests/run.sh` | pruebas automáticas (`--gui` los editores, `--game` el bot, `--tools` las herramientas compiladas, `--export` las exportaciones, `--new-game` crear juegos nuevos, `--all` todo) | antes de subir cambios |

**Sin argumentos, preguntan.** Las herramientas de terminal (`dev.sh`, `export.py`, `pack-sprites.py`, `pack-music.py`, `fonts.py`, `gen-*.py` y el lanzador compilado `usagi-tools`), si les falta algo que necesitan (el juego, los destinos...), lo preguntan con un menú numerado:

```
¿Con qué juego?
   1) game_poc
   2) shmup
Número (q para salir): 2
```

En las listas de varias opciones se contesta con varios números (`1 3`), un tramo (`1-3`) o `todos`. Al terminar, `dev.sh` y `export.py` dicen la orden completa para no tener que contestar la próxima vez. Solo preguntan si hay alguien delante (una terminal de verdad): desde un script o en las pruebas, sin terminal, fallan con el mensaje de siempre ("Indica el juego con --game..."). El código está en `tools/menu.py`: `pick_game(nombre)` (el que se diga, el único que haya o el menú), `choose`, `choose_many`, `confirm`, `text`. `dev.sh`, que es bash, tiene su propia función `menu`.

Primera puesta en marcha, en una máquina nueva:

```sh
scripts/install-usagi.sh        # motor
scripts/install-deps.sh           # Python: Pillow, Tkinter (pide sudo)
tools/pack-sprites.py           # sprites (necesita los packs en games/game_poc/assets/licensed/)
tools/dev.sh game_poc           # jugar
```

---

## 1b. Herramientas compiladas (`scripts/build-tools.sh`)

Las herramientas son programas de Python que necesitan Python 3, Pillow y Tkinter instalados (`scripts/install-deps.sh`). Para usarlas en un ordenador sin nada de eso (el de un niño, el de clase), se **compilan** con PyInstaller:

```sh
scripts/build-tools.sh          # -> bin/tools/usagi-tools (unos 25 MB) y un enlace por herramienta
bin/tools/level-editor          # igual que tools/level-editor.py
bin/tools/usagi-tools --list    # todas las herramientas
scripts/build-tools.sh --clean  # borra lo compilado
```

**Cómo está hecho.**
- **Un solo ejecutable.** Cada herramienta compilada por separado llevaría su propia copia de Python, Pillow y Tk (más de 300 MB las once). Por eso hay un lanzador, `tools/usagi_tools.py`, que lleva dentro el código de todas las herramientas y ejecuta la que se le pide: por su nombre (`usagi-tools level-editor ...`) o por el nombre con el que se le llama (el enlace `bin/tools/level-editor`; en Windows, un `level-editor.cmd`). PyInstaller solo mete en el ejecutable lo que ve importado, así que el lanzador importa todo lo que usan las herramientas (Pillow, Tkinter, `wave`...).
- **Dónde está el repositorio.** Compiladas, `__file__` apunta dentro del ejecutable, no al repo. `spritelib.find_root()` sube desde el ejecutable hasta la primera carpeta con `games/` y `core/` (o usa `USAGI_CORE_ROOT`). Por eso `bin/tools/` tiene que quedarse dentro del repositorio.
- **Nada de lanzar otros `.py`.** Una herramienta no puede ejecutar `python3 otra.py`, porque en el ordenador puede no haber Python. Por ejemplo, el botón "Preparar las letras" del editor de mundos llama a las funciones de `fonts.py` y de `spritelib` en el mismo proceso. Sí siguen usando programas de fuera: `bin/usagi` (hornear fuentes), `ffmpeg` (`pack-music`, solo para módulos de tracker) y `tools/dev.sh` (el botón **Probar**, que necesita bash).
- **Cada sistema compila lo suyo.** PyInstaller no compila para otros sistemas: `build-tools.sh` en Linux y macOS, y `scripts/build-tools.ps1` en Windows. **El de Windows está sin probar.**
- El entorno de compilación (PyInstaller y Pillow) va en `build/tools-venv`, sin tocar el Python del sistema. El resultado va a `bin/tools/` y está ignorado en git, como `bin/usagi`.

**Prueba** (`tests/build/run-in-container.sh`, o `tests/run.sh --tools`). Usa un contenedor de Fedora **sin Python**, con solo Xvfb y las librerías de X que necesita Tk:
- comprueba que no hay `python3`;
- lista las herramientas;
- ejecuta `fonts --list`, `pack-sprites` y `gen-music`;
- abre cada editor y comprueba que sigue abierto unos segundos, sin errores. Las capturas quedan en `tests/build/out/`.

---

## 1c. El lanzador gráfico (`tools/launcher.py`)

```sh
tools/launcher.py [--game shmup]
bin/tools/usagi-tools        # compilado: con doble clic (sin terminal) abre el lanzador
```

Una ventana con todo a mano, para no tener que escribir órdenes. Arriba se elige el **juego**, y todos los botones trabajan sobre él:
- **Jugar**: normal, con debug, o invencible (`tools/dev.sh`).
- **Editores**: niveles, personajes, animaciones, mundos y juego, cinemáticas, sonidos.
- **Preparar el juego**: empaquetar sprites, preparar la música, hornear las letras, generar los sonidos.
- **Dibujos y música de ejemplo**: baldosas, naves, música de demostración.
- **Nuevo juego…**: lo mismo que pregunta `new-game.py`, en un formulario. Al terminar, el juego nuevo queda elegido.
- **Exportar…**: casillas con los destinos de `export.py`, servir la web por la red e instalar el APK.
- **Documentación**: genera el HTML (`scripts/docs-html.py`) y lo abre en el navegador.

**Cómo está hecho.**
- **Cada botón lanza la herramienta como un programa aparte** (`command()`). Sin compilar, `python3 tools/<herramienta>.py`. Compilado, el propio ejecutable con el nombre de la herramienta: `usagi-tools level-editor`, que es lo que hace el enlace `bin/tools/level-editor`. Así no hace falta Python.
- **Lo que escriben las herramientas sale abajo, en el Registro.** Un hilo por programa lee su salida y la pasa a la ventana con una cola (`queue`), porque Tk solo se puede tocar desde su hilo.
- **"En marcha"** lista los programas que siguen abiertos (el juego, un editor, el servidor web de la exportación). **Parar** cierra el elegido.
- **La documentación se genera dentro del propio lanzador**: carga `scripts/docs-html.py` del repositorio y llama a su `build`. Compilado no hay Python para lanzarlo aparte.

Para añadir un botón: una línea en `GROUPS` (texto, explicación, herramienta y argumentos, con `{game}` para el juego elegido). Prueba: `tests/gui/launcher_smoke.py`, que además se abre en la prueba de las herramientas compiladas.

---

## 2. Scripts (`scripts/`): mantener el proyecto

### Uso

Qué instala cada script, dónde y con qué opciones: [instalacion.md](instalacion.md).

### Cómo están hechos

Todos cargan **`scripts/lib/system.sh`**, que concentra lo que depende del sistema:

| Función | Qué hace |
|---|---|
| `detect_os` | deja en `$OS` `fedora`, `debian` o `macos` |
| `as_root cmd...` | ejecuta como administrador: directamente si ya eres root, con `sudo` si no |
| `pkg_install pkgs...` | `dnf`, `apt-get` (sin preguntas, `DEBIAN_FRONTEND=noninteractive`) o `brew` |
| `need_cmd cmd pkg_fedora pkg_debian [pkg_brew]` | instala solo si falta el comando |

**Trampa importante (ya resuelta):** `/etc/os-release` define variables como `VERSION` o `NAME`. Si se carga con `.` en el script, **pisa las del script** (le pasó a `install-usagi.sh`: intentaba descargar la versión "24.04.5 LTS"). Por eso `detect_os` lo lee en un subshell: `ids="$(. /etc/os-release && echo ...)"`. No cargues nunca `/etc/os-release` directamente.

### Cómo probarlos

En contenedores limpios, como usuario normal con `sudo`. Así se probaron en `fedora:44` y `ubuntu:24.04`:

```sh
podman run --rm -it -v "$PWD:/src:ro,Z" docker.io/library/ubuntu:24.04 bash
# dentro: apt-get update && apt-get install -y sudo; useradd -m dev;
#         echo "dev ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/dev;
#         cp -r /src /home/dev/proj && chown -R dev /home/dev/proj
#         sudo -u dev -i bash -c 'cd proj && scripts/install-usagi.sh && ./bin/usagi -V'
```

La imagen mínima de Fedora no trae `su`; usa `sudo -u`.

### Añadir una dependencia a una herramienta

En `scripts/install-deps.sh`:
1. Añade la herramienta a `ALL_TOOLS` y sus dependencias en `deps_for`.
2. Si la dependencia es nueva, añade:
   - en `has_dep`, cómo comprobar si está (normalmente un `import` en Python);
   - en `package_for`, su paquete en cada sistema (los nombres cambian: en Debian Pillow es `python3-pil` y en Fedora `python3-pillow`).

---

## 2b. `scripts/docs-html.py`

```sh
scripts/docs-html.py           # -> html/index.html
scripts/docs-html.py --open    # y la abre en el navegador
scripts/docs-html.py --check   # solo comprueba los enlaces (sale con error si hay rotos)
```

Los `.md` son la fuente de verdad: el HTML es solo una copia para leer en el navegador, con los enlaces entre documentos funcionando. Va en `build/`, en `.gitignore`; se regenera cuando se quiera.

Convierte **todos** los `.md` del repositorio (menos las copias generadas, como `games/<juego>/src/core/`) con la misma estructura de carpetas, en `docs/html/` (en `.gitignore`). La portada (`docs/html/index.html`) enseña el logo de Usagi y las dos documentaciones, la de Mapache (`docs/mapachil/README.md`) y la técnica (`docs/tecnica/README.md`); debajo, desplegable, todos los documentos. Copia las imágenes que usan, y los enlaces a un `.md` pasan a ser a su `.html` (con `#ancla`).

**Cómo está hecho.** Un conversor propio de Markdown, sin dependencias, para que funcione en cualquier ordenador. Hace lo que usan nuestros documentos, como el Markdown de GitHub:
- títulos, con las mismas anclas que GitHub (`slug`);
- párrafos, listas anidadas, tablas, código, citas, rayas y casillas `[x]`;
- negrita, cursiva, código, enlaces e imágenes;
- el HTML que ya llevan dentro, como `<p align="center"><img ...>`.

Si un documento usa algo que no hace, se ve como texto: añádelo en `render` o en `inline`.

**Enlaces rotos.** Al convertir, mira cada enlace interno: que el archivo exista y, si lleva `#ancla`, que haya un título con esa ancla. `--check` falla si hay alguno, y `tests/run.sh` lo ejecuta: un enlace roto en la documentación es un fallo de las pruebas.

Las copias de la documentación de Usagi (el libro, `docs/tecnica/usagi/book/`, sin sus imágenes, y el `USAGI.md` que `usagi init` deja en cada juego) enlazan a su repositorio: sus enlaces rotos se avisan, pero no hacen fallar `--check`.

## 3. `tools/dev.sh` y `tools/sync-core.sh`

### Uso

```sh
tools/dev.sh [juego] [--debug] [--god] [--slow N] [--level NOMBRE] [--run]
tools/sync-core.sh [juego...] [--quiet]
```

- **`--debug`:** empieza con el modo debug activado. En el juego se alterna con **F1**, y con el debug encendido **F2** abre su menú de opciones (las teclas numéricas las cambian):

  | Tecla | Opción | Qué hace |
  |---|---|---|
  | 1 | Cajas de colisión | caja y pies de cada personaje, círculo de cada bala |
  | 2 | Datos de personajes | tipo · estado, x/y, vx/vy, suelo/aire, dirección, vida, animación |
  | 3 | Visión de enemigos | zona en la que te ven (más marcada si te están viendo) |
  | 4 | Geometría del mapa | contornos de baldosas sólidas, plataformas y pendientes |
  | 5, 6, 7 | Capas | ocultar el fondo y parallax, los decorados o las baldosas |
  | 8 | Invencible | los golpes y las caídas no quitan vidas |
  | 9 | Velocidad | ×1, ×0,5, ×0,25, ×0,1 (cámara lenta) |
  | 0 | Panel de información | escena, cámara, número de enemigos y balas |
- **`--god` y `--slow N`:** empiezan con "invencible" y con esa velocidad (con `--debug`).
- **`--level NOMBRE`:** entra directamente en `data/levels/NOMBRE.json`, sin pasar por el título.
- **`--run`:** usa `usagi run` (sin recarga en vivo).

### Cómo funcionan

- **Copia de `core/`:** Usagi solo carga código **de dentro** de la carpeta del juego, y al exportar **no sigue enlaces simbólicos** (comprobado: el juego exportado no incluía los archivos enlazados). Por eso `core/` se copia a `games/<juego>/src/core/`. La copia está en `.gitignore`; el original es `core/`. `sync-core.sh` compara por contenido (`cmp`), copia lo cambiado y borra lo que ya no existe.
- **Vigilante:** `dev.sh` sincroniza al arrancar y después cada medio segundo en un proceso en segundo plano. Al editar `core/` con el juego abierto, Usagi ve el cambio en la copia y recarga.
- **Opciones para el juego:** Usagi no recibe argumentos de la línea de comandos. `dev.sh` escribe `games/<juego>/src/data/dev.json` (`{"debug": true, "level": "level1"}`) y lo borra al salir (con `trap ... EXIT`).
  - En el juego, `main.lua` lo lee con `Debug.dev_options()` **solo si `usagi.IS_DEV`**, así que nunca afecta a un juego exportado.
  - `dev.json` está en `.gitignore`.

**Antes de exportar** un juego, ejecuta `tools/sync-core.sh` para que su copia de `core/` esté al día.

---

## 3b. Usagi con parches (`scripts/build-usagi-patched.sh`)

Qué parches hay, cómo se compila Usagi con ellos, cómo se vuelve al oficial y sus limitaciones: [instalacion.md](instalacion.md), sección 5.

## 3c. Música: `tools/pack-music.py`

```sh
tools/pack-music.py [--game game_poc] [--native] [--quality 5]
```

- **Origen:** `games/<juego>/assets/music/`, con módulos de tracker (`.mod`, `.xm`, `.s3m`, `.it`, `.mptm`...) o audio normal (`.ogg`, `.mp3`, `.wav`).
- **Destino:** `games/<juego>/src/music/`, lo que lee Usagi (`music.play("nombre")`, con el nombre del archivo sin extensión).
- **Por defecto convierte todo a `.ogg`** con ffmpeg + libopenmpt: una pasada de la canción, que `music.loop` repite. Funciona con el Usagi oficial y en cualquier exportación.
- **`--native`:** copia los `.xm` y `.mod` sin convertir (necesita el Usagi con parche; ver arriba).
- **Solo procesa lo que ha cambiado** (por fecha), y borra la versión vieja si cambias de formato (para que no haya `nombre.ogg` y `nombre.mod` a la vez).
- **Dependencia:** ffmpeg con libopenmpt (`scripts/install-deps.sh pack-music`; en Fedora sin RPM Fusion, `ffmpeg-free`).
- **Programas para escuchar y componer, y webs con módulos:** `docs/tecnica/trackers.md`.
- **Módulo de prueba propio (CC0):** `python3 tests/music/make_test_mod.py prueba.mod` genera una melodía de onda cuadrada.
- **Licencias de la música:** lee el fichero de licencias de assets (`docs/tecnica/licencias-de-assets.md`).

## 4. `tools/pack-sprites.py` (y `tools/spritelib.py`)

### Uso

```sh
tools/pack-sprites.py [--game game_poc]
```

**Lee:**
- `games/<juego>/assets/anims/*.json`: sprites animados (ver el formato en el docstring de `spritelib.py`).
- `games/<juego>/assets/elements.json`: baldosas, plataformas, bloques, decorados y objetos de nivel.
- `src/usagi.conf` (`sprite_size` = tamaño de celda).

**Genera** (no se editan a mano):
- `assets/sprites/<sprite>.png`: hoja de cada sprite, para verla.
- `src/data/anims/<sprite>.json`: animaciones con índices de `gfx.spr` y anclaje.
- `src/data/elements.json`: coordenadas en la hoja de cada baldosa y decorado, más el catálogo.
- `src/sprites.png`: **la única imagen que carga Usagi**.

`sprites.png`, `assets/sprites/` y `assets/imports/` no se suben: lee el fichero de licencias de assets ([licencias-de-assets.md](licencias-de-assets.md)).

### Cómo está hecho

`pack-sprites.py` solo lee los argumentos; todo el trabajo está en **`spritelib.py`**, que comparten los tres editores.

**Sprite y personaje no son lo mismo:**
- un **sprite** es un dibujo animado (`assets/anims/<sprite>.json`, editor de animaciones): solo imágenes, fotogramas y anclaje;
- un **personaje** es algo que juega (`src/data/characters/<id>.json`, editor de personajes): usa un sprite (o una caja de color) y le añade comportamiento, números, vidas y física. Varios personajes pueden compartir sprite (el esqueleto y el esqueleto rápido).

| Parte | Funciones |
|---|---|
| Juego activo | `use_game(nombre)` fija las rutas globales (`GAME_DIR`, `ANIM_DEFS_DIR`, `ELEMENTS_OUT`...). Todas las demás funciones trabajan sobre ese juego. |
| Imágenes | `file_info` (fotogramas y duraciones de PNG/GIF/APNG/WebP), `load_frame`, `place_in_cell` (escala y centra abajo en la celda), `auto_anchor` |
| Sprites | `list_sprites`, `load_definition`, `save_definition`, `resolve_file` (impide salir de la carpeta del sprite), `frame_cell`, `anchor_for`, `build_sprite` (una celda por fotograma distinto; `hold` repite índices) |
| Personajes | `list_characters` (en el orden del índice), `load_character`, `save_character` (lo añade al índice), `delete_character`, `load_physics` / `save_physics`, `load_behaviors`, `character_preview` (sprite en reposo o caja de color), `PALETTE` (colores de Usagi por nombre) |
| Elementos | `load_elements`, `element_images` (devuelve baldosas y decorados), `make_slope` (pendientes por cizallamiento), `shelf_pack` |
| Todo junto | `pack_all`: personajes → hoja propia → elementos en estanterías → apilar → escribir JSON |

**Distribución de `sprites.png`:**

```
┌───────────────────────────────┐  2048 px de ancho (8 celdas de 256)
│ Shaia (filas de celdas)       │  gfx.spr(índice)
├───────────────────────────────┤
│ esqueleto (filas de celdas)   │
├───────────────────────────────┤
│ baldosas y decorados          │  gfx.sspr(x, y, w, h): posiciones en
│ en "estanterías"              │  data/elements.json
└───────────────────────────────┘
```

- Las celdas de personaje van alineadas a la rejilla de `sprite_size` porque se dibujan con `gfx.spr(índice)`. Como todas las hojas tienen 8 columnas, el índice de un personaje se desplaza en `filas anteriores × 8`.
- Las baldosas y decorados tienen tamaños variados y se dibujan con `gfx.sspr` (un rectángulo cualquiera de la hoja). Se colocan con un **empaquetado por estanterías** (*shelf packing*): se ordenan por altura y se llenan filas de izquierda a derecha, con 2 px de separación.

**Pendientes calculadas (`make_slope`):** para cada columna de píxeles se calcula la altura de la diagonal y se desplaza hacia abajo la columna de la baldosa `top` (la de la hierba) hasta esa altura; por encima queda transparente. Es un *cizallamiento vertical*: la capa de hierba sigue la pendiente. Las formas están en `SLOPES`, que **debe coincidir** con `Tilemap.SLOPES` de `core/tilemap.lua`.

### Ampliarlo

- **Sprite nuevo:** con el editor de animaciones (botón *Nuevo sprite*), o un JSON nuevo en `assets/anims/`. Para que juegue, crea después un personaje que lo use (editor de personajes).
- **Baldosa o decorado nuevo:** una entrada en `assets/elements.json` (ver [niveles.md](niveles.md)) y volver a empaquetar.
- **Si faltan las imágenes de un sprite** (su pack no está en este ordenador): `pack_all` lo **omite con un aviso** y borra su JSON de animaciones; el juego dibuja a sus personajes como cajas de color. Así un pack que falta no rompe el resto.
- **Si la hoja crece demasiado** (más de 4096 px de alto, `MAX_SIDE`): primero se ensancha sola (más columnas, hasta 4096 de ancho); si ni así cabe, avisa. Entonces, celdas más pequeñas (`sprite_size`), menos `scale` en algún sprite o menos fotogramas. Con más de 4096 px, en Android el juego sale sin dibujos ([sprites-y-animacion.md](sprites-y-animacion.md)).

---

## 5. `tools/gen-tiles.py`

```sh
tools/gen-tiles.py [--game game_poc]    # escribe games/<juego>/assets/tiles/*.png
```

Dibuja por código las baldosas y decorados propios: terrenos (hierba, piedra, arena, nieve y ladrillo, cada uno con `top` y `fill`), plataforma de madera, caja, nube, montaña, colina, árbol, arbusto y bandera.
- Usa ruido con semilla fija, así que siempre sale igual.
- Son nuestros (dominio público, CC0), así que **sí se suben al repo**.

**Para retocar** un terreno, cambia los colores de su llamada a `terrain(...)` en `generate()`. Los argumentos son: color de la capa superior, su sombra, color del cuerpo, sombra, brillo, semilla y grosor de la capa. Después ejecuta `gen-tiles.py` y `pack-sprites.py`.

**Para añadir** un decorado, escribe una función que devuelva una imagen de Pillow, añádela a `generate()` y regístrala en `assets/elements.json`.

---

## 5b. `tools/gen-ships.py`

```sh
tools/gen-ships.py [--game shmup]
```

Dibuja por código los dibujos del matamarcianos (`games/shmup`), también propios y CC0:
- las **naves**, cada una en `assets/ships/<sprite>/*.png` con su `assets/anims/<sprite>.json` (con `"source"` relativo a la carpeta del juego): la del jugador (motor que parpadea e inclinarse a los lados: poses `left` y `right`), avispa, abejorro, torreta (solo la base: el cañón lo dibuja el juego, apuntando) y nave nodriza;
- el **fondo** en `assets/tiles/`: mar, mar profundo, arena, isla, roca (paredes), nube y palmera, y su catálogo `assets/elements.json`.

Las naves son simétricas (se dibuja la mitad y se copia) y llevan un borde negro de 1 px para leerse sobre cualquier fondo. Su **caja de colisión es más pequeña que el dibujo** (en el género se perdona que una bala roce un ala): el anclaje se calcula para que el dibujo quede centrado en la caja, así que `SHIPS[...]` dice la caja, que tiene que ser el `size` del personaje.

Después: `tools/pack-sprites.py --game shmup`.

---

## 5c. `tools/gen-music.py`

```sh
tools/gen-music.py --game game_poc     # y después: tools/pack-music.py --game game_poc
```

Genera bucles cortos de chiptune propios (CC0) en `assets/music/`: melodía con onda cuadrada, bajo con onda triangular y percusión con ruido, en `.wav` de 8 bits a 11025 Hz. Las canciones están en `SONGS`, por juego, escritas como texto (`"E5 . G5 - ..."`: `.` alarga la nota anterior, `-` es silencio; la percusión, `k` bombo, `s` caja, `h` charles). Ver [musica-del-juego.md](musica-del-juego.md).

---

## 5e. `tools/gen-sfx.py` y `tools/sfx-editor.py`

Los efectos de sonido propios (CC0), con un sintetizador al estilo de sfxr (`tools/sfxlib.py`): cada sonido es un JSON de parámetros en `assets/sfx/` y su `.wav` en `src/sfx/`. `gen-sfx.py` crea los que pide el código y genera los `.wav`; `sfx-editor.py` los retoca o hace nuevos (presets, "parecido", deslizadores, escuchar). Ver [sonidos.md](sonidos.md).

## 5f. `tools/new-game.py`

```sh
tools/new-game.py                                   # menú: carpeta, título, vista, tamaño, jugadores
tools/new-game.py mi_juego --title "MI JUEGO" --view side --size 640x360 --players 1
```

Crea `games/<nombre>/` listo para jugar (`tools/dev.sh <nombre>`) y para cambiarlo con los editores. Todo lo que pone es propio (CC0), así que el juego se puede publicar:

1. **El proyecto de Usagi.** Lo crea `bin/usagi init` (con `meta/usagi.lua`, `.luarc.json`...). Encima copia la plantilla `tools/templates/game/`: el `main.lua` del kit (registro de escenas) y `game/controls.lua`. Escribe `usagi.conf` (el `game_id` sigue el prefijo de los juegos que ya hay) y `data/game.json`.
2. **Los catálogos.** `assets/behaviors.json` (copia del de `game_poc`) y `assets/elements.json` (el de `game_poc` sin los decorados de packs con licencia; en el matamarcianos, el de `gen-ships`).
3. **Los dibujos.** Llama a las funciones de `gen-tiles.py` (baldosas y el explorador) o de `gen-ships.py` (naves y mar).
4. **Los personajes.** Copia con su física el explorador (con las vistas `side` y `top`), el caminante y el perseguidor de `game_poc`; o la nave y la avispa de `shmup`.
5. **El nivel de partida.** `nivel1`, con el `new_level` del editor de niveles: el mismo que hace "Nuevo nivel". Le añade la meta y un enemigo, o dos oleadas en el matamarcianos. Es corto: 40 baldosas, o 3 pantallas en el matamarcianos.
6. **Sonidos y música.** Los de partida de `gen-sfx.py` y una pista de `gen-music.py`.
7. **Empaquetado.** `sync-core.sh`, `fonts.py` y `pack-sprites`.

**A 1920×1080, todo ×3.** `pixel_scale(w, h) = min(w, h) // 360`. Las baldosas y los objetos se guardan 3 veces más grandes; los sprites llevan `"scale": 3`. Los personajes, el catálogo y el nivel multiplican todo lo que va en `px`, `px/s` o `px/s²` (la unidad la dice `behaviors.json`). `game.json` lleva `"screen": {"pixel_scale": 3}`, que hace crecer los tamaños fijos del core (`Config.px`). Explicado en el [capítulo 1 de Kiko](../mapachil/kiko/capitulo-01.md), "Papuch View".

**La plantilla** (`tools/templates/game/src/main.lua`) es igual que el `main.lua` de `game_poc` y de `shmup`. Si cambias el de los juegos en algo que sirva a todos, cámbiala también.

**Prueba:** `tests/new-game/run-in-container.sh` (o `tests/run.sh --new-game`). En una copia del proyecto crea un juego de cada vista, y el bot los juega:
- la pantalla de título;
- el nivel 1: en plataformas llega a la meta, en el matamarcianos lo completa y desde arriba juega sin errores.

Además crea uno de plataformas a 1920×1080 (`nuevo_hd`) y el bot lo juega igual.

## 5d. `tools/fonts.py`

```sh
tools/fonts.py --game shmup          # y después: tools/pack-sprites.py --game shmup
tools/fonts.py --game shmup --list   # fuentes que puede usar
```

Hornea con `usagi font bake` las fuentes de `data/game.json` (`"font"`): la principal en `src/font.png` y las extra en `assets/fonts/baked/<nombre>.png` (`pack-sprites.py` las coloca en `sprites.png` y escribe `src/data/fonts.json`). Solo incluye los alfabetos latinos, la puntuación, las flechas y los símbolos (`--scripts`), no los miles de ideogramas de CJK. Busca las fuentes en `games/<juego>/assets/fonts/` y en `fonts/`. Ver [fuentes.md](fuentes.md).

`spritelib.BakedFont` lee una fuente horneada (la imagen y el bloque zTXt `usagi-font` con las medidas) para que los editores midan y dibujen el texto como el juego.

---

## 6. Editor de animaciones (`tools/anim-editor.py`)

```sh
tools/anim-editor.py [--game game_poc] [--sprite shaia]
```

Edita **sprites**: los dibujos animados. Qué hace cada personaje con ellos (vidas, IA, física) va en el editor de personajes (sección 6b).

### Uso

**Barra superior:** juego, sprite, *Nuevo sprite…*, *Guardar* (Ctrl+S), *Empaquetar sprites* y *Abrir el juego* (lanza `tools/dev.sh`).

- **Izquierda:**
  - lista de animaciones (`+`, Renombrar, Duplicar, Borrar);
  - fps (slider con caja numérica) y bucle;
  - **anclaje:** automático, o fijado con un clic en la vista previa si activas "Fijar con un clic";
  - caja de colisión de referencia (solo para ver; la de verdad es la del personaje).
- **Centro:**
  - **vista previa animada**: fondo de cuadros, línea de suelo y centro del cuerpo en rojo, anclaje en amarillo y caja en azul;
  - **opciones:** zoom, voltear, papel cebolla (el fotograma anterior en transparente) y guías;
  - **línea de tiempo** con miniaturas: clic para elegir; *Mover*, *Hold − / +*, *Duplicar* y *Borrar*.
- **Derecha:** imágenes de la carpeta del sprite, con filtro.
  - Un **doble clic** añade la imagen detrás del fotograma elegido.
  - En GIF, APNG o WebP animados se elige el rango de fotogramas; sus duraciones se convierten en `hold` según los fps. Por ejemplo, un fotograma de 300 ms a 10 fps queda como hold 3.
  - *Importar archivos…* copia imágenes de cualquier sitio a `assets/imports/<sprite>/`; se referencian como `import:archivo.gif`.
  - Un **●** marca las imágenes que ya se usan.
- **Teclas:** espacio (reproducir/pausa), ← → (fotograma), Supr (borrar fotograma).

### Cómo está hecho

| Parte | Dónde |
|---|---|
| Ventana | clase `AnimEditor` (Tk), `_build_ui`, `_build_anim_tab` |
| Datos | `self.defn` (el JSON del sprite en memoria), `self.dirty` |
| Cachés | `self.cells` ((archivo, fotograma) → celda), `self.thumbs` (miniaturas). Se vacían al cambiar de sprite. |
| Bucle | `tick()` cada 16 ms: avanza el reloj y redibuja la vista previa |
| Vista previa | `draw_preview()` compone todo con Pillow (cuadros, cebolla, fotograma, guías), escala con vecino más cercano y lo muestra como una sola imagen |
| Widgets | `tools/tkwidgets.py`: `NumberSlider` (slider + caja), `ScrollFrame` (columna desplazable con rueda) |

**Detalles de Tk que conviene saber** (valen para los tres editores):
- Las imágenes `ImageTk.PhotoImage` se borran si nadie guarda una referencia. Por eso hay `self._preview_photo`, `self.tl_images`, `self.canvas_imgs`...
- `NumberSlider` selecciona el texto al entrar en la caja (si no, lo escrito se añade al número anterior) y, al cambiar de pestaña, el foco va a las pestañas para que ninguna caja se quede con él. Ambos fallos salieron en las pruebas.
- El tema es `clam`. La fuente por defecto no tiene símbolos como ⏸, así que se usa texto.

---

## 6b. Editor de personajes (`tools/character-editor.py`)

```sh
tools/character-editor.py [--game game_poc] [--character esqueleto]
```

Un **personaje** junta un sprite (o una caja de color) con un **comportamiento** (el del jugador o una IA de enemigo) y sus números. Con él se crean jugadores y enemigos **sin programar**: un "esqueleto rápido" es el esqueleto con otra velocidad y otra vida, y no necesita código.

### Uso

**Barra superior:** juego, personaje, *Nuevo…* (pide un id y el comportamiento), *Duplicar…*, *Borrar*, *Guardar* (Ctrl+S) y *Abrir el juego*.

| Pestaña | Qué se edita |
|---|---|
| **General** | nombre; comportamiento (cambiarlo conserva lo que encaje: la vida sí, la visión de un guardia no en un volador); vistas en las que puede salir (`side`, `top`); sprite o "sin sprite" (caja del color elegido); caja de colisión (ancho, alto y, en el jugador, alto agachado), con *Ajustar la caja al dibujo*; **sombra**: sin sombra, transparente o trama de puntos; tamaño automático (lo calcula el empaquetador) o a mano (ancho, alto, desplazamiento), opacidad y si se encoge al saltar; *Calcular automáticamente* vuelve al tamaño automático. A la derecha, el personaje con su caja en azul y su sombra. |
| **Animaciones** | una fila por **pose** del comportamiento (el guardia: patrullar, alerta, embestir, aturdido, golpeado) con la animación del sprite que se ve en ella. "(la de su mismo nombre)" usa la animación que se llama como la pose. ⚠ avisa si el sprite no la tiene. Clic en una fila para verla animada. |
| **Controles** (jugador) | qué puede hacer (moverse, saltar, agacharse, disparar); **vidas por dificultad** (fácil, normal, difícil); invulnerabilidad tras un golpe, cadencia, velocidad y daño de la bala, vida extra cada N puntos, vidas máximas. |
| **Comportamiento** (enemigo) | los números de su IA: vida, puntos, daño, distancia de patrulla, visión, tiempo de aviso... con su explicación debajo. |
| **Física** | una subpestaña por vista con sliders y una **simulación**: el salto completo, el corto y el doble (jugador); la caída y el paseo, más la embestida (enemigos que andan); la ondulación (voladores); lo que recorre en un segundo (vista desde arriba). |

**Guarda** `src/data/characters/<id>.json` (y su id en `characters/index.json`) y `src/data/physics/<id>.json`. Con el juego abierto (*Abrir el juego* o `tools/dev.sh`), **al guardar se aplica al momento**.

### Los datos

**`games/<juego>/assets/behaviors.json`: el catálogo.** Lo lee solo el editor. Para cada comportamiento:

```json
"guard": {
  "label": "Guardia (patrulla, avisa y embiste)", "type": "enemy", "views": ["side"],
  "poses": { "patrol": "patrullar", "alert": "alerta (aviso)", "charge": "embestir", ... },
  "stats":   { "sight": {"label": "Visión", "min": 20, "max": 1500, "step": 10, "default": 300, "unit": "px", "help": "..."}, ... },
  "physics": { "side": { "speed": {...}, "charge_speed": {...}, "gravity": {...}, "max_fall": {...} } }
}
```

Los enemigos tienen además, en la pestaña Comportamiento, la sección **Fases (jefes)**: el `"phases"` del personaje (ver [autoscroll.md](autoscroll.md), sección 11). Cada fase tiene su porcentaje de vida y una lista de cambios de stats, con los mismos controles que los stats de arriba (`build_phases`, `add_phase`, `add_phase_change`, `set_phase_key`...). Se guardan ordenadas de más vida a menos; si mover un porcentaje cambia el orden, el panel se vuelve a dibujar para que cada "Fase n" siga siendo la suya.

Un stat que no es un número sino una opción de una lista lleva `choices` (`{valor: texto}`) en vez de `min`/`max`/`step`; el editor lo enseña como un desplegable y guarda el valor:

```json
"shot_pattern": {"label": "Patrón de disparo", "default": "aimed",
                 "choices": {"aimed": "apuntado al jugador", "fan": "abanico fijo", "ring": "anillo", "spiral": "espiral"}}
```

El del jugador (`"player"`) añade `controls` (qué casillas salen) y `lives` (el rango de las vidas).

**`src/data/characters/<id>.json`: un personaje.** Lo lee el juego (`core/characters.lua`):

```json
{ "name": "Esqueleto", "type": "enemy", "behavior": "guard", "views": ["side"],
  "sprite": "skeleton", "color": "light_gray", "size": {"w": 56, "h": 100},
  "anims": {"patrol": "walk", "alert": "windup", "charge": "thrust", "recover": "stunned", "hurt": "hurt"},
  "stats": {"hp": 4, "points": 400, "damage": 1, "patrol": 160, "sight": 300, ...} }
```

El jugador lleva además `controls`, `lives` (`{"easy": 5, "normal": 3, "hard": 2}`) y `size.crouch_h`.

Todos pueden llevar `shadow` (`core/shadow.lua`, explicado en [sprites-y-animacion.md](sprites-y-animacion.md), sección 7b):

```json
"shadow": { "style": "pattern", "size": "auto", "opacity": 0.4, "shrink_in_air": true }
"shadow": { "style": "alpha", "size": "manual", "width": 0.8, "height": 8, "offset_x": 0, "offset_y": 0, ... }
```

**`src/data/physics/<id>.json`: su física, por vista:** `{"side": {"run_speed": 180, ...}, "top": {"speed": 160}}`.

**Reparto:** los números de **combate** (vida, puntos, daño, visión, tiempos) van en el personaje (`stats`); los de **movimiento** (velocidades, gravedad, salto), en la física. La dificultad multiplica algunos al crear el enemigo (`core/kit/game/difficulty.lua`).

### Cómo está hecho

| Parte | Dónde |
|---|---|
| Ventana y pestañas | clase `CharacterEditor`, `_build_general`, `_build_anims`, `build_rules` (se rehace según el tipo), `PhysicsPanel` |
| Datos | `self.char` (el JSON en memoria), `self.dirty`; `load_into_ui()` vuelca el personaje en los controles (con `self.loading` activo, para que eso no marque cambios) |
| Comportamientos | `new_character()` (personaje nuevo con los valores por defecto) y `fit_to_behavior()` (al cambiar de comportamiento) |
| Sprites | `frame_at(pose, t)`: el fotograma de la animación de esa pose en el instante t, con sus `hold`; lo usan la vista previa y la simulación de física |
| Sombra | `load_shadow()` (en automático, los controles enseñan los números calculados), `on_shadow(manual)` (tocar ancho, alto o desplazamiento la pasa a `"manual"`), `shadow_auto()`, `draw_shadow()`; el cálculo es `spritelib.shadow_config` / `shadow_rows` / `shadow_image`, **copia de `Shadow.resolve` / `Shadow.rows`** (`core/shadow.lua`) |
| Física | `tools/physicsui.py`: `PhysicsPanel` (sliders por vista, sacados de `behaviors.json`) y las simulaciones `simulate_jump`, `simulate_fall_walk`, `simulate_wave` |

**Las simulaciones son copias en Python del juego** y deben coincidir con él: `simulate_jump` = `Platformer.move` + `Physics.step` (con el doble salto de `air_jumps`); `simulate_fall_walk` = `Walker`/`Guard` con `Physics.step`; `simulate_wave` = `Flyer`. Si cambias la física en Lua, cámbiala también aquí, o la simulación mentirá.

**Añadir un número a un comportamiento que ya existe** (por ejemplo, que el guardia salte):
1. Úsalo en la IA (`core/kit/entities/enemies/guard.lua`) con su valor por defecto en `Guard.stats` (combate) o en `Guard.physics.<vista>` (movimiento).
2. Descríbelo en `assets/behaviors.json` (`label`, `min`, `max`, `step`, `default`, `unit`, `help`). El editor lo muestra sin más cambios.
3. Si es de física y cambia el movimiento, refléjalo en la simulación de `physicsui.py`.

**Añadir un parámetro de física del jugador:**
1. Añádelo a `Platformer.DEFAULTS` y úsalo en `core/platformer.lua`, con su prueba en `tests/lua/test_platformer.lua`.
2. Descríbelo en `behaviors.json` → `player.physics.side`.
3. Si afecta al salto, refléjalo en `simulate_jump`.

**Añadir una IA nueva:** ver [ia-enemigos.md](ia-enemigos.md), sección "Enemigos hechos con datos".

---

## 7. Editor de niveles (`tools/level-editor.py`)

```sh
tools/level-editor.py [--game game_poc] [--level level1]
```

### Uso

**Barra superior:**
- juego y nivel;
- *Nuevo nivel…*: pide el nombre y la **vista**. Uno **lateral** sale con suelo de hierba; uno **desde arriba**, con suelo de pradera y un muro alrededor. Los dos llevan el inicio del primer personaje jugador de esa vista;
- *Propiedades…*: título, **vista**, **siguiente nivel** (`next`), **cámara** (sigue al jugador o por pantallas; con pantallas, el nivel dibuja su rejilla en rosa), **mapa** (modo para este nivel y "apuntar al descansar", [mapa.md](mapa.md)), ancho y alto en baldosas y color de fondo. Al cambiar la vista cambia la paleta;
- *Guardar* (Ctrl+S);
- *Probar*, con la opción *con debug*: guarda, empaqueta si los elementos han cambiado y abre el juego en el nivel;
- *Deshacer* / *Rehacer* (Ctrl+Z / Ctrl+Y);
- zoom y rejilla.

**Modos (arriba a la izquierda):**
- **Delante (juego):** la paleta depende de la **vista del nivel**:
  - **lateral:** Terreno, Pendientes, Plataformas y Bloques;
  - **desde arriba:** Suelos (se pisan, no chocan) y Paredes (terrenos y bloques).
  
  Y en las dos: Objetos (la meta), Inicio del jugador (uno por cada personaje jugador), Enemigos (los personajes enemigos) y Decorados. Solo salen los personajes que pueden aparecer en esa vista (su `views`). La casilla "Decorados delante de los personajes" decide si un decorado nuevo tapa a los personajes.
- **Fondo (parallax):** lista de capas (`+`, `−`, ▲ ▼ para reordenar, Renombrar), con su **factor** (0 = quieta, 1 = se mueve con el mundo) y su **repetición** en px (0 = no se repite). La paleta solo muestra decorados, que se colocan en la capa elegida tal y como se verán con la cámara en la posición actual. Las demás capas y el primer plano se ven en transparente.

**Ratón:**
- **Clic izquierdo:** pone el pincel. Al arrastrar se pintan baldosas seguidas. Sobre un objeto o decorado ya puesto, lo selecciona y lo mueve.
- **Clic derecho:** borra lo que hay debajo; al arrastrar, borra baldosas.
- **Desplazar y zoom:** botón central o espacio + arrastrar para mover la vista; rueda para desplazar en vertical, Mayús + rueda en horizontal, Ctrl + rueda para el zoom. También las flechas.
- **Mayús al colocar:** sin ajustar a la rejilla.
- **Supr:** borra lo seleccionado.

**Reglas de colocación:**
- **Baldosas:** a la rejilla de 32 px. El terreno lleva la capa de hierba arriba de forma automática (*autotiling*): si encima hay terreno, se usa la baldosa de relleno.
- **Pendientes:** en la fila de **encima** del suelo más bajo. Las suaves ocupan dos baldosas: la mitad baja y la alta.
- **Objetos y personajes:** se apoyan **por los pies** en la rejilla (x = centro de la baldosa, y = borde de la baldosa). La meta es única: si pones otra, sustituye a la que había. Hay **un inicio por jugador**: el número lo dice *Inicio del jugador nº* (debajo de "Decorados delante..."), y un inicio nuevo sustituye al de ese mismo jugador, sea del personaje que sea. Encima de cada uno se ve `J1`, `J2`... ([varios-jugadores.md](varios-jugadores.md)).
- **Decorados:** por su esquina superior izquierda, con una rejilla de 8 px.

El recuadro blanco marca la **pantalla inicial** (640×360) alrededor del inicio del jugador.

**Mecanismos y disparadores** (categorías *Mecanismos* y *Disparadores* de la paleta, panel de la derecha, cables y *Probar este disparador*): ver [disparadores.md](disparadores.md), sección 6. El código está en `tools/levelmech.py`.

**Probar en caliente:** con el juego abierto desde *Probar*, cada vez que guardas, el nivel se recarga en el juego sin reiniciar la partida (ver [niveles.md](niveles.md), sección "Recarga en vivo").

### Cómo está hecho

| Parte | Dónde |
|---|---|
| Datos | `self.level` (JSON del nivel), salvo las baldosas, que viven en `self.tiles` (diccionario `(x, y) → baldosa`) para que pintar y borrar sea inmediato. `level_json()` las vuelve a convertir en lista al guardar. |
| Elementos | `spritelib.element_images()` da las imágenes de baldosas (pendientes incluidas) y decorados. Los personajes salen de `src/data/characters/` (`self.characters`). `object_key(o)` da la clave de un objeto del nivel (`"player:<id>"`, el id de un enemigo o `"goal"`); `object_info()` y `object_image()` dan su tamaño y su dibujo (sprite o caja del personaje, decorado o rectángulo de color). |
| Paleta | `build_brushes()` crea un `Brush` por elemento (`kind`: terrain, slope, tile, object, decor); `draw_palette()` la dibuja en un Canvas |
| Vista | `view_x`, `view_y` (esquina de la vista en el mundo) y `zoom`. `to_world()` convierte del ratón al mundo. Las barras de desplazamiento se calculan a mano (`update_scrollbars`, `_scroll_cmd`). |
| Dibujo | `render()` compone **toda la vista en una imagen de Pillow** a escala 1: fondo, capas de parallax, decorados de detrás, baldosas, objetos, decorados de delante, rejilla, selección y vista previa del pincel. Después la escala por el zoom (vecino más cercano). Las transparencias del modo Fondo usan `fade()` con caché. `request_render()` agrupa los redibujados (como mucho uno cada 15 ms). |
| Parallax | `item_screen_positions()` aplica la misma fórmula que el juego (`core/level.lua`, `draw_background`): posición − cámara × factor, con repetición |
| Ratón | `on_left_down` / `on_left_drag` / `on_left_up`, `apply_brush` (según el tipo de pincel), `on_right_*` / `erase_at`, `hit()` (qué objeto o decorado hay bajo el ratón) |
| Deshacer | `push_undo()` guarda una copia completa del nivel **al empezar** cada acción (pulsar el ratón), no en cada píxel del arrastre. Pila de hasta 200 pasos. |
| Guardar | `save()` escribe el nivel y `levels/index.json` (lista de niveles para el menú del juego). `play()` lanza `tools/dev.sh <juego> --level <nombre> [--debug]`. |

**El autotiling está dos veces y debe coincidir:** en el editor (`tile_key`) y en el juego (`Tilemap.new`).

**En el nivel**, el inicio es `{"type": "player", "character": "shaia", "x", "y"}` y un enemigo es `{"type": "<id del personaje>", "x", "y"}`.

**Añadir un enemigo:** no se toca el editor de niveles. Se crea en el editor de personajes y aparece en la paleta.

**Añadir un tipo de objeto** que no sea un personaje (por ejemplo, una moneda):
1. En `assets/elements.json`, `objects`: `"coin": {"label": "Moneda", "w": 16, "h": 16, "decor": "coin"}` (o `color`).
2. En el juego, haz que la escena `level.lua` lo cree a partir de `Level.objects(lv, "coin")`.

El editor no necesita cambios: la paleta sale de `elements.json`.

**Añadir un tipo de pincel nuevo** (por ejemplo, rellenar un rectángulo):
1. Crea un `Brush` con un `kind` nuevo en `build_brushes`.
2. Trátalo en `apply_brush` y, si hace falta, en `on_left_drag`.
3. Dibuja su vista previa en `render`.
4. Añade una comprobación en `tests/gui/level_editor_smoke.py`.

---

## 7b. Editor de mundos (`tools/world-editor.py`)

```sh
tools/world-editor.py [--game game_poc] [--world demo_mundo]
```

Salas (niveles) en la rejilla del mapa del mundo, sus zonas y sus salidas por los bordes, con avisos de lo que no encaja; y la pestaña **Juego** para `data/game.json`. Explicado en [mundos.md](mundos.md), sección 4. Prueba: `tests/gui/world_editor_smoke.py`.

## 7c. Editor de cinemáticas (`tools/cutscene-editor.py`)

```sh
tools/cutscene-editor.py [--game game_poc] [--cutscene rey_saluda]
```

Pasos de la cinemática, formulario de cada uno y vista previa con un simulador en Python. Las imágenes (retratos e ilustraciones) se declaran en `assets/images.json` y las empaqueta `pack-sprites.py` (`src/data/images.json`). Explicado en [cinematicas.md](cinematicas.md), sección 4. Prueba: `tests/gui/cutscene_editor_smoke.py`.

## 8. Pruebas (`tests/`)

```sh
tests/run.sh          # física, mapas y personajes en Lua (un segundo, sin ventana)
tests/run.sh --gui    # además, los tres editores en un contenedor con pantalla virtual
tests/run.sh --game   # además, el bot juega los escenarios
tests/run.sh --all    # todo
```

### Pruebas en GitHub (`.github/workflows/tests.yml`)

En cada PR, y al fusionar en `main`, GitHub Actions ejecuta solo todas las pruebas de `tests/run.sh --all`. Cada grupo va en su propia máquina y todos a la vez:
- Lua (con `lua-language-server --check`);
- editores;
- el bot en cada juego;
- herramientas compiladas;
- exportación.

El resultado sale en la PR: una ✔ verde o una ✘ roja por grupo. Si algo falla, las capturas y los registros (`tests/*/out/`) se descargan desde la página de la ejecución, en **Artifacts**.

Diferencias con tu ordenador:
- **Usagi oficial:** `bin/usagi` es el de `scripts/install-usagi.sh`, sin nuestros parches.
- **Sin los packs con licencia:** los personajes que los usan se dibujan como cajas, igual que en las capturas de la guía. Por eso ninguna prueba puede depender de los dibujos de picopico.
- **Máquinas recién creadas:** cada ejecución crea de cero las imágenes de los contenedores.

Para que una PR no se pueda fusionar con pruebas en rojo, añade los grupos como "status checks" obligatorios en el ruleset de `main` (Settings → Rules).

### Pruebas de Lua (`tests/lua/`)

- **`run.lua`:** ejecutor mínimo con `test(nombre, fn)`, `expect(cond, msg)` y `near(a, b, tolerancia, msg)`. Se puede filtrar: `lua tests/lua/run.lua slope`.
- **`shim.lua`:** sustituye las globales del motor (`util`, `usagi`, `gfx`) por versiones en Lua puro. Si un módulo de `core/` empieza a usar otra función de `util`, añádela aquí con el mismo comportamiento.
- **`helpers.lua`:** `H.map({...})` construye un mapa con dibujos de texto:
  ```lua
  local lv = H.map({
    "..........",
    "..../#####",   -- "/" pendiente 45°, "#" terreno, "=" plataforma, "B" bloque
    "##########",   -- "a" "b" suave que sube, "c" "d" suave que baja, "\" baja 45°
  })
  ```
- **Qué cubren:** aterrizar, paredes, techos, plataformas de un sentido, agujeros, subir y bajar pendientes sin despegarse ni hundirse, autotiling, altura del salto, salto variable, aceleración, coyote time, jump buffer, doble salto (`air_jumps`) y la lectura de personajes (`core/characters.lua`: índice, valores por defecto, poses, física por vista, vidas por dificultad). Las de personajes sustituyen `usagi.read_json` por una tabla de archivos falsos.
- **Prueba de regresión:** "aterrizar en una pendiente avanzando cuesta arriba no hunde" reproduce un fallo real. Se comprobó que **falla con el código antiguo** y pasa con el actual. Cuando arregles un fallo de física, añade una prueba así: primero que falle, después el arreglo.

### Pruebas de los editores (`tests/gui/`)

- **`*_smoke.py`:** abren el editor, simulan ratón y teclado con eventos de Tk (`event_generate`) sobre coordenadas calculadas a partir de la vista, y comprueban el JSON resultante. Restauran o borran lo que crean. La del editor de personajes duplica el esqueleto como "esqueleto rápido", le cambia la física y la vida, lo guarda, comprueba los JSON y el índice, prueba el cambio de comportamiento y las vidas y el doble salto de Shaia.
- **`run-in-container.sh`:** las ejecuta en Fedora con Xvfb, sobre una **copia** del proyecto. Construye la imagen `usagi-tk-test` la primera vez. Las capturas quedan en `tests/gui/out/`.
- **Imágenes de los packs:** `tests/source-mounts.py` saca de las definiciones de personajes (`source`) y de `elements.json` (`sources`) las carpetas `~/...` que existen en el ordenador, y los dos lanzadores (editores y juego) las montan **en solo lectura** en la misma ruta bajo `/root`. Se usa `--security-opt label=disable` en vez de `:z`, para no cambiar las etiquetas SELinux de tus carpetas.

### Pruebas del juego (`tests/game/`)

```sh
tests/game/run-in-container.sh [filtro]     # o tests/run.sh --game
```

Un **bot** (`bot_controls.lua`: corre a la derecha, salta, se agacha y dispara; en los niveles vistos desde arriba va hacia el enemigo más cercano y rodea las paredes) juega cada escenario de `tests/game/scenarios/*.json` dentro de un contenedor con pantalla virtual y **gráficos por software** (Mesa). Funciona aunque la pantalla del ordenador esté bloqueada. Con la pantalla bloqueada, GNOME deja de presentar fotogramas y un juego abierto en el escritorio cae a 1 fotograma por segundo, porque Usagi espera a la sincronización vertical.

Un escenario:

```json
{ "description": "El bot recorre level1 de principio a fin",
  "start": "level", "level": "level1", "debug": true, "seconds": 45,
  "expect_scene": "game_over", "expect_result": "clear", "shots": [3, 9] }
```

- **`start`:** escena inicial (`title`, `level`, `game_over`); con `level`, el nivel va en `"level"`.
- **`expect_scene` / `expect_result`:** la prueba pasa si se llega a esa escena con ese `State.result`. Sin `expect_scene`, pasa si aguanta `seconds` sin errores.
- **`shots`:** segundos en los que se guarda una captura (`tests/game/out/<escenario>_<t>s.png`).
- **`god`, `slow`:** opciones del modo debug (necesitan `"debug": true`, como el menú F2).
- **`expect_enemies`:** ids de personajes que tiene que haber entre los enemigos del nivel (el arnés escribe una línea `ENEMIES ...`).
- **`expect_no_shots`:** falla si el jugador dispara (para personajes sin disparo).
- **`players`:** varios jugadores, `[{"source": "any"}, {"source": "idle", "character": "shaia"}]` (`State.members`); la fuente `"idle"` del bot se queda quieta.
- **`expect_friendly_hits`:** `true` pasa en cuanto una bala de un jugador hiere a otro; `false` falla si pasa.
- **`expect_max_x`:** falla si el jugador 1 pasa de esa x (una puerta cerrada).
- **`expect_lives_lost`:** `true` pasa en cuanto el J1 pierde una vida; `false` falla si la pierde.
- **`expect_slides`**, **`shot_on_slide`:** cámara por pantallas: pasa tras N deslizamientos; captura en mitad del primero (`<escenario>_slides.png`).
- **`expect_map`**, **`open_map_at`:** el mapa del nivel (`{"has_map": true, "min_seen": 6}`); abrir el mapa completo en un segundo para la captura.
- **`expect_alarm`**, **`forbid_alarm`:** sigilo: pasa al llegar la alarma a esa fase; falla si salta la alerta.
- **`route`:** bot de ruta, una secuencia de tramos `{"until", "move_x", "move_y", "jump_every", "shoot"}`.
- **`fight`:** bot de pelea, para un jefe en la vista lateral: se gira hacia el enemigo más cercano, se queda a unos 600 px, dispara sin parar y salta cuando le embiste. Sin enemigos, corre a la derecha (a la meta).
- **`fall_at`**, **`expect_respawn`:** el J1 cae con su última vida; pasa si vuelve a jugar desde el punto de guardado.
- **`check_after`:** con `expect_mech_state`, solo a partir de ese segundo.
- **`world`**, **`expect_room`**, **`shot_on_room_change`:** empezar un mundo; pasar al llegar a una sala; captura a mitad de la primera transición.
- **`expect_cutscenes`**, **`shot_on_cutscene`:** cinemáticas vistas en orden (y el jugador vuelve a moverse; con `expect_scene`, todas vistas al llegar); captura a mitad de un diálogo.
- **`window_shot`**, **`window_check`:** captura de la **ventana** (con shaders) en ese segundo (`<escenario>_window.png`) y comparación del brillo de dos puntos de la pantalla del juego: `{"bright": [x, y], "dark": [x, y], "min_ratio": 3}` o, como contraprueba, `"max_ratio"` (`tests/game/window_check.py`).
- **`expect_level`:** pasa al empezar ese nivel (niveles encadenados con `next`; el arnés escribe `SCENE level <nivel>`).
- **`expect_shadow`:** la sombra del jugador se dibuja y, cuando salta alto, se queda en el suelo y no bajo sus pies (envuelve `Shadow.draw` y `Shadow.draw_ellipse` para ver dónde la pinta).

**Cada escenario es de un juego:** su campo `"game"` (sin él, `game_poc`). `run-in-container.sh --game shmup` juega los de ese juego; `tests/run.sh --game` juega los de los dos. Opción **`perf`** (`{"min_bullets": 400, "max_update_ms": 8, "after": 4}`): mide el tiempo de CPU de `_update` con `os.clock` (la lógica; el dibujo con Mesa usa otros hilos y no se mide) y cuántas balas hay; imprime una línea `PERF`. La usa `shmup_balas` (tres jefes con espirales: más de 1000 balas a la vez).

**Personajes y niveles solo de prueba** (`tests/game/fixtures.json`; los de otro juego, en `tests/game/fixtures-<juego>.json`): `tests/game/fixtures.py` los crea en la copia del juego, a partir de los de verdad. Por ejemplo, `sin_disparo` es Shaia sin disparo y `test_sin_disparo` es `level1` empezando con ella. Así se prueban casos sin ensuciar el juego. En los niveles, `player` cambia el personaje del inicio, `replace` cambia tipos de objeto, `remove` quita los objetos de unos tipos, `add` añade objetos (por ejemplo, el inicio del jugador 2) y `set` cambia campos del nivel (`"friendly_fire": true`). En los mundos (`"worlds"`), `from`, `replace_levels` (otro nivel para una sala) y `set`. En los niveles, también `replace_tiles` (`{"brick": "flagstone"}`; `null` quita las baldosas de ese tipo). Los niveles hechos a mano solo para las pruebas van en `tests/game/levels/` y se copian tal cual.

**Cómo funciona.** El lanzador hace una copia del proyecto y, en esa copia:
- sustituye `game/controls.lua` por el bot;
- añade `tests/game/harness.lua` como `test_harness.lua`, con `require("test_harness")` al final de `main.lua`.

El arnés envuelve `_init`, `_update`, `_draw` y `SwitchScene` para:
- empezar en la escena pedida;
- registrar los cambios de escena (líneas `SCENE`);
- hacer las capturas;
- convertir cualquier error de Lua en un fallo (`pcall`);
- terminar con `RESULT ok|fail <motivo>` y `usagi.quit()`.

### Probar el juego sin manos, a mano

Las mismas técnicas sirven para depurar algo concreto:
- **Bot:** sustituir `game/controls.lua` en una copia del juego por una versión que devuelve una intención fija (correr a la derecha, saltar cada cierto tiempo, disparar) y ejecutar `bin/usagi run copia/` con `timeout`.
- **Registros:** añadir `print(...)` en la copia (posición, estado, transiciones de la IA) y leer la salida de la terminal.
- **Capturas sin herramienta de capturas:** `gfx.get_px(x, y)` lee los píxeles del último fotograma. Recorrer los 640×360 y volcarlos por `print` permite rehacer la imagen con Pillow. La primera lectura sale en negro: hay que llamar antes una vez a `gfx.get_px` para activarlo.

---

## 9. Problemas conocidos y por hacer

- **Editor de niveles:**
  - No hay selección múltiple, copiar y pegar, ni rellenar zonas.
  - Las plataformas no admiten pendientes.
  - Un nivel muy grande (miles de baldosas visibles a zoom 0,5) puede ir lento, porque se recompone toda la vista con Pillow.
- **Editor de animaciones:** no permite recortar ni escalar fotogramas sueltos, y el anclaje es uno por personaje (no por animación).
- **Física:** no hay plataformas de un sentido en pendiente, ni forma de bajar atravesando una plataforma. Los enemigos voladores ignoran el terreno.
- **`gen-tiles.py`:** son baldosas provisionales; con un tileset de verdad basta con apuntar `elements.json` a sus PNG.
