# Música con trackers en Linux: programas y webs

Guía práctica para **escuchar y hacer** música de tracker en Fedora y Ubuntu, y para encontrar módulos (`.mod`, `.xm`, `.s3m`, `.it`) con los que probar. La versión para niños está en [docs/mapachil/musica.md](../mapachil/musica.md). Para meter la música en el juego, ve a `docs/tecnica/herramientas.md`, 3b ("Usagi con parches") y 3c (`tools/pack-music.py`).

> **Licencias:** descargar un módulo para escucharlo o estudiarlo está bien, pero **meterlo en el juego** es otra cosa. Lee el fichero de licencias de assets ([docs/tecnica/licencias-de-assets.md](licencias-de-assets.md)) antes de copiar uno a `games/<juego>/assets/music/`.

## 1. Qué es un tracker (en dos minutos)

Un **módulo** no es audio grabado, como un `.mp3`. Es una **partitura con sus instrumentos dentro**:

- **Samples:** sonidos cortos (un golpe de batería, una nota de piano de medio segundo...).
- **Patrones:** tablas que se leen **de arriba abajo**, como una hoja de cálculo que avanza sola.
  - **Columnas = canales:** cada canal toca un sonido a la vez. Un `.mod` clásico de Amiga tiene 4; un `.xm` puede tener hasta 32.
  - **Filas:** cada fila es un instante. En cada casilla puede haber una nota (`C-4`, que es Do de la octava 4), el número del instrumento, el volumen y un **efecto** (vibrato, deslizar el tono, cambiar la velocidad...).
- **Orden (*order list*):** la lista de patrones que forman la canción, por ejemplo `00 01 01 02 03 01`. Para repetir el estribillo se repite el número, sin copiar nada.

Por eso un módulo pesa poco: una canción de 3 minutos puede ocupar 50 KB. Es el formato de la música de los juegos de Amiga y de PC de los 90 y de la *demoscene*.

| Extensión | Programa original | Época | Notas |
|---|---|---|---|
| `.mod` | ProTracker (Amiga) | 1987- | 4 canales, samples de 8 bits. El más simple: ideal para empezar. |
| `.s3m` | Scream Tracker 3 (PC) | 1994- | Hasta 32 canales. |
| `.xm` | FastTracker 2 (PC) | 1994- | Instrumentos con envolventes. **El que mejor encaja con Usagi** (parche `.xm`/`.mod`). |
| `.it` | Impulse Tracker (PC) | 1995- | Muy potente (NNA, filtros). Se convierte a `.ogg`. |

**Para nuestro juego:** `.xm` o `.mod` si usamos el Usagi parcheado; cualquier formato si lo convertimos a `.ogg` con `tools/pack-music.py`.

## 2. Programas: resumen

| Programa | Para qué | Fedora | Ubuntu 24.04 | Guarda en |
|---|---|---|---|---|
| **MilkyTracker** | **editar** (clon de FastTracker 2) — *el recomendado* | `dnf` | `apt` | `.xm`, `.mod` |
| **Schism Tracker** | editar (clon de Impulse Tracker) | `dnf` | binario de GitHub | `.it`, `.s3m`, `.mod`, `.xm`... |
| **Furnace** | editar *chiptune* (sonidos de consola: NES, Game Boy, Mega Drive...) | `dnf` | Flatpak (en Ubuntu 26.04, `apt`) | `.fur`; exporta a `.wav` |
| **OpenMPT** | editar; el más completo, pero es de Windows | Wine | Wine | todos |
| **openmpt123** | escuchar en la terminal (motor de OpenMPT, el más fiel) | `dnf` | `apt` | — |
| **xmp** | escuchar en la terminal | `dnf` | `apt` | — |
| **Audacious** | escuchar con ventana y listas de reproducción | `dnf` | `apt` | — |

Comprobado en `fedora:44` y `ubuntu:24.04` (octubre de 2026). En Fedora no hace falta RPM Fusion para ninguno de estos.

## 3. Instalar

### Fedora

```sh
# Todo de una vez: escuchar + editar
sudo dnf install milkytracker schismtracker furnace openmpt123 xmp audacious audacious-plugins
```

`audacious-plugins` incluye `openmpt.so` y `modplug.so`, los complementos que permiten a Audacious leer módulos.

### Ubuntu / Debian

```sh
sudo apt install milkytracker openmpt123 xmp audacious audacious-plugins
```

**Furnace** (en Ubuntu 24.04 no está en `apt`; en 26.04 sí, `sudo apt install furnace`), con Flatpak:

```sh
sudo apt install flatpak
flatpak remote-add --if-not-exists --user flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user flathub org.tildearrow.furnace
flatpak run org.tildearrow.furnace
```

En Flathub también está `org.milkytracker.MilkyTracker`, más nuevo que el de `apt`.

**Schism Tracker** no está en `apt`. Descarga `schismtracker-<fecha>-linux.zip` de https://github.com/schismtracker/schismtracker/releases (trae el binario `schismtracker` listo):

