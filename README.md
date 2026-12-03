# gamefroot.clon

Un editor web para hacer juegos 2D sin programar, inspirado en [GameFroot](https://make.gamefroot.com/), que exporta los juegos al motor [Usagi](https://usagiengine.com/).

A diferencia de GameFroot, **los proyectos se guardan en tu ordenador** (o en un servidor de casa): no hay cuentas ni nube. El editor se abre en el navegador, pero lo sirve un programa local.

## Empezar

```sh
scripts/install-usagi.sh        # el motor en bin/usagi (del fork jlcampana/usagi, con parches)
scripts/install-deps.sh         # Pillow y lo que piden las herramientas de Python
cd server && cargo run --release   # abre http://127.0.0.1:7878
```

Para usarlo desde otros ordenadores de casa, como servicio siempre encendido y con contraseña: [docs/nazarick.md](docs/nazarick.md).

Hace falta: Rust, Python 3 con Pillow y, para exportar a Android, podman.

## El editor

- **Proyecto nuevo** (＋): de plataformas, aventura desde arriba o naves (`plantillas/`), con personajes, baldosas, sonidos y música propios.
- **Niveles:** baldosas (terrenos, plataformas, bloques, suelos, pendientes), a mano o en rectángulo (R); el inicio de cada jugador, enemigos y objetos; decorados delante o detrás y capas de fondo con parallax; borrar con clic derecho; mover; deshacer (Ctrl+Z); guardar (Ctrl+S). Tamaño, fondo, música y nivel siguiente en el panel de la derecha.
- **Lógica:** puertas, pinchos, botones, generadores de enemigos, plataformas que se mueven o caen y zonas; y disparadores «CUANDO pasa algo → HACER cosas» (abrir, sonar, cambiar la música, esperar...).
- **Naves:** hacia dónde y a qué velocidad avanza la pantalla, y las oleadas de enemigos.
- **🖼 Recursos:** dibujar o subir baldosas y decorados (editor de píxeles), música y sonidos (subir, grabar con el micrófono o inventar con el sintetizador).
- **🧍 Personajes:** jugadores y enemigos: qué hacen, sus números (velocidad, salto, vidas...), la física y sus dibujos por poses y fotogramas.
- **⚙ Juego:** título, música del título, nivel de inicio, jugadores (1 a 4), mapa y créditos.
- **▶ Probar:** guarda y lo juega empezando en ese nivel, en el navegador (exportación web) o en una ventana de Usagi con recarga en vivo (si el servidor corre en el mismo ordenador).
- **Exportar…:** el juego completo para Windows, Linux, Android (APK) o web, para descargar.
- **☁ Copia:** copia de seguridad automática de los proyectos en un repositorio de GitHub.

## Cómo funciona

```
navegador ──► servidor (Rust) ──► games/<proyecto>/   (un juego de Usagi: JSON + imágenes + sonido)
                    │
                    ├── probar en ventana ──► tools/dev.sh (usagi dev)
                    └── probar en el navegador / exportar ──► tools/export.py (usagi export)
```

- **server/**: servidor en Rust (axum). Sirve el editor, lee y guarda los proyectos, y los prueba o exporta.
- **editor/**: el editor web (HTML, CSS y JS, sin compilar).
- **games/**: los proyectos. Cada uno es un juego del kit de Lua: el editor escribe los niveles en el mismo formato que lee el juego (`docs/tecnica/niveles.md`), así que no hay "compilador".
- **core/**, **tools/**, **scripts/**: la librería de Lua, las herramientas y los scripts de [usagi-core](https://github.com/jlcampana/usagi-core), copiados aquí para que el proyecto sea independiente.
- **plantillas/**: los proyectos nuevos salen de aquí.

El motor es un [fork de Usagi](https://github.com/jlcampana/usagi) con parches (música de tracker `.xm`/`.mod`, un jugador por mando) y releases propias, así que todo lo exportado los lleva.

Las decisiones del proyecto y los próximos pasos: [docs/decisiones.md](docs/decisiones.md).

## Pruebas

```sh
tests/run.sh      # Lua (core/, necesita Lua 5.5: scripts/install-lua.sh) y el servidor (cargo test)
```

## Licencia

Dominio público ([UNLICENSE](UNLICENSE)), como Usagi y usagi-core. Las fuentes de `fonts/` tienen la suya (`docs/tecnica/fuentes.md`).
