# Licencias de assets

El **código** del proyecto es de dominio público ([UNLICENSE](../../UNLICENSE)). Este documento trata solo los **recursos**.

**Documento único** sobre las licencias de los recursos (imágenes, sonido, música, fuentes) del proyecto: qué se puede subir al repositorio y qué no, de dónde sale cada cosa y cómo está configurado `.gitignore` para cumplirlo. El resto de la documentación y el código remiten aquí; si cambia algo de licencias, se cambia **solo en este fichero**.

## Dónde va cada recurso

| Carpeta | Qué va | ¿Se sube? |
|---|---|---|
| `games/<juego>/assets/` (`tiles/`, `images/`, `sfx/`, `kiko/`...) | **lo nuestro**: dibujado, sintetizado o compuesto por nosotros o por código | sí (CC0) |
| `games/<juego>/assets/thirdparty/<autor>/` | **de otros, con una licencia que deja subirlo y publicarlo** (CC0, CC BY, OFL...) | sí, **con su archivo de licencia al lado**, apuntado aquí en "Recursos que sí se pueden subir" y, si pide atribución, en los créditos del juego |
| `games/<juego>/assets/licensed/<autor>/` | **de otros, con una licencia que NO deja publicarlo** (picopico256) | **no**: está en `.gitignore`; cada uno lo copia a mano |
| `fonts/` | las fuentes compartidas por todos los juegos, con su licencia al lado | sí (ver [fuentes.md](fuentes.md#las-fuentes-compartidas-fonts)) |

`tests/run.sh` comprueba (`tests/sync/check_assets.py`) que cada carpeta de `assets/thirdparty/` lleva su licencia (un archivo `LICENSE`, `OFL.txt`, `README`...) y está apuntada en este documento. Las rutas de `thirdparty/` y `licensed/` en los JSON (`source` de los sprites, `sources` de `elements.json` e `images.json`) se escriben relativas a la carpeta del juego, por ejemplo `assets/thirdparty/kenney/...`.

## ⚠️ Sprites de picopico256: NO se suben

Los personajes que usa el juego vienen de packs de **picopico256** (proyecto "Ruin Runners"). Están dentro del proyecto, en `games/game_poc/assets/licensed/picopico/` (las carpetas y los `.zip` originales), pero esa carpeta está en `.gitignore` (`games/*/assets/licensed/`): **no se sube**. Qué archivo usa cada cosa y qué herramientas los leen: [games/game_poc/assets.md](../../games/game_poc/assets.md).

| Pack | Qué hay | Lo usa |
|---|---|---|
| `ruin_runners_shaia` | Shaia, esqueleto, fondos de mazmorra, barriles, cofres, objetos, efectos | jugadora, enemigo `guard`, decorados |
| `harpy_ver01_01` | arpía | enemigo `flyer` |
| `shaia_ver03_01` … `shaia_ver05_01` | más animaciones de Shaia | (sin usar todavía) |
| `shaia_ver06_01` | caras de Shaia (64×64) e ilustraciones (640×360) | retratos e ilustraciones de las cinemáticas (`assets/images.json`: `shaia_1` … `shaia_6`, `shaia_ilustracion_1` … `_4`) |

**Su licencia** (`document/readme_ENG.txt` de cada pack):
- **Se permite** usarlos en juegos, también comerciales, y modificarlos. El crédito es opcional ("picopico256").
- **Se prohíbe** redistribuir los archivos, con o sin cambios, o publicarlos **de forma que otros puedan obtener las imágenes**. Se permite incluirlos dentro de un juego siempre que no se puedan extraer con el uso normal.

**Qué hacemos para cumplirla:**
- **Fuera del repo:** todo lo que contiene sus imágenes está en `.gitignore` (ver la sección siguiente). Los packs van en `games/<juego>/assets/licensed/`, que se ignora entera: un pack nuevo con licencia, ahí.
- **Cada persona los genera** desde su propia copia de los packs con `tools/pack-sprites.py`. Las definiciones (`assets/anims/*.json`) solo apuntan a las carpetas de `assets/licensed/picopico/`.
- **Sí se suben** los JSON generados (`src/data/anims/*.json`, `src/data/elements.json`, `src/data/images.json`), porque solo tienen números: posiciones y velocidades, no imágenes. `assets/images.json` solo apunta a las carpetas de `assets/licensed/picopico/`.
- **Capturas de pantalla:**
  - las de las pruebas (`tests/*/out/`) muestran los sprites, así que **no se suben**;
  - las de la guía de niños (`docs/mapachil/img/`) se hacen **sin** los packs (`scripts/capturas/hacer-capturas.sh`), con los personajes como cajas de colores.
- **Al exportar** (`tools/export.py`), todo lo que sale de `assets/licensed/` (o de fuera del proyecto) cuenta como "con licencia": el exportador avisa de que el paquete no se puede publicar.
- **En las pruebas** (contenedores), `tests/source-mounts.py` monta `assets/licensed/` en solo lectura, porque la copia del proyecto que usan no lleva lo que está en `.gitignore`.
- **Si falta un pack** en un ordenador, `pack-sprites.py` omite lo que lo usa con un aviso: los personajes se dibujan como rectángulos y los decorados y retratos, sin dibujo.

**Antes de publicar un juego** (exportarlo con `tools/export.py`), revisar que el formato exportado cumple "no se pueden extraer con el uso normal". Todos los paquetes llevan `sprites.png` dentro: el `.usagi`, los ejecutables, la versión web y el APK de Android; en la web, cualquiera puede descargarse `game.usagi`. Por eso el exportador **avisa** si el juego lleva dibujos de `assets/licensed/`: `game_poc` se puede jugar en tus aparatos, pero no publicar. Ante la duda, preguntar al autor o usar otros dibujos.

## `.gitignore` relacionado con las licencias

| Patrón | Qué es | Quién lo genera | Por qué no se sube |
|---|---|---|---|
| `games/*/assets/licensed/` | **los packs con licencia** (los de picopico256, en `games/game_poc/assets/licensed/picopico/`) | se copian a mano | son los archivos originales, que no se pueden redistribuir |
| `games/*/src/sprites.png` | la hoja de sprites que carga Usagi (personajes de picopico256 + baldosas y decorados) | `tools/pack-sprites.py` | contiene los sprites de picopico256 |
| `games/*/assets/sprites/` | la hoja de cada personaje por separado | `tools/pack-sprites.py` | contiene los sprites de picopico256 |
| `games/*/assets/imports/` | imágenes importadas desde el editor de animaciones | `tools/anim-editor.py` (Importar archivos) | pueden ser de cualquier origen y licencia |
| `tests/gui/out/` | capturas de las pruebas de los editores | `tests/gui/run-in-container.sh` | muestran los sprites de picopico256 |
| `tests/game/out/` | capturas y registros de las pruebas del juego | `tests/game/run-in-container.sh` | muestran los sprites de picopico256 |
| `/export/` | los juegos exportados | `tools/export.py` | **llevan dentro** los sprites (ver "Antes de publicar un juego") |

El resto de `.gitignore` no tiene que ver con licencias: son archivos generados o temporales.
- **Generados:** `bin/`, `/build/` (también la documentación en HTML), `__pycache__/`, `games/*/src/core/`, `games/*/src/data/dev.json`.
- **Salidas de pruebas:** `tests/build/out/`, `tests/export/out/` y `tests/new-game/out/`. Son de juegos con dibujos propios, pero tampoco se suben.

Ojo con **`captures/`**: las capturas F8 y los GIF F9 de Usagi también muestran los sprites.

**Si se añade un pack con licencia restrictiva**, va en `games/<juego>/assets/licensed/`, que ya está ignorada; el exportador y las pruebas lo tratan bien solos. Si genera algo fuera de esa carpeta, hay que añadir esa ruta a `.gitignore`, con un comentario que remita a este fichero, y a la tabla de arriba.

## Recursos que no se pueden subir pero sí se usan en documentación

- **Capturas para la documentación:** se hacen **sin** los packs restringidos. Los personajes salen como cajas de colores o con dibujos propios (el conejo). Las de la guía de niños se generan con `scripts/capturas/hacer-capturas.sh`, que monta el proyecto sin los packs.
- **Comprobación rápida antes de subir capturas:** que no se vea a Shaia (tampoco sus caras ni ilustraciones), al esqueleto, a la arpía ni los fondos de mazmorra.

## Recursos que sí se pueden subir

| Recurso | Origen | Licencia |
|---|---|---|
| Motor Usagi (`bin/usagi`, no se sube porque se descarga) | [usagiengine.com](https://usagiengine.com), Brett Chalupa | dominio público (UNLICENSE) |
| Documentación y libro de Usagi (`docs/usagi-*.md`, `docs/tecnica/usagi/book/`) | repositorio de Usagi | dominio público / CC0 |
| Fuente x8y12pxDenkiChip (`fonts/x8y12pxDenkiChip.ttf`) | [hicchicc/x8y12pxDenkiChip](https://github.com/hicchicc/x8y12pxDenkiChip)  | SIL Open Font License 1.1 (`fonts/x8y12pxDenkiChip-OFL.txt`): se puede subir al repo y publicar con el juego, siempre con su licencia al lado; no se puede vender la fuente sola. Al hornearla, `tools/fonts.py` le añade las letras del español que no trae (á, ñ, ¿...): es una versión modificada, que la OFL permite (sigue siendo OFL). Los juegos que la usan la nombran en sus créditos (`tools/new-game.py` lo pone en `game.json`) |
| Logo de Usagi (`docs/mapachil/img/usagi-logo.png`, `usagi-conejo.png`) | repositorio de Usagi (`website/card-logo.png`, `assets/icon.png`) | dominio público (UNLICENSE). El autor ofrece el logo "para lo que necesites". |
| Baldosas y decorados propios (`games/*/assets/tiles/`) | dibujados por código con `tools/gen-tiles.py` | propios, CC0 |
| Fuente monogram (`fonts/monogram.ttf`, `fonts/usagi-monogram.png`; también va dentro del motor) | [datagoblin](https://datagoblin.itch.io/monogram), vía el repositorio de Usagi | CC0 |
| Fuente Silver (`fonts/silver.ttf` y lo que se hornea con ella) | [Poppy Works](https://poppyworks.itch.io/silver), vía el repositorio de Usagi | **CC BY 4.0: hay que reconocer la autoría** (créditos del juego o su documentación) |
| Efectos de sonido (`games/*/assets/sfx/*.json` y `src/sfx/*.wav`) | sintetizados por código con `tools/gen-sfx.py` / `tools/sfx-editor.py` | propios, CC0 |
| Pistas de música de demostración (`games/*/assets/music/*.wav` y su copia en `src/music/`) | generadas por código con `tools/gen-music.py` | propias, CC0 |
| Explorador, el personaje de ejemplo de la vista desde arriba (`games/game_poc/assets/explorer/`, y en los juegos que crea `tools/new-game.py`) | dibujado por código con `tools/gen-tiles.py` | propio, CC0 |
| Naves y fondo del matamarcianos (`games/shmup/assets/ships/`, `games/shmup/assets/tiles/`) | dibujados por código con `tools/gen-ships.py` | propios, CC0 |
| Retratos e ilustración propios de las cinemáticas (`games/*/assets/images/`: conejo, Rey Esqueleto, atardecer) | dibujados por código con `tools/gen-tiles.py` | propios, CC0 |
| Conejo de ejemplo (`docs/mapachil/ejemplos/`) | dibujado por código con `docs/mapachil/ejemplos/conejo.py` | propio, CC0 |
| Juegos nuevos (`tools/new-game.py`): personajes, baldosas, sonidos y música | los generadores de esta tabla | propios, CC0: un juego hecho con `new-game.py` se puede publicar entero |

## Música (módulos de tracker)

- **Originales** en `games/<juego>/assets/music/` y `.ogg` generados en `src/music/` (ver `docs/tecnica/plan.md`, "Música con trackers").
- **Módulos propios:** se suben, originales y `.ogg`.
- **Módulos de terceros** (The Mod Archive y otros): **cada módulo tiene su licencia**; muchos no permiten redistribuirlos. Antes de usar uno, se apunta aquí (título, autor, origen y licencia):
  - si no permite redistribuir, el original y su `.ogg` van a `.gitignore` (añadiendo sus rutas a la tabla de arriba) y cada uno los descarga;
  - si es CC0 o con atribución, se suben, con la atribución en los créditos del juego.

| Módulo | Autor | Origen | Licencia | ¿Se sube? |
|---|---|---|---|---|
| (ninguno todavía) | | | | |

## Recursos nuevos

Antes de añadir cualquier pack de imágenes, música o sonido:
1. **Leer su licencia** y apuntarlo en este documento.
2. **Si no permite redistribuir**, tratarlo como los de picopico256: en `games/<juego>/assets/licensed/<autor>/` (no se sube), y lo que se genera con él, también fuera del repo.
3. **Si permite subirlo** (CC0, CC BY, OFL...), en `games/<juego>/assets/thirdparty/<autor>/`, **con su archivo de licencia dentro**, y una fila en "Recursos que sí se pueden subir". Si pide atribución, también en los créditos del juego (`data/game.json`, `info.credits`).