```sh
mkdir -p ~/.local/opt/schism && cd ~/.local/opt/schism
unzip ~/Descargas/schismtracker-*-linux.zip
ln -sf ~/.local/opt/schism/schismtracker ~/.local/bin/schismtracker
```

### OpenMPT con Wine (opcional, en las dos distros)

OpenMPT (https://openmpt.org) es el tracker más completo, pero solo existe para Windows. Funciona bien con Wine:

```sh
sudo dnf install wine        # Fedora
sudo apt install wine        # Ubuntu
# Descarga el instalador o el .zip "portable" de https://openmpt.org/download
wine ~/Descargas/OpenMPT-*-Setup.exe
```

Solo merece la pena si MilkyTracker se te queda corto. Para empezar, **MilkyTracker**.

## 4. Escuchar

```sh
openmpt123 cancion.xm                    # reproduce; Ctrl+C para salir
openmpt123 --ui *.mod                    # con controles: espacio pausa, m/n siguiente/anterior, q salir
openmpt123 --help-keyboard               # todas las teclas
openmpt123 --info cancion.mod            # duración, canales, patrones, samples... sin reproducir
xmp cancion.mod                          # alternativa; q para salir
audacious cancion.xm                     # con ventana; arrastra una carpeta entera para una lista
```

**Truco:** `openmpt123 --info` dice la **duración** y los **canales**. Un `.mod` de 4 canales y menos de 2 minutos es perfecto para estudiar cómo está hecho.

## 5. Editar con MilkyTracker (el recomendado)

Web y manual: https://milkytracker.org/documentation/. Se abre con `milkytracker` (o desde el menú de aplicaciones).

### La pantalla

```
┌───────────────────────────────────────────────────────────────┐
│ [Orden]  [Velocidad/BPM]  [Load] [Save] [Play Sng] [Stop] ... │  ← arriba: canción y botones
│ [Lista de instrumentos]           [Lista de samples]          │
├───────────────────────────────────────────────────────────────┤
│ Fila │ Canal 1        │ Canal 2        │ Canal 3 │ Canal 4    │  ← el patrón
│  00  │ C-4 01 .. ...  │ ... .. .. ...  │         │            │
│  01  │ ... .. .. ...  │ E-4 02 .. ...  │         │            │
└───────────────────────────────────────────────────────────────┘
```

Cada casilla tiene **nota · instrumento · volumen · efecto**. Por ejemplo, `C-4 01` es un Do de la octava 4 con el instrumento 1. Si el volumen y el efecto se dejan vacíos (`..`), suena con el volumen del instrumento y sin efectos. Los números van en **hexadecimal** (`0`-`9`, `A`-`F`), como en todos los trackers.

### Teclas básicas (modo MilkyTracker, el de por defecto)

| Tecla | Qué hace |
|---|---|
| `Enter` | reproducir la canción desde la posición actual |
| `Ctrl+Enter` | reproducir solo el patrón actual |
| `Esc` | parar |
| `Espacio` | **activar o desactivar el modo edición** (con el modo activado, las teclas escriben notas; con el modo desactivado, solo suenan) |
| `Z S X D C V G B H N J M` | notas de la octava baja, como un piano: la fila de abajo son las teclas blancas y la de encima, las negras |
| `Q 2 W 3 E R 5 T 6 Y 7 U` | notas de la octava alta |
| `F1`…`F8` | elegir la octava base |
| `Supr` | borrar la nota |
| `Ctrl+Z` / `Ctrl+Y` | deshacer / rehacer |
| flechas, `Tab` | moverse por filas y canales |

(Estos atajos salen del manual del paquete, `/usr/share/doc/milkytracker/MilkyTracker.html`. MilkyTracker también tiene un modo FastTracker 2, con `Ctrl derecho` para reproducir; se cambia en *Config*.)

### Primer ejercicio: modificar una canción

1. **Load** → abre un `.mod` descargado (sección 7) o el de prueba: `python3 tests/music/make_test_mod.py prueba.mod`.
2. `Enter` para oírla y `Esc` para pararla.
3. `Espacio` (modo edición), ve a una fila vacía de un canal y pulsa `Q`, `W`, `E`... Has escrito notas.
4. Haz clic en otro instrumento de la lista y escribe más notas: sonarán con ese sonido.
5. **Save** (*Save As* → `.xm` o `.mod`). Guarda una copia con otro nombre, sin pisar el original.

### Primer ejercicio: canción desde cero

1. *New*.
2. **Necesitas samples.** Un módulo nuevo no trae sonidos. En la lista de samples, *Load* → un `.wav` corto (por ejemplo, uno de `games/<juego>/src/sfx/`), o roba instrumentos de otro módulo: abre ese módulo, guarda un instrumento (*Save* en la lista de instrumentos, `.xi`) y cárgalo en el tuyo.
3. Canal 1: bajo (notas largas, octava 2-3). Canal 2: melodía. Canal 3: batería, cada 4 filas.
4. Escribe un patrón de 64 filas y añádelo varias veces a la lista de orden.
5. Guarda como `.xm`.

### Llevarlo al juego

```sh
cp mi-cancion.xm games/game_poc/assets/music/
tools/pack-music.py --game game_poc            # -> src/music/mi-cancion.ogg (Usagi oficial y exportaciones)
tools/pack-music.py --game game_poc --native   # -> src/music/mi-cancion.xm (Usagi parcheado)
```

En Lua: `music.loop("mi-cancion")`. Con `tools/dev.sh`, se recarga sola.

## 6. Schism Tracker y Furnace (breve)

**Schism Tracker** (https://schismtracker.org): clon de Impulse Tracker, en modo texto, con aire de DOS. Todo se maneja con las teclas de función:

| Tecla | Pantalla |
|---|---|
| `F9` | cargar módulo |
| `F10` | guardar módulo |
| `F2` | editor de patrones |
| `F3` | samples |
| `F11` | lista de orden |
| `F5` / `F8` | reproducir / parar |

Muy rápido cuando lo dominas, pero es poco visual para un niño.

**Furnace** (https://tildearrow.org/furnace/, manual en https://tildearrow.org/furnace/doc/): tracker para **chiptune**. En vez de samples, emula los chips de sonido de las consolas (NES, Game Boy, Mega Drive, SNES, Commodore 64...). Su formato propio es `.fur`, que Usagi no lee. Para usarlo en el juego: *File → Export audio* a `.wav`, conviértelo a `.ogg` (o déjalo como `.wav`) y ponlo en `assets/music/`; `pack-music.py` copia los `.wav` y los `.ogg`. También importa `.mod`. Ideal si queremos un sonido "de consola" concreto.

## 7. Webs para descargar módulos

| Web | Qué tiene | Música de los 90 |
|---|---|---|
| **The Mod Archive** — https://modarchive.org | El mayor archivo: más de 100.000 módulos, buscables por artista, título, formato y género, con reproductor en la web y lista de **licencias** de cada módulo (ver abajo). | ✔ muchísima |
| **AMP: Amiga Music Preservation** — https://amp.dascene.net | Todo lo que se compuso en Amiga, ordenado **por compositor**, con biografías. | ✔✔ **el archivo de la música de Amiga de finales de los 80 y de los 90** |
| **Modland** — https://ftp.modland.com/pub/modules/ | Archivo enorme en forma de carpetas: `formato/compositor/canción`. Ideal para bajar todo lo de un autor de golpe. Ej.: `Protracker/`, `Fasttracker 2/`, `Impulsetracker/`. | ✔✔ |
| **Scene.org** — https://files.scene.org/browse/parties/ | Archivo oficial de la *demoscene*: las **competiciones de música de las *demoparties***, por año (`1995/assembly95/`, etc.). | ✔✔ las *parties* de los 90 tal cual |
| **Exotica** — https://www.exotica.org.uk | Música de **juegos de Amiga** (Turrican, Lotus, Shadow of the Beast...). Muchos usan formatos raros: escúchalos con `openmpt123`, Audacious o UADE. | ✔ juegos de los 90 |
| **Nectarine Demoscene Radio** — https://scenemusic.net | **Radio por internet** de música de la *demoscene*. No descarga, pero es ideal para descubrir autores. | ✔ |
| **Battle of the Bits** — https://battleofthebits.com | Competiciones actuales de chiptune y tracker; se descargan los originales (`.xm`, `.it`, `.fur`...). | moderna, con estilo retro |
| **OpenGameArt** — https://opengameart.org | Recursos **para juegos** con licencias libres (CC0, CC-BY...). Hay módulos (busca `xm`, `mod`, `tracker`). | algo |

### Por dónde empezar con la música de los 90

- **The Mod Archive**: en la búsqueda (por artista), prueba compositores de la *scene* de los 90: **Purple Motion** y **Skaven** (Future Crew), **Jester**, **Lizardking**, **Jogeir Liljedahl**, **4mat**. Un clásico absoluto: busca `space_debris` (Captain, 1991).
- **AMP**: busca los mismos nombres o navega por compositores. Cada uno tiene su lista de módulos con fechas.
- **Scene.org**: `parties/1993/` … `parties/1999/` y, dentro, las carpetas de música (`music`, `msdos_music`, `amiga_music`... según la party) de *Assembly*, *The Party*, *The Gathering*...

### Licencias en The Mod Archive

Cada módulo de The Mod Archive tiene una ficha con su **licencia**. Muchos son "todos los derechos reservados"; otros tienen licencias Creative Commons o de dominio público. Hay un buscador por licencia (https://modarchive.org/index.php?request=search_licenses). **Para escuchar y aprender, cualquiera vale; para el juego, mira la licencia y sigue el fichero de licencias de assets** ([docs/tecnica/licencias-de-assets.md](licencias-de-assets.md)).

### Con niños

Los archivos son enormes y sin filtrar: algún título o comentario puede no ser apropiado. Mejor elegir juntos, empezando por los nombres de arriba o por los *charts* de The Mod Archive (https://modarchive.org/index.php?request=view_top_favourites).
