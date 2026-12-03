# Instalación: el motor, las dependencias y Usagi con parches

Qué hay que instalar para trabajar en usagi-core, qué hace cada script de instalación y dónde deja las cosas, y cómo se compila Usagi con nuestros parches. Para el orden de los pasos en un ordenador nuevo, con un diagrama, mira [Primeros pasos](primeros-pasos.md).

Todos los scripts funcionan en **Fedora, Ubuntu/Debian y macOS** (Windows está sin probar). Se ejecutan desde la raíz del proyecto. Los que instalan paquetes del sistema piden `sudo`.

## Resumen

| Script | Qué instala | Dónde | ¿Hace falta? |
|---|---|---|---|
| `scripts/install-usagi.sh` | el motor Usagi **oficial** | `bin/usagi` | **sí** |
| `scripts/install-deps.sh` | Python 3, Pillow, Tkinter y ffmpeg | el sistema | **sí**, para las herramientas |
| `scripts/install-lua.sh` | Lua 5.5 y lua-language-server | `~/.local` | para las pruebas y revisar el código |
| `scripts/install-vscode-extensions.sh` | las extensiones de VS Code del proyecto | VS Code | si usas VS Code |
| `scripts/build-usagi-patched.sh` | Usagi **compilado con nuestros parches** (en lugar del oficial) | `bin/usagi` | solo si quieres sus mejoras |
| `scripts/build-tools.sh` | las herramientas compiladas, sin Python | `bin/tools/` | para un ordenador sin Python |
| podman | contenedores | el sistema | para las pruebas en contenedor y el APK |

`bin/` está en `.gitignore`: cada ordenador instala su propio motor.

## 1. El motor: `scripts/install-usagi.sh`

```sh
scripts/install-usagi.sh                 # la versión de .usagi-version, en bin/usagi
scripts/install-usagi.sh 1.3.3           # una versión concreta
scripts/install-usagi.sh latest          # la última publicada
scripts/install-usagi.sh --user [versión]  # en ~/.local/bin en vez de en el proyecto
```

- **Lo que hace:** descarga la release de Usagi de GitHub (`brettchalupa/usagi`), comprueba su **sha256**, la descomprime y deja el ejecutable en `bin/usagi`.
- **Siempre es el Usagi oficial, sin parches.** Si antes había uno parcheado, lo sustituye: así se vuelve al oficial.
- **Por qué en el proyecto y no en el sistema:** cada juego queda ligado a la versión del motor con la que se hizo ([receta del libro](usagi/book/recipes/user-install-vs-project-executable.md)). Usa siempre `./bin/usagi`, nunca un `usagi` global.
- **Necesita** `curl` y `tar`; si faltan, los instala.
- **Cambiar de versión:**
  1. edita `.usagi-version` y vuelve a ejecutar el script;
  2. después, `./bin/usagi refresh games/<juego>/src` en cada juego, que pone al día los stubs del LSP (`meta/usagi.lua`) y `USAGI.md`;
  3. si usas Usagi con parches, hay que portarlos (sección 5).

Usagi lleva Lua dentro: para **jugar**, no hace falta nada más.

## 2. Las herramientas: `scripts/install-deps.sh`

```sh
scripts/install-deps.sh                  # lo que necesitan todas las herramientas
scripts/install-deps.sh level-editor     # solo lo de una (o varias)
scripts/install-deps.sh --check          # solo comprueba, no instala nada
```

Las herramientas de `tools/` son programas de Python. Lo que instala, con el gestor de paquetes del sistema (`dnf`, `apt-get` o `brew`):

| Dependencia | Para qué | La necesitan |
|---|---|---|
| Python 3 | ejecutar las herramientas | todas |
| **Pillow** | leer y escribir imágenes | todas las que tocan dibujos |
| **Tkinter** y Pillow-Tk | las ventanas de los editores | los editores y el lanzador |
| **ffmpeg** con libopenmpt | convertir la música de tracker (`.mod`, `.xm`...) a `.ogg` | `pack-music` (y `export`, que la usa) |

En Fedora sin RPM Fusion, ffmpeg es `ffmpeg-free`, que trae libopenmpt. Los nombres de los paquetes cambian de un sistema a otro: en Debian, Pillow es `python3-pil` y en Fedora, `python3-pillow`. El script ya lo sabe.

**Sin Python:** `scripts/build-tools.sh` compila todas las herramientas en un solo ejecutable con Python dentro (`bin/tools/usagi-tools`). Con doble clic se abre el lanzador gráfico. Ver [herramientas.md](herramientas.md), "Herramientas compiladas".

## 3. Para programar: Lua y VS Code

```sh
scripts/install-lua.sh                   # Lua 5.5.0 y lua-language-server en ~/.local
scripts/install-lua.sh --prefix DIR      # en DIR/bin, DIR/share...
scripts/install-lua.sh --only-lua        # solo el intérprete
scripts/install-lua.sh --only-lsp        # solo lua-language-server
scripts/install-vscode-extensions.sh     # las extensiones de .vscode/extensions.json
```

