# Windows: lo que haría falta

El punto 16 de la [hoja de ruta](hoja-de-ruta.md). **No está hecho:** no hay ningún PC con Windows para probarlo y tiene prioridad muy baja. Esta página apunta lo que hay, lo que faltaría y cómo se podría probar, para cuando toque.

## 1. Lo que ya hay

| Qué | Dónde | Estado |
|---|---|---|
| Exportar un juego para Windows | `tools/export.py <juego> windows` (plantilla oficial de Usagi, `windows-x86_64.zip`) | se genera, **sin probar** |
| Compilar las herramientas | `scripts/build-tools.ps1` (PyInstaller, como `build-tools.sh`) | escrito, **sin probar** |
| Las herramientas en Python | `tools/*.py` (Tkinter, Pillow) | deberían funcionar: no usan nada de Linux, salvo lo de la sección 2 |
| El juego (Lua) | `core/`, `games/` | igual en todas partes: lo ejecuta Usagi |

## 2. Lo que faltaría

### Para jugar (exportar)

1. **Probar el zip** en un Windows de verdad:
   - que arranque `<juego>.exe`;
   - que funcionen el teclado y un mando (XInput);
   - que se guarde la partida (Usagi la guarda en la carpeta de datos del usuario, según el `game_id`);
   - que funcione la pantalla completa.
2. **SmartScreen.** Un `.exe` sin firmar sale con el aviso "Windows protegió su PC". Para repartirlo entre amigos basta con "Más información → Ejecutar de todas formas"; para publicarlo, habría que firmarlo (certificado de firma de código, de pago).
3. **Iluminación (shader).** Usa GLSL 330; en Windows lo ejecuta el driver OpenGL de la tarjeta. Habría que mirar que compile en Intel, AMD y NVIDIA.

### Para hacer juegos en Windows (las herramientas)

1. **Los scripts de instalación son de bash** (`scripts/install-usagi.sh`, `install-lua.sh`, `install-deps.sh`, `lib/system.sh`). Haría falta su versión en PowerShell:
   - bajar la versión de Usagi de Windows (`.usagi-version`, comprobando el sha256) a `bin\usagi.exe`;
   - Python 3 con Tkinter (el instalador de python.org ya lo trae) y Pillow (`py -m pip install pillow`);
   - Lua 5.5 y lua-language-server, solo para las pruebas y el LSP.
2. **Las herramientas que son de bash**: `tools/dev.sh` (sincroniza `core/` y arranca el juego) y `tools/sync-core.sh`. Lo más sencillo sería pasarlas a Python, porque así sirven igual en todas partes. `tools/export.py` ya hace la sincronización a su manera.
3. **Usagi con parches** (`scripts/build-usagi-patched.sh`): compila Usagi con Rust. En Windows haría falta Rust con MSVC. O se usa el oficial, sin los parches; para exportar ya se usa el oficial.
4. **Rutas y llamadas a otros programas.** Repasar en `tools/` lo que llama a `bin/usagi` (en Windows es `bin\usagi.exe`) y lo que da por hecho un sistema tipo Unix:
   - los `#!` del principio de los scripts no sirven en Windows: se ejecutan con `py tools\level-editor.py`;
   - el lanzador (`tools/launcher.py`) abre cada herramienta como un programa aparte: comprobar que encuentra Python.
5. **Saltos de línea.** Un `.gitattributes` con `*.sh text eol=lf` evitaría que git, en Windows, convierta los saltos de línea y rompa los scripts de bash, si alguien los usa con Git Bash o WSL.

### Lo que no funcionaría en Windows tal cual

- **Las pruebas en contenedores** (`tests/run.sh --gui`, `--game`, `--export`, `--tools`, `--new-game`) y el **APK de Android** usan podman con imágenes de Linux. En Windows harían falta WSL2 y Docker o podman. Con WSL2 ya es un Linux, y todo funciona como aquí.
- `tests/run.sh` es bash; sus partes de Lua y Python sí funcionarían con un `tests\run.ps1`.

## 3. Cómo probarlo sin un PC con Windows

**GitHub Actions tiene máquinas Windows** (`runs-on: windows-latest`). Un trabajo nuevo en `.github/workflows/tests.yml` podría:
1. instalar Python y Pillow;
2. ejecutar `scripts/build-tools.ps1` y comprobar que sale `usagi-tools.exe` y que `usagi-tools.exe --help` funciona;
3. bajar Usagi para Windows, exportar `shmup` y `kiko` (`--target windows`) y arrancar el `.exe` unos segundos, para ver que no se cierra con un error. Esas máquinas no tienen tarjeta gráfica: puede hacer falta Mesa (`opengl32.dll` por software, de mesa-dist-win), como hacen las pruebas de Linux.

Eso probaría que se compila y arranca. Lo que no prueba son los mandos, el sonido ni el rendimiento: eso solo se ve con un Windows de verdad (o, para jugar, con la versión web, que ya funciona en cualquier navegador de Windows).

## 4. Mientras tanto

Para jugar en Windows, la **versión web** (`tools/export.py <juego> web`) funciona en cualquier navegador. Y para hacer juegos en un PC con Windows, lo más rápido es **WSL2** (Ubuntu dentro de Windows): con WSLg, las herramientas con ventanas (Tkinter) y el juego se ven en el escritorio de Windows, y todo funciona como en Linux.
