# Exportar un juego (`tools/export.py`)

Mientras haces el juego, lo juegas con `tools/dev.sh`: Usagi lee los archivos de `games/<juego>/src/` y los recarga al guardar. Para jugarlo **en otro aparato** (la Steam Deck, el navegador, la consola, el ordenador de un amigo), hay que **exportarlo**: meter todo el juego en un paquete que funcione solo, sin el repositorio ni las herramientas.

```sh
tools/export.py                        # menú: elige el juego y los destinos
tools/export.py shmup linux            # export/shmup/shmup-linux.zip
tools/export.py shmup steamdeck web    # varios a la vez
tools/export.py shmup all              # todos
tools/export.py shmup web --serve      # y la sirve en la red de casa (consola, móvil...)
```

Los paquetes quedan en `export/<juego>/` (en `.gitignore`).

## 1. Destinos

| Destino | Qué sale | Dónde se juega | Probado |
|---|---|---|---|
| `linux` | `<juego>-linux.zip`: un ejecutable | cualquier PC con Linux x86_64 (glibc 2.34 o más nueva: Ubuntu 22.04, Fedora 35, Debian 12...) | sí, en un contenedor limpio de Ubuntu 22.04 |
| `steamdeck` | el mismo de `linux` (con las instrucciones de Steam al terminar) | Steam Deck | el ejecutable sí (SteamOS es Linux con glibc más nueva); falta probarlo en la Deck |
| `web` | `<juego>-web.zip`: `index.html`, `usagi.js`, `usagi.wasm`, `game.usagi` | un navegador; servido desde una web (itch.io, GitHub Pages) o con `--serve` | carga en Chrome |
| `linux-aarch64` | `<juego>-linux-aarch64.zip` | Linux ARM: Raspberry Pi, consolas portátiles con Linux (ROCKNIX, Knulli, muOS...) | no (no hay ninguno a mano) |
| `windows` | `<juego>-windows.zip` | Windows x86_64 | no (no hay PC con Windows; lo que faltaría: [windows.md](windows.md)) |
| `macos` | `<juego>-macos.zip` | Mac con procesador Apple (M1 o más nuevo) | no |
| `android` | `<juego>-android.apk` | consolas RG con Android, móviles y tablets (Android 7 o más nuevo) | sí, en la RG 55G1 (Android 14): arranca, se ve y los botones funcionan |
| `bundle` | `<juego>.usagi` | cualquier ordenador con Usagi instalado: `usagi run juego.usagi` | sí |

**Android** (las consolas RG, móviles): `android`, un APK con la versión web dentro. Ver la sección 4b.

## 2. Qué hace, paso a paso

1. **Prepara el juego** (salvo con `--no-prepare`):
   - copia `core/` dentro del juego (`tools/sync-core.sh`), porque `usagi export` solo mete lo que hay en `src/`;
   - hornea las letras (`tools/fonts.py`);
   - empaqueta sprites, elementos e imágenes en `sprites.png` (`tools/pack-sprites.py`);
   - convierte la música a `.ogg` (`tools/pack-music.py`). Las plantillas oficiales no saben leer módulos de tracker (`.xm`, `.mod`): eso solo lo hace nuestro Usagi con parches.
2. **Exporta** cada destino con `bin/usagi export <src> --target <destino> --template-path <plantilla>`.
3. **Avisa** si el juego lleva dibujos que no se pueden publicar (sección 5).

### Las plantillas oficiales

`usagi export` no compila nada: **"fusiona"** el juego con un ejecutable de Usagi ya hecho para cada sistema (la *plantilla*). Pega el `.usagi` del juego al final del ejecutable, y al arrancar, el ejecutable se busca a sí mismo el juego pegado.

Para Linux, si no se le dice otra cosa, Usagi usa como plantilla **el propio `bin/usagi`**. Si es el que compilamos con parches (`scripts/build-usagi-patched.sh`), está hecho en Fedora 44 y pide **glibc 2.43**. glibc es la librería básica de C de Linux: un programa compilado con una glibc nueva no arranca en un sistema con una más vieja. La Steam Deck y Ubuntu 22.04 la tienen más vieja, así que no arrancaría ahí.

Por eso `export.py` usa **siempre las plantillas oficiales** de la versión de `.usagi-version`:
- las descarga de las releases de GitHub;
- comprueba su sha256, igual que `scripts/install-usagi.sh`;
- las guarda en `~/.cache/usagi-core/templates/<versión>/`, para no volver a descargarlas.

La oficial de Linux pide glibc 2.34 como mucho. Para la web no hace falta: Usagi descarga la suya.

Consecuencia: el juego exportado **no lleva nuestros parches**. La música va en `.ogg` y los mandos se leen todos juntos: el modo de varios jugadores con un mando cada uno no funciona. Ver [varios-jugadores.md](varios-jugadores.md).

## 3. Steam Deck

