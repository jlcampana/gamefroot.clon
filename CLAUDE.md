# gamefroot.clon

Editor web para hacer juegos 2D sin programar (inspirado en GameFroot) que exporta a Usagi. Lo usa sobre todo el hijo del autor, desde el navegador, con el servidor en nazarick (Ubuntu, en casa).

**Lee `docs/decisiones.md` antes de cualquier tarea grande:** arquitectura, fork de Usagi, nazarick, copias de seguridad en GitHub, exportación y los hitos.

## Memoria

**La memoria del proyecto va siempre en este repositorio, nunca en `~/.claude`.** Lo que haya que recordar entre sesiones se escribe aquí (`CLAUDE.md`) o en `docs/` (las decisiones, en `docs/decisiones.md`).

## Estructura

```
server/       servidor en Rust (axum): API (api.rs), proyectos (projects.rs), probar y exportar (play.rs),
              archivos que puede escribir el editor (files.rs), copia de seguridad en GitHub (backup.rs),
              contraseña opcional (--password-file)
editor/       el editor web (HTML/CSS/JS sin compilar, módulos ES): index.html, style.css, app.js (niveles),
              comun.js, pixel.js (editor de píxeles), recursos.js, personajes.js, juego.js,
              logica.js (mecanismos y disparadores), sfx.js (sintetizador = tools/sfxlib.py)
plantillas/   plantillas de proyecto nuevo: plataformas/ (la de por defecto), arriba/, naves/ (CC0)
games/        los proyectos (cada uno, un juego de Usagi: games/<p>/src/ es el proyecto de Usagi)
core/         librería Lua común y el kit de juego (core/kit/), copiada de usagi-core
tools/        herramientas de Python de usagi-core (empaquetar sprites, exportar, editores Tk, dev.sh...)
scripts/      instalar el motor (del fork) y dependencias
docs/tecnica/ documentación técnica de usagi-core: formato de niveles (niveles.md), kit, física...
bin/usagi     el motor (scripts/install-usagi.sh; en .gitignore)
```

## Convenciones

- Todo en español: código comentado, mensajes, documentación y commits.
- El formato de los datos es el del kit (`docs/tecnica/niveles.md` y el `CLAUDE.md` de usagi-core, cuyas reglas de `core/` siguen valiendo). El editor web debe escribir lo mismo que `tools/level-editor.py`.
- Lo que debe coincidir en dos sitios: autotiling y pendientes (`core/tilemap.lua` = `tileImage`/`SLOPES` de `editor/app.js`); dibujo de sprites (`Anim.draw` = `drawObject`); el sintetizador (`tools/sfxlib.py` = `editor/sfx.js`); personaje nuevo (`tools/character-editor.py` = `personajes.js`).
- Motor: siempre `./bin/usagi` (versión de `.usagi-version`, del fork `jlcampana/usagi`).
- Servidor: `cd server && cargo run -- --no-open` → http://127.0.0.1:7878. En nazarick, como servicio: docs/nazarick.md.
- Pruebas: `tests/run.sh` (Lua de core/ y `cargo test`). Las de la interfaz se han hecho con Playwright y Chrome sin ventana (fuera del repo).
- Al probar el servidor, usa `XDG_CONFIG_HOME` apuntando a una carpeta temporal para no tocar la configuración real de la copia de seguridad (`~/.config/gamefroot-clon/`).
