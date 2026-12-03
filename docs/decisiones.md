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
- Hace falta poder escuchar en la red de casa (`--host`), no solo en `127.0.0.1`. Desde fuera de casa, solo con contraseña o por una VPN como Tailscale.

## Copia de seguridad: repositorio en GitHub

- Cada vez que se guarda, el servidor hace un commit de los proyectos en un repositorio git y lo sube a GitHub.
- **Con la cuenta de GitHub de mi hijo**, configurable desde el editor (usuario, repositorio, token). El token se guarda solo en nazarick, fuera del repositorio (`~/.config/gamefroot-clon/`, permisos 600). Mejor un token *fine-grained* limitado a ese repositorio.

## Jugar y exportar

- **Probar en el navegador:** exportación web (wasm) servida por el propio servidor. Es la forma principal, porque el servidor está en nazarick.
- **Probar en ventana:** `tools/dev.sh` (con recarga en vivo), solo si el servidor corre en el mismo ordenador.
- **Exportar:** Linux, **Windows** (para enseñarlo en el cole) y **Android** (APK para nuestra consola; se compila en un contenedor podman). Ya lo hace `tools/export.py`; el editor tendrá un botón que lo lance y deje descargar el resultado.

## Mandos

- **Los juegos se tienen que poder jugar con mandos de consola**, no solo con teclado: en el ordenador (Linux, Windows), en el navegador y en la consola Android.
- Base que ya hay: Usagi traduce el mando a sus acciones (`BTN1` = A/Cruz, `BTN2` = B/Círculo, cruceta y stick = direcciones). El parche del fork lee cada mando por separado (un jugador por mando, `input.gamepads()`), y el kit lo usa en `core/kit/game/controls.lua`. En el APK de Android, `MainActivity.java` traduce el mando a teclas.
- Pendiente de comprobar: que el mando funcione en la versión web (la API Gamepad del navegador) y en la consola, con los mandos de casa. Y que el editor deje elegir qué hace cada botón (saltar, disparar...) y muestre los controles en el juego.

## Hitos

1. **(en curso)** Editor de niveles con casillas y un personaje que salta; se guarda en disco; se exporta a Usagi y se juega.
2. Servidor en nazarick: `--host`, probar en el navegador, copia de seguridad en GitHub configurable.
3. Exportar desde el editor: Linux, Windows y Android. Mandos comprobados en las tres y en el navegador.
4. Editor de sprites, personajes y enemigos.
5. Lógica con bloques, música, más vistas (desde arriba, matamarcianos).
