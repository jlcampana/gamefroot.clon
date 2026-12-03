# gamefroot.clon

Un editor web para hacer juegos 2D sin programar, inspirado en [GameFroot](https://make.gamefroot.com/), que exporta los juegos al motor [Usagi](https://usagiengine.com/).

A diferencia de GameFroot, **los proyectos se guardan en tu ordenador**: no hay cuentas ni nube. El editor se abre en el navegador, pero lo sirve un programa local.

## Cómo funciona

```
navegador ──► servidor local (Rust) ──► projects/<juego>/   (JSON + imágenes + música)
                     │
                     └── exportar ──► juego de Usagi (Lua) ──► usagi dev / Linux / web / Android
```

- **editor/**: la interfaz web: niveles por casillas, personajes y, más adelante, lógica con bloques.
- **server/**: servidor en Rust (axum). Sirve el editor, lee y guarda los proyectos en disco, los exporta a un juego de Usagi y lanza el motor para probarlo.
- **runtime/**: la parte en Lua que no cambia entre juegos. Lee los niveles exportados y hace funcionar el juego, apoyándose en la librería `core/` de [usagi-core](https://github.com/jlcampana/usagi-core).
- **projects/**: los juegos que haces con el editor.

No hace falta compilar Lua: Usagi lleva Lua dentro y ejecuta los `.lua` tal cual. El "compilador" es el exportador, que pasa el proyecto (JSON) a un juego de Usagi.

## Relación con usagi-core

[usagi-core](https://github.com/jlcampana/usagi-core) es la base de juegos hecha antes: física, cámara, animación, música, editores y la exportación a Android. Este proyecto la reutiliza en lugar de repetirla.

Usagi se usa **con parches** (los de usagi-core): música de tracker `.xm`/`.mod` y un jugador por mando.

## Estado

Recién empezado. Primer hito:

1. editor de niveles con casillas y un personaje que salta;
2. el proyecto se guarda en local;
3. se exporta a Usagi y se juega.

Después: editor de sprites, personajes y enemigos, lógica con bloques, música y exportación a Android.

## Licencia

Por decidir. usagi-core y Usagi son de dominio público.
