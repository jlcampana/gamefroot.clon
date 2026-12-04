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
core/         librería Lua común y el kit de juego (core/kit/), venida de usagi-core (archivado)
tools/        herramientas de Python de usagi-core (empaquetar sprites, exportar, editores Tk, dev.sh...)
scripts/      instalar el motor (del fork) y dependencias
docs/tecnica/ documentación técnica de usagi-core: formato de niveles (niveles.md), kit, física...
bin/usagi     el motor (scripts/install-usagi.sh; en .gitignore)
```

## Convenciones

- Todo en español: código comentado, mensajes, documentación y commits.
- **Lee `docs/tecnica/reglas.md` antes de tocar `core/`, `tools/` o los juegos:** las reglas de Usagi y del código (State solo con datos, escenas, `require`, colores desde 1, texto con `core/text.lua`...), el mapa de `core/` y del kit. Vienen de usagi-core, que está archivado: este repositorio es independiente.
- El formato de los datos es el del kit (`docs/tecnica/niveles.md`). El editor web debe escribir lo mismo que `tools/level-editor.py`.
- Lo que debe coincidir en dos sitios: autotiling y pendientes (`core/tilemap.lua` = `tileImage`/`SLOPES` de `editor/app.js`); dibujo de sprites (`Anim.draw` = `drawObject`); el sintetizador (`tools/sfxlib.py` = `editor/sfx.js`); personaje nuevo (`tools/character-editor.py` = `personajes.js`); nombres comunes de las animaciones y sus sustitutos (`Anim.resolve` de `core/anim.lua` = `resolve_anim` de `tools/spritelib.py` = `resolveAnim` de `editor/comun.js`).
- Dibujo y script van por separado: el personaje (`data/characters/`) es el script; el dibujo (`assets/anims/`) se puede cambiar por objeto del nivel (`"sprite"`). Ver `docs/tecnica/sprites-y-animacion.md`, 6.3.
- Motor: siempre `./bin/usagi` (versión de `.usagi-version`, del fork `jlcampana/usagi`).
- Servidor: `cd server && cargo run -- --no-open` → http://127.0.0.1:7878. En nazarick, como servicio: docs/nazarick.md.
- Pruebas: `tests/run.sh` (Lua de core/ y `cargo test`). Las de la interfaz se han hecho con Playwright y Chrome sin ventana (fuera del repo).
- Al probar el servidor, usa `XDG_CONFIG_HOME` apuntando a una carpeta temporal para no tocar la configuración real de la copia de seguridad (`~/.config/gamefroot-clon/`).
- Para probar sobre una copia de los proyectos (`--root <copia>`), arranca también con `USAGI_CORE_ROOT=<copia>`: las herramientas de Python buscan la raíz desde su propia ubicación real (aunque `tools/` sea un enlace) y, sin esa variable, Probar y Exportar trabajarían sobre los `games/` de verdad. En la copia, `core/` tiene que ser una copia de verdad, no un enlace: `tools/sync-core.sh` usa `find`, que no entra en un enlace.