1. Exporta: `tools/export.py <juego> steamdeck`.
2. Pasa `export/<juego>/<juego>-steamdeck.zip` a la Deck: con un pendrive, con `scp`, o con un programa como KDE Connect o Warpinator.
3. En la Deck, ve al **modo escritorio**: botón Steam → Apagar → Cambiar a escritorio.
4. Descomprime el zip, por ejemplo en `~/Juegos/<juego>/`. Dentro está el ejecutable, `usagi-<juego>`.
5. Abre Steam (en el escritorio) → **Añadir un juego** → **Añadir un juego que no es de Steam** → **Explorar...** → elige el ejecutable.
6. Vuelve al **modo juego**. El juego aparece en la biblioteca, en "No de Steam".

**Los mandos.** Usagi usa los botones de la Deck como mando: cruceta o stick izquierdo para moverse; A (o L1) = BTN1, B (o R1) = BTN2, X o Y = BTN3. Si Steam le pone otra configuración, elige la plantilla **"Mando"** (Gamepad) en la configuración del juego.

**La pantalla** de la Deck es de 1280×800 (16:10). Usagi escala el juego para que quepa y deja bandas negras:
- `game_poc` es de 640×360 (16:9): bandas arriba y abajo;
- `shmup` es de 360×640 (vertical): bandas a los lados, salvo que se gire con el menú de pausa (opción de Usagi desde la v1.3.0).

**Las partidas guardadas** van a la carpeta de datos de Usagi del usuario, según el `game_id` de `usagi.conf`. No se pierden al actualizar el juego.

## 4. Web

```sh
tools/export.py <juego> web --serve
```

Descomprime la versión web en `export/<juego>/<juego>-web/` y la sirve. Escribe dos direcciones:
- `http://localhost:8000/`, para este ordenador;
- `http://<ip-del-ordenador>:8000/`, para **otro aparato en la misma wifi**: la consola RG, un móvil, la tele.

Así se prueba la versión web en la consola sin cables ni instalar nada.

¿Por qué no basta con abrir `index.html` con doble clic? El navegador no deja que una página abierta desde un archivo cargue el `.wasm` (el motor compilado para la web). Hace falta un servidor, aunque sea el de `--serve`.

Al abrirla sale un botón **"Click to play"**. Los navegadores no dejan sonar nada hasta que el jugador pulsa algo, y ese botón es la pulsación.

Para publicarla en internet, sube el contenido del zip a una web. itch.io lo admite directamente: sube el zip como "HTML" y marca que se juegue en el navegador. **Cuidado con las licencias** (sección 5).

## 4b. Android (APK)

```sh
tools/export.py <juego> android            # export/<juego>/<juego>-android.apk
tools/export.py <juego> android --install  # y lo instala en el aparato conectado por USB
```

Usagi no exporta a Android, pero su versión web funciona en el navegador de Android. El APK es una app mínima (`tools/android/`) que lleva dentro la versión web y la abre:
- **a pantalla completa**, sin barras;
- **sin el botón "Click to play"**: arranca sola;
- **con los botones de la consola convertidos en teclas.** El navegador de Android no pasa el mando a la página, así que la app traduce: cruceta y stick = flechas; A (y L1) = Z = BTN1; B (y R1) = X = BTN2; X/Y = C = BTN3; Start = Enter (menú de pausa); Select y Atrás = Escape.

**Con el menú de pausa del kit.** El de Usagi siempre usa su letra de serie, diminuta en la consola. Para la web (también «Probar en el navegador» del editor) y el APK, que la lleva dentro, `export.py` la genera con `pause_menu = false` (solo mientras exporta: `usagi.conf` vuelve a quedar como estaba). Así sale el menú de pausa del kit, `core/kit/game/pause.lua`, con la letra y el idioma del juego. Se abre con Esc, P, Enter o el Start del mando (en el APK, Start o Select/Atrás). Tiene «Controles» para cambiar las teclas y los botones del mando, como el de Usagi y en los mismos archivos (necesita el parche 4 del fork: `input.set_key_overrides`...). En el PC y la Steam Deck sigue el de Usagi.

**Cada vez, una web nueva.** El APK lleva dentro la versión web, y `export.py` la genera siempre de nuevo. Antes reutilizaba la que hubiera en `export/` y el APK de Kiko salió con una versión vieja del juego.

**Las imágenes, de 4096 px como mucho.** En la WebView de Android, una textura de más de 4096 px no se dibuja: el juego sale con los textos pero sin ningún dibujo, y `adb logcat -s usagi` se llena de "texture ... is not renderable". Le pasaba a Kiko (`sprites.png` de 3072×5220) y a `game_poc` (2048×4208). El empaquetador ahora mantiene la hoja en 4096 como mucho ([sprites-y-animacion.md](sprites-y-animacion.md)). Probado en la RG 55G1: Kiko, `shmup` y `game_poc` se ven bien.

