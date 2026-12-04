# Decisiones del proyecto

Lo que se ha decidido y por qué. Si algo cambia, se cambia aquí.

## Qué es

Un editor web para hacer juegos 2D sin programar, inspirado en GameFroot, que exporta a [Usagi](https://usagiengine.com/). Con nombre, aspecto y gráficos propios: se toman ideas de GameFroot, no su marca ni sus dibujos.

## Arquitectura

- **Servidor local en Rust** (`server/`, axum): sirve el editor, lee y guarda los proyectos y los prueba o exporta. No es una app de escritorio (Tauri descartado).
- **Editor web** (`editor/`) sin paso de compilación: HTML, CSS y JS (módulos ES) servidos tal cual.
- **Un proyecto es un juego del kit** de usagi-core (`games/<proyecto>/`): los niveles, personajes y catálogos van en el mismo formato JSON que leen `core/kit` y las herramientas de Python. Por eso no hay "compilador": el juego es la plantilla más los datos.
- **Independiente de usagi-core:** `core/`, `tools/`, `scripts/`, `fonts/`, `tests/lua/` y `docs/tecnica/` se copiaron aquí (desde el commit `8c0d7b7` de usagi-core), más sus PR #89 (arreglos del kit) y #90 (menú de pausa propio), y sus reglas en `docs/tecnica/reglas.md`. usagi-core está archivado en GitHub (solo lectura; allí siguen Kiko, el matamarcianos y `game_poc`). Los cambios se hacen en este repo.
- **Plantillas de proyecto** (generadas con el `new-game.py` de usagi-core, 640×360, dibujos, sonidos y música propios CC0; `main.lua` es el de plataformas, que lee `probar.json`):
  - `plantillas/plataformas/`: vista lateral, el explorador y dos enemigos (la de por defecto).
  - `plantillas/arriba/`: aventura vista desde arriba.
  - `plantillas/naves/`: matamarcianos con autoscroll y oleadas.
- **El editor escribe archivos del proyecto** con `PUT/DELETE /api/projects/<p>/file/<ruta>`, pero solo los de la lista de `server/src/files.rs` (catálogo de elementos, personajes, física, sprites, `game.json`, PNG de `assets/`, música y sonidos, con comprobación de formato y tamaño). Después, `POST .../pack` reempaqueta los sprites (`tools/pack-sprites.py`).
- **Un solo formato:** lo que hace el editor web (personajes, sprites, sonidos del sintetizador, mecanismos y disparadores, oleadas) es el mismo JSON que escriben las herramientas Tk de `tools/`. El sintetizador de `editor/sfx.js` da las mismas muestras que `tools/sfxlib.py`.
- **`objetivo.md` no se sube** al repo (está en `.git/info/exclude`).

## Interfaz del editor

Con la disposición de GameFroot (sus ideas, no su marca ni sus dibujos):

- **Arriba, dos barras:** proyecto, Recursos, Personajes, Juego, Guardar, Probar, Exportar y copia; debajo, deshacer y rehacer y el nivel (‹ › ＋).
- **A la izquierda, tres pestañas (se puede esconder):** *Piezas* (la paleta, con buscador); *Personajes* (sus «scripts»: cada uno con «Editar script»); *Niveles* (un desplegable por nivel: el abierto enseña sus propiedades, disparadores y oleadas, y deja duplicarlo o borrarlo).
- **Encima del nivel, a la izquierda, una barra que flota:** seleccionar y mover (V), poner (B), rectángulo (R), borrar (E), mano (H) y el color de fondo. Abajo, el minimapa y el zoom.
- **A la derecha, un panel que flota:** *Escena* (todo lo del nivel por grupos, con un ojo para ocultarlo solo en el editor; la rejilla, con # o G; capas de fondo) y *Propiedades* de lo seleccionado (Supr lo borra).
- **Dibujo y script, por separado** (rama `dibujo-y-script`). En GameFroot, a un dibujo se le pone una clase o script con el comportamiento, la física y los movimientos. Aquí el script es el personaje (comportamiento, stats, física y controles) y el dibujo va aparte: cualquier dibujo sirve con cualquier script. El del personaje es solo el dibujo por defecto; en el nivel, cada objeto puede llevar otro (`"sprite"`), y en las propiedades hay dos desplegables, «Dibujo» y «Script».
  - **Animaciones con nombres comunes** (`idle`, `move`, `jump`, `fall`, `attack`, `hurt`...): cada comportamiento traduce sus poses a ellas y, si a un dibujo le falta una, usa otra parecida o sigue con la que tenía. Solo `idle` hace falta. Los nombres de antes (`run`, `walk`...) siguen valiendo. Detalles: [tecnica/sprites-y-animacion.md](tecnica/sprites-y-animacion.md), 6.3.
  - **La caja de colisión es del dibujo** (`box` en `assets/anims/<sprite>.json`) si la tiene; si no, la del personaje. Así no cambia nada en los juegos que ya había.
  - **Elegir con qué dibujo se juega** (rama `elegir-personaje`): en ⚙ Juego, los dibujos que se pueden elegir, desde el principio o al pasarse el juego (`players.sprites` de `game.json`). Antes de empezar, la pantalla «Elige personaje» (la de «¿Quién juega?» con un jugador); los bloqueados salen en silueta. Detalles: [tecnica/varios-jugadores.md](tecnica/varios-jugadores.md), 3.
- **Pendiente (idea de hito):** un editor de bloques al estilo de Scratch («Add new script» de GameFroot) que genere Lua para el kit.

## Motor: fork de Usagi

- Fork en [github.com/jlcampana/usagi](https://github.com/jlcampana/usagi), copia de [codeberg.org/brettchalupa/usagi](https://codeberg.org/brettchalupa/usagi). Clon local en `/home/pandi/Projects/usagi` (`upstream` = Codeberg, `origin` = GitHub). Ramas `parches/v<versión>`: la versión oficial más nuestros parches (música `.xm`/`.mod`, un jugador por mando y cambiar los controles desde Lua, para el menú de pausa del kit).
- Versiones propias (`1.3.3-p2`) y releases con GitHub Actions (Linux, Windows, macOS y web). `usagi export` descarga las plantillas de **esas** releases, así que todo lo exportado lleva los parches (también la web de Android). Detalles: `FORK.md` del fork.
- `scripts/install-usagi.sh` instala la versión de `.usagi-version` desde el fork.

## Dónde se usa: nazarick

- **El servidor corre en nazarick** (Ubuntu, en casa). Mi hijo diseña desde su ordenador con el navegador (`http://nazarick:7878`), sin instalar nada.
- Los proyectos se guardan en el disco de nazarick.
- Escucha en la red de casa con `--host 0.0.0.0` y pide contraseña con `--password-file` (autenticación básica de HTTP: el navegador la pregunta una vez). Desde fuera de casa, mejor por una VPN como Tailscale que abriendo el puerto.
- Se instala de una vez con `curl -fsSL https://raw.githubusercontent.com/jlcampana/gamefroot.clon/main/scripts/instalar.sh | bash` (`scripts/instalar.sh`: Ubuntu/Debian o Fedora, dependencias, Rust, el motor del fork y el servicio de systemd de usuario). Detalles: [nazarick.md](nazarick.md).

## Copia de seguridad: repositorio en GitHub

- Cada vez que se guarda, el servidor hace un commit de los proyectos en un repositorio git y lo sube a GitHub.
- **Con la cuenta de GitHub de mi hijo**, configurable desde el editor (☁ Copia: usuario, repositorio, token). El token se guarda solo en nazarick, fuera del repositorio (`~/.config/gamefroot-clon/backup.json`, permisos 600), nunca vuelve al navegador ni se escribe en `.git/config`: git lo recibe por `GIT_ASKPASS`. Un token *fine-grained* limitado a ese repositorio (Contents: Read and write).
- `games/` es el repositorio de la copia (en el repo de gamefroot.clon está en `.gitignore`). El commit se hace al guardar; la subida, en segundo plano. El repositorio de GitHub tiene que estar vacío al empezar.

## Jugar y exportar

- **Probar en el navegador:** exportación web (wasm) servida por el propio servidor, en `export/<p>/probar/`. Empieza en el nivel que se edita: el servidor añade `src/data/probar.json` solo a esa exportación y el `main.lua` de la plantilla lo lee. Es la forma principal, porque el servidor está en nazarick (el editor la elige por defecto si no se abre desde el mismo ordenador).
- **Probar en ventana:** `tools/dev.sh` (con recarga en vivo), solo si el servidor corre en el mismo ordenador.
- **Exportar** (botón *Exportar…*): Linux, **Windows** (para enseñarlo en el cole: un `.exe` dentro de un zip), **Android** (APK para nuestra consola: la web dentro de una app; se compila en un contenedor podman, la primera vez ~2 min) y web. Lo hace `tools/export.py` con las plantillas del fork; se descarga de `/export/<p>/`.

- **Menú de pausa:** en la web (también al probar) y en el APK, el del kit (`core/kit/game/pause.lua`): con la letra y el idioma del juego, el volumen de la música y «Controles» para cambiar las teclas y los botones del mando. En Linux y Windows, el de Usagi, que ya trae esas opciones. Detalles: [tecnica/exportar.md](tecnica/exportar.md).

## Mandos

- **Los juegos se tienen que poder jugar con mandos de consola**, no solo con teclado: en el ordenador (Linux, Windows), en el navegador y en la consola Android.
- Base que ya hay: Usagi traduce el mando a sus acciones (`BTN1` = A/Cruz, `BTN2` = B/Círculo, cruceta y stick = direcciones). El parche del fork lee cada mando por separado (un jugador por mando, `input.gamepads()`), y el kit lo usa en `core/kit/game/controls.lua`. En el APK de Android, `MainActivity.java` traduce el mando a teclas.
- **Límite en Android:** el WebView de la app no tiene la API Gamepad, así que `MainActivity.java` convierte los botones del mando en teclas (A → Z, B → X, Start → Enter...). Para un jugador va bien, pero todos los mandos se ven como el mismo teclado: en la consola no hay un mando por jugador. Si hace falta, habría que pasar los mandos a la página por JavaScript (un puente desde Java) o hacer una app nativa en lugar del WebView.
- Pendiente de comprobar: que el mando funcione en la versión web (la API Gamepad del navegador) y en la consola, con los mandos de casa. Y que el editor deje elegir qué hace cada botón (saltar, disparar...) y muestre los controles en el juego.

## Hitos

1. **(hecho, PR #1)** Editor de niveles con casillas y un personaje que salta; se guarda en disco; se exporta a Usagi y se juega.
2. **(hecho, rama `hito-2`)** Servidor en nazarick: `--host`, contraseña, servicio systemd, probar en el navegador, copia de seguridad en GitHub configurable. Falta: instalarlo de verdad en nazarick y probar la subida con la cuenta real.
3. **(casi)** Exportar desde el editor: Linux, Windows y Android (los tres generados y comprobados por dentro). Falta: probarlos en un Windows, en la consola y con mandos (también en el navegador).
4. **(hecho, rama `hito-4`)** Recursos (dibujos con editor de píxeles o subidos, música, sonidos grabados, subidos o del sintetizador), personajes y enemigos (comportamiento, stats, física, poses y fotogramas), ajustes del juego, decorados y capas de fondo (parallax), pendientes, rectángulo, varios jugadores.
5. **(hecho, rama `hito-4`)** Lógica: mecanismos (puertas, pinchos, botones, generadores, grupos, plataformas móviles y que caen) y disparadores en forma «CUANDO … / HACER …». Más vistas: desde arriba y naves (con oleadas). Falta: trayectorias propias de las oleadas (por ahora, las de nombre), copiar y pegar trozos del nivel.