- **Lua 5.5.0**, compilado desde lua.org: la misma versión que lleva el motor (`lua-src 550.0.0`). Hace falta para `tests/run.sh`, que ejecuta las pruebas de `core/` con `lua` fuera del motor. Necesita `gcc` y `make`; si faltan, los instala.
- **lua-language-server** (LuaLS): el LSP, para revisar los tipos con los stubs de Usagi (`meta/usagi.lua`, `.luarc.json`). Desde la terminal: `lua-language-server --check .`.
- **Las extensiones de VS Code:**
  - `sumneko.lua`, el LSP, que trae su propio servidor;
  - `slevesque.shader`, para el GLSL de `shaders/*.fs`;
  - `usernamehw.errorlens`.

Comprueba que `~/.local/bin` está en tu `PATH`.

## 4. Contenedores: podman

```sh
sudo dnf install podman          # o: sudo apt install podman
```

Hace falta para:
- **las pruebas en contenedor**: `tests/run.sh --gui`, `--game`, `--tools`, `--export`, `--new-game` y `--all`. Usan una pantalla virtual, así que no abren ventanas;
- **compilar el APK de Android**: `tools/export.py <juego> android`;
- **compilar Usagi con parches**: sección 5.

No hace falta configurar nada: cada script crea sus imágenes la primera vez (tarda unos minutos) y después las reutiliza.

## 5. Usagi con parches: `scripts/build-usagi-patched.sh`

Usagi es de dominio público, así que podemos compilar nuestra propia versión con mejoras. Los parches están en `patches/usagi/v<versión>/*.patch`:

| Parche | Qué hace |
|---|---|
| `0001-tracker-modules-xm-mod` | acepta música `.xm` y `.mod` (añade las extensiones a `MUSIC_EXTS` en `src/vfs.rs`). Raylib ya trae los decodificadores (`jar_xm`, `jar_mod`). Propuesta al autor: [usagi-tracker-modules.md](usagi/propuestas/usagi-tracker-modules.md). |
| `0002-input-per-gamepad` | **un jugador por mando**: `input.held/pressed/released(acción, mando)` con un número de mando opcional e `input.gamepads()` (los mandos conectados). Sin número de mando, todo funciona como siempre. Lo usa `core/kit/game/controls.lua` (fuentes `"pad:N"`, ver [varios-jugadores.md](varios-jugadores.md)). Propuesta: [usagi-input-per-gamepad.md](usagi/propuestas/usagi-input-per-gamepad.md). |

```sh
scripts/build-usagi-patched.sh       # compila la versión de .usagi-version con los parches -> bin/usagi
scripts/build-usagi-patched.sh 1.3.3 # una versión concreta
cat bin/usagi.patches                # qué parches lleva el bin/usagi instalado
scripts/install-usagi.sh             # vuelve al Usagi oficial
```

**Cómo funciona:**
1. Descarga el código de la versión exacta (la etiqueta `v<versión>` de GitHub).
2. Aplica los parches con `git apply`.
3. Compila con `cargo build --release --locked` **dentro de un contenedor**: la imagen `usagi-rust-build`, con Fedora, Rust y las librerías de X11, ALSA y Wayland. No hay que instalar Rust en el sistema. La caché de crates va en el volumen `usagi-cargo-cache`; la primera compilación tarda unos minutos.
4. Deja el binario en `bin/usagi` y la lista de parches en `bin/usagi.patches`.

**El juego funciona con los dos.** El código del core comprueba si el parche está y si no, hace otra cosa:
- `core/kit/game/controls.lua` usa `input.gamepads` solo si existe;
- la música en `.ogg` suena en los dos.

**Limitaciones:**
- **Exportar:** `tools/export.py` usa **siempre** las plantillas **oficiales** de Usagi, para todos los destinos (también Linux), así que los juegos exportados **no llevan los parches**:
  - la música va convertida a `.ogg` (`tools/pack-music.py`, que `export.py` ejecuta antes);
  - los mandos no se distinguen: para varios jugadores, el teclado repartido.

  Usa las oficiales porque el binario parcheado se compila con la glibc del contenedor (Fedora 44, glibc 2.43) y no arrancaría en la Steam Deck ni en sistemas más viejos ([exportar.md](exportar.md)).
- **Otra distribución:** por lo mismo, en un Linux con una glibc más vieja que la de Fedora 44, el `bin/usagi` parcheado puede no arrancar. Usa el oficial.
- **Nueva versión de Usagi:** al cambiar `.usagi-version`, hay que crear `patches/usagi/v<nueva>/`. Normalmente basta con copiar los parches y comprobar que `git apply` los acepta; si el código ha cambiado, se rehace el parche. Si el autor acepta una propuesta, ese parche sobra.

**Comprobado:** con el binario parcheado, un `.mod` carga ("FILEIO: Music data loaded successfully" con `USAGI_RAYLIB_VERBOSE=1`) y suena. Con el oficial, se ignora en silencio.

## 6. Cómo están hechos y cómo se prueban

Los detalles por dentro (`scripts/lib/system.sh`, la trampa de `/etc/os-release`, cómo probarlos en contenedores limpios, cómo añadir una dependencia) están en [herramientas.md](herramientas.md), sección 2.
