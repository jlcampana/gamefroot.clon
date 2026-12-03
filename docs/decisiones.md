# Decisiones del proyecto

Lo que se ha decidido y por qué. Si algo cambia, se cambia aquí.

## Qué es

Un editor web para hacer juegos 2D sin programar, inspirado en GameFroot, que exporta a [Usagi](https://usagiengine.com/). Con nombre, aspecto y gráficos propios: se toman ideas de GameFroot, no su marca ni sus dibujos.

## Arquitectura

- **Servidor local en Rust** (`server/`, axum): sirve el editor, lee y guarda los proyectos y los prueba o exporta. No es una app de escritorio (Tauri descartado).
- **Editor web** (`editor/`) sin paso de compilación: HTML, CSS y JS (módulos ES) servidos tal cual.
- **Un proyecto es un juego del kit** de usagi-core (`games/<proyecto>/`): los niveles, personajes y catálogos van en el mismo formato JSON que leen `core/kit` y las herramientas de Python. Por eso no hay "compilador": el juego es la plantilla más los datos.
- **Independiente de usagi-core:** `core/`, `tools/`, `scripts/`, `fonts/`, `tests/lua/` y `docs/tecnica/` se copiaron aquí (desde el commit `8c0d7b7` de usagi-core). Los cambios se hacen en este repo.
- **Plantilla de proyecto:** `plantillas/plataformas/` (generada con el `new-game.py` de usagi-core: vista lateral, 640×360, el explorador, dos enemigos, dibujos, sonidos y música propios CC0).
- **`objetivo.md` no se sube** al repo (está en `.git/info/exclude`).

## Motor: fork de Usagi

- Fork en [github.com/jlcampana/usagi](https://github.com/jlcampana/usagi), copia de [codeberg.org/brettchalupa/usagi](https://codeberg.org/brettchalupa/usagi). Clon local en `/home/pandi/Projects/usagi` (`upstream` = Codeberg, `origin` = GitHub). Ramas `parches/v<versión>`: la versión oficial más nuestros parches (música `.xm`/`.mod` y un jugador por mando).
- Versiones propias (`1.3.3-p1`) y releases con GitHub Actions (Linux, Windows, macOS y web). `usagi export` descarga las plantillas de **esas** releases, así que todo lo exportado lleva los parches (también la web de Android). Detalles: `FORK.md` del fork.
- `scripts/install-usagi.sh` instala la versión de `.usagi-version` desde el fork.

## Dónde se usa: nazarick

- **El servidor corre en nazarick** (Ubuntu, en casa). Mi hijo diseña desde su ordenador con el navegador (`http://nazarick:7878`), sin instalar nada.
- Los proyectos se guardan en el disco de nazarick.
- Escucha en la red de casa con `--host 0.0.0.0` y pide contraseña con `--password-file` (autenticación básica de HTTP: el navegador la pregunta una vez). Desde fuera de casa, mejor por una VPN como Tailscale que abriendo el puerto.
- Servicio de systemd de usuario: `scripts/install-servicio.sh`. Cómo instalarlo todo: [nazarick.md](nazarick.md).

## Copia de seguridad: repositorio en GitHub

- Cada vez que se guarda, el servidor hace un commit de los proyectos en un repositorio git y lo sube a GitHub.
- **Con la cuenta de GitHub de mi hijo**, configurable desde el editor (☁ Copia: usuario, repositorio, token). El token se guarda solo en nazarick, fuera del repositorio (`~/.config/gamefroot-clon/backup.json`, permisos 600), nunca vuelve al navegador ni se escribe en `.git/config`: git lo recibe por `GIT_ASKPASS`. Un token *fine-grained* limitado a ese repositorio (Contents: Read and write).
- `games/` es el repositorio de la copia (en el repo de gamefroot.clon está en `.gitignore`). El commit se hace al guardar; la subida, en segundo plano. El repositorio de GitHub tiene que estar vacío al empezar.

## Jugar y exportar

- **Probar en el navegador:** exportación web (wasm) servida por el propio servidor, en `export/<p>/probar/`. Empieza en el nivel que se edita: el servidor añade `src/data/probar.json` solo a esa exportación y el `main.lua` de la plantilla lo lee. Es la forma principal, porque el servidor está en nazarick (el editor la elige por defecto si no se abre desde el mismo ordenador).
- **Probar en ventana:** `tools/dev.sh` (con recarga en vivo), solo si el servidor corre en el mismo ordenador.
- **Exportar** (botón *Exportar…*): Linux, **Windows** (para enseñarlo en el cole: un `.exe` dentro de un zip), **Android** (APK para nuestra consola: la web dentro de una app; se compila en un contenedor podman, la primera vez ~2 min) y web. Lo hace `tools/export.py` con las plantillas del fork; se descarga de `/export/<p>/`.

## Mandos

- **Los juegos se tienen que poder jugar con mandos de consola**, no solo con teclado: en el ordenador (Linux, Windows), en el navegador y en la consola Android.
- Base que ya hay: Usagi traduce el mando a sus acciones (`BTN1` = A/Cruz, `BTN2` = B/Círculo, cruceta y stick = direcciones). El parche del fork lee cada mando por separado (un jugador por mando, `input.gamepads()`), y el kit lo usa en `core/kit/game/controls.lua`. En el APK de Android, `MainActivity.java` traduce el mando a teclas.
- **Límite en Android:** el WebView de la app no tiene la API Gamepad, así que `MainActivity.java` convierte los botones del mando en teclas (A → Z, B → X, Start → Enter...). Para un jugador va bien, pero todos los mandos se ven como el mismo teclado: en la consola no hay un mando por jugador. Si hace falta, habría que pasar los mandos a la página por JavaScript (un puente desde Java) o hacer una app nativa en lugar del WebView.
- Pendiente de comprobar: que el mando funcione en la versión web (la API Gamepad del navegador) y en la consola, con los mandos de casa. Y que el editor deje elegir qué hace cada botón (saltar, disparar...) y muestre los controles en el juego.

## Hitos

1. **(hecho, PR #1)** Editor de niveles con casillas y un personaje que salta; se guarda en disco; se exporta a Usagi y se juega.
2. **(hecho, rama `hito-2`)** Servidor en nazarick: `--host`, contraseña, servicio systemd, probar en el navegador, copia de seguridad en GitHub configurable. Falta: instalarlo de verdad en nazarick y probar la subida con la cuenta real.
3. **(casi)** Exportar desde el editor: Linux, Windows y Android (los tres generados y comprobados por dentro). Falta: probarlos en un Windows, en la consola y con mandos (también en el navegador).
4. Editor de sprites, personajes y enemigos.
5. Lógica con bloques, música, más vistas (desde arriba, matamarcianos).