**Instalarlo en la consola.**
1. Activa la depuración USB en la consola: Ajustes → Información → pulsa 7 veces "Número de compilación"; luego Ajustes → Sistema → Opciones de desarrollador → Depuración USB.
2. Conéctala por USB y acepta el aviso "¿Permitir depuración USB?" (mejor con "Permitir siempre").
3. `tools/export.py <juego> android --install`.

Sin cable también se puede: copia el `.apk` a la consola y ábrelo desde su gestor de archivos. Android pedirá permiso para "instalar apps de origen desconocido".

**Cómo se compila.** En un contenedor (`tools/android/Containerfile`: Fedora, Java y las herramientas del SDK de Android, sin Android Studio ni Gradle). La primera vez tarda unos minutos en crearlo. `tools/android/build-apk.sh` hace a mano lo que haría Gradle, que para una app de un solo archivo es más simple:
- `aapt2`: el manifiesto, el nombre y el icono;
- `javac` y `d8`: el código (`MainActivity.java`);
- `zip` y `zipalign`: el código y la web en el APK;
- `apksigner`: la firma.

Datos de la app:
- **id:** el `game_id` de `usagi.conf` (cada juego, una app distinta);
- **nombre:** el `name`;
- **icono:** `games/<juego>/assets/icon.png` si existe; si no, el conejo de Usagi;
- **versión:** los minutos desde 2020, para que cada exportación se instale encima de la anterior.

**La firma.** Android solo deja actualizar una app si la nueva va firmada con la misma clave. La clave se crea la primera vez en `~/.cache/usagi-core/android-keys/` y se reutiliza. Si se pierde, hay que desinstalar la app (y con ella las partidas guardadas) antes de instalar la nueva.

**Ver qué pasa dentro.** La app pasa los mensajes de la página (los `print` de Lua, los errores) al registro de Android: `adb logcat -s usagi`.

## 5. Licencias: lo que no se puede publicar

`game_poc` lleva los dibujos de picopico256 (Shaia, el esqueleto, la arpía...). Su licencia deja usarlos en juegos, incluso comerciales, pero **prohíbe publicarlos de forma que otros puedan sacar las imágenes**.

Un juego exportado lleva `sprites.png` dentro del paquete:
- en la versión web, cualquiera puede descargarse `game.usagi` desde el navegador y sacarlo;
- en los ejecutables, sale igual con un poco de maña.

Por eso `export.py` mira de dónde salen los dibujos del juego. Si alguno viene de un pack de fuera del repositorio, porque su `source` empieza por `~` o `/`, avisa al terminar:

```
AVISO: este juego lleva dibujos de packs con licencia (harpy, shaia, skeleton...). Puedes jugarlo
en tus aparatos, pero NO lo publiques...
```

Ese paquete vale para jugarlo en casa (la Deck, la consola), pero no para subirlo a internet. `shmup` y el juego de ejemplo de la hoja de ruta (punto 12) llevan dibujos propios (CC0) y se pueden publicar. Ver [licencias-de-assets.md](licencias-de-assets.md).

## 6. Prueba

```sh
tests/export/run-in-container.sh [--game shmup|kiko]    # o tests/run.sh --export
```

Exporta el juego a una carpeta temporal y comprueba:
- **web**: el zip lleva `index.html`, `usagi.js`, `usagi.wasm` y `game.usagi`;
- **linux**: lo descomprime en un contenedor de **Ubuntu 22.04 limpio**. Ese contenedor tiene glibc 2.35, más vieja que la de la Steam Deck. No tiene Python, ni Usagi, ni nada de desarrollo: solo las librerías gráficas de cualquier escritorio. Lo arranca con una pantalla virtual (Xvfb), al menos del tamaño del juego (sin gestor de ventanas, Usagi no puede maximizar la ventana y la captura de Kiko, de 1920×1080, salía recortada), y comprueba que sigue vivo a los 6 segundos y que la pantalla tiene dibujo. La captura queda en `tests/export/out/screen.png`.

En GitHub Actions se prueban `shmup` y `kiko` (el de 1080p).

## 7. Cómo está hecho

`tools/export.py`:
- `TARGETS`: cada destino con su `--target` de Usagi y el nombre de su plantilla oficial.
- `template()`: descarga, comprueba y guarda en caché la plantilla.
- `prepare()`: llama a las funciones de `sync-core.sh`, `fonts.py`, `spritelib.pack_all` y `pack-music.py`. Están en el mismo proceso, sin lanzar otros `.py`, para que funcione también compilada (`bin/tools/export`; ver [herramientas.md](herramientas.md), 1b).
- `restricted_art()`: el aviso de licencias.
- `serve()`: el servidor web de `--serve` (el `http.server` de Python).
- `android()`: compila el APK en el contenedor (sección 4b); `install_android()`, `adb install`.

Para añadir un destino: una línea en `TARGETS` y otra en `DESCRIPTIONS` (lo que sale en el menú).
