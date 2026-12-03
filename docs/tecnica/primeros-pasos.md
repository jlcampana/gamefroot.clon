# Primeros pasos: de un ordenador vacío a hacer un juego

Todo lo que hay que hacer en un ordenador **sin nada instalado** para empezar a trabajar en un videojuego de usagi-core, en orden. Vale para Linux (Fedora, Ubuntu/Debian) y macOS; Windows está sin probar ([hoja de ruta](hoja-de-ruta.md), punto 16). Qué instala cada script, con todas sus opciones y Usagi con parches: [instalacion.md](instalacion.md).

```mermaid
flowchart TD
    A([Ordenador sin nada]) --> B["Instalar git<br/><code>sudo dnf install git</code> / <code>sudo apt install git</code>"]
    B --> C["Clonar el proyecto (es privado: con permiso)<br/><code>gh auth login</code> y <code>gh repo clone jlcampana/usagi-core</code><br/>o <code>git clone git@github.com:jlcampana/usagi-core.git</code>"]
    C --> D["<code>cd usagi-core</code>"]
    D --> E["<b>El motor</b><br/><code>scripts/install-usagi.sh</code><br/>descarga Usagi a <code>bin/usagi</code> (necesita curl y tar)"]
    E --> F["<b>Las herramientas</b><br/><code>scripts/install-deps.sh</code><br/>Python 3, Pillow, Tkinter y ffmpeg (pide sudo)"]
    F --> G{"¿Qué juego?"}

    G -->|uno nuevo| H["<code>tools/new-game.py</code><br/>(o el botón <i>Nuevo juego…</i> del lanzador)<br/>crea <code>games/&lt;juego&gt;/</code> ya empaquetado"]
    G -->|shmup o kiko| I["<code>tools/pack-sprites.py --game &lt;juego&gt;</code><br/><code>sprites.png</code> no está en git: hay que crearlo"]
    G -->|game_poc| J["Copiar los packs de picopico256 a<br/><code>games/game_poc/assets/licensed/picopico/</code><br/>(no están en git: games/game_poc/assets.md)"]
    J --> I

    H --> K
    I --> K["<b>Jugar</b><br/><code>tools/dev.sh &lt;juego&gt;</code><br/>o <code>tools/launcher.py</code> (todo con botones)"]
    K --> L["<b>Hacer el juego</b>: los editores<br/><code>tools/level-editor.py --game &lt;juego&gt;</code>, personajes,<br/>animaciones, mundos, cinemáticas, sonidos"]
    L -->|"guardar: el juego abierto se actualiza solo"| K
    L --> M["<b>Antes de subir cambios</b><br/><code>tests/run.sh</code>"]
    M --> N["<b>Compartirlo</b><br/><code>tools/export.py</code><br/>Linux, Steam Deck, web, Android..."]

    F -.-> P["<i>Opcional</i>: Lua y pruebas, VS Code, podman,<br/>herramientas compiladas, Usagi con parches<br/>(la tabla de abajo)"]
    M -.->|"necesita Lua 5.5"| P
```

## Paso a paso

### 1. git y el proyecto

```sh
sudo dnf install git            # Fedora (en Ubuntu/Debian: sudo apt install git; en macOS viene con Xcode)
```

El repositorio es **privado**: hace falta una cuenta de GitHub con acceso. Con la herramienta `gh`:

```sh
sudo dnf install gh             # o: sudo apt install gh / brew install gh
gh auth login                   # una vez: entra con tu cuenta
gh repo clone jlcampana/usagi-core
cd usagi-core
```

(O con una clave SSH dada de alta en GitHub: `git clone git@github.com:jlcampana/usagi-core.git`.)

### 2. El motor: `scripts/install-usagi.sh`

Descarga la versión de Usagi de `.usagi-version`, comprueba su sha256 y la deja en `bin/usagi`. Solo necesita `curl` y `tar`; si faltan, el script dice cómo instalarlos. El motor lleva Lua dentro: para jugar no hace falta nada más.

### 3. Las herramientas: `scripts/install-deps.sh`

Las herramientas (editores, empaquetador, exportador...) son programas de Python. El script instala Python 3, **Pillow** (imágenes), **Tkinter** (ventanas) y **ffmpeg** con libopenmpt (la música de tracker), con el gestor de paquetes del sistema; pide `sudo`.

```sh
scripts/install-deps.sh           # todo
scripts/install-deps.sh --check   # solo mira qué falta
```

### 4. El juego

- **Uno nuevo:** `tools/new-game.py`. Pregunta el nombre, la vista, el tamaño de pantalla y los jugadores, y deja el juego listo y empaquetado. La guía para niños, [Tu primer videojuego](../mapachil/primer-videojuego.md), sigue desde aquí.
- **Uno de los que hay** (`shmup`, `kiko`): `tools/pack-sprites.py --game <juego>`. La hoja de sprites (`src/sprites.png`) no está en git (ver [licencias](licencias-de-assets.md)), así que hay que crearla después de clonar.
- **`game_poc`:** primero, copia los packs de picopico256 a `games/game_poc/assets/licensed/picopico/`; no están en git porque su licencia no lo permite ([games/game_poc/assets.md](../../games/game_poc/assets.md)). Después, `tools/pack-sprites.py --game game_poc`. Sin los packs también funciona: los personajes salen como cajas de colores.

### 5. Jugar y hacer el juego

```sh
tools/dev.sh <juego>              # jugar con recarga en vivo (sin juego: pregunta con un menú)
tools/launcher.py                 # o todo con botones: jugar, editores, exportar...
```

Con el juego abierto, cambia algo en un editor y guarda: el juego se actualiza solo. Los editores están en [herramientas.md](herramientas.md).

### 6. Antes de subir cambios: `tests/run.sh`

Necesita Lua 5.5 (`scripts/install-lua.sh`). `tests/run.sh --all` hace además las pruebas en contenedor (editores, el bot jugando, exportaciones...), que necesitan **podman** (`sudo dnf install podman` / `sudo apt install podman`). En GitHub se ejecutan solas en cada PR.

### 7. Compartirlo: `tools/export.py`

Para jugarlo en otro aparato (Linux, Steam Deck, navegador, consola Android...): [exportar.md](exportar.md).

### Opcional

| Script | Para qué |
|---|---|
| `scripts/install-lua.sh` | Lua 5.5 y lua-language-server: las pruebas de Lua y revisar los tipos (`lua-language-server --check .`) |
| `scripts/install-vscode-extensions.sh` | las extensiones de VS Code del proyecto |
| podman | las pruebas en contenedor y el APK de Android |
| `scripts/build-tools.sh` | las herramientas compiladas en `bin/tools/` (un solo ejecutable con Python dentro), para un ordenador sin Python; con doble clic en `bin/tools/usagi-tools`, el lanzador |
| `scripts/build-usagi-patched.sh` | Usagi compilado con nuestros parches (necesita Rust); ver [herramientas.md](herramientas.md), "Usagi con parches" |
| `scripts/docs-html.py --open` | esta documentación en el navegador, con los enlaces funcionando |
