# Documentación técnica

Cómo está hecho usagi-core y cómo se usa por dentro: para quien programa, aunque sea nuevo en Lua y en videojuegos. La guía para niños, con los editores paso a paso, está en [docs/mapachil/](../mapachil/README.md).

## Empezar

| Documento | Qué cuenta |
|---|---|
| [Primeros pasos](primeros-pasos.md) | de un ordenador vacío a hacer un juego: qué instalar y qué lanzar, con un diagrama |
| [Instalación](instalacion.md) | el motor, las dependencias de las herramientas, Lua, podman y Usagi con nuestros parches: qué instala cada script y dónde |
| [El core](core.md) | el mapa de `core/`: todos los módulos, qué hace cada uno y dónde se explica |
| [Herramientas](herramientas.md) | todo lo de `scripts/` y `tools/`: para qué sirve, cómo se usa y cómo está hecho |
| [Lua para este proyecto](guia-lua.md) | Lua con ejemplos del proyecto |
| [El kit de juego](kit.md) | `core/kit/`: el código de juego que comparten los juegos (jugador, enemigos, escenas...) |

## El motor: Usagi

| Documento | Qué cuenta |
|---|---|
| [Referencia de Usagi](usagi/usagi-reference.md) | la documentación oficial completa del motor (en inglés) |
| [Historial de versiones](usagi/usagi-changelog.md) | qué ha cambiado en cada versión de Usagi (en inglés) |
| [El libro de Usagi](usagi/book/SUMMARY.md) | tutoriales y recetas oficiales (en inglés) |
| [Propuesta: un mando por jugador](usagi/propuestas/usagi-input-per-gamepad.md) | nuestro parche para leer cada mando por separado |
| [Propuesta: módulos de tracker](usagi/propuestas/usagi-tracker-modules.md) | nuestro parche para la música `.xm` y `.mod` |

## Cómo funciona el juego

| Documento | Qué cuenta |
|---|---|
| [Física y colisiones](fisicas-y-colisiones.md) | el bucle de juego, `dt`, cuerpos y choques |
| [Sprites y animación](sprites-y-animacion.md) | coordenadas, sprites, animaciones y empaquetado |
| [Niveles](niveles.md) | baldosas, pendientes, parallax y objetos; el formato de un nivel |
| [IA de los enemigos](ia-enemigos.md) | percibir, decidir, actuar; máquinas de estados; la dificultad |
| [Varios jugadores](varios-jugadores.md) | N jugadores, mandos, cámara de grupo y fuego amigo |
| [Disparadores y mecanismos](disparadores.md) | trampas, puertas, botones y "cuando pase X, haz Y" |
| [Mundos de salas](mundos.md) | niveles pegados por sus bordes y sus entradas |
| [Modo metroidvania](metroidvania.md) | el mundo recuerda, habilidades y guardar la partida |
| [El mapa](mapa.md) | minimapa, mapa completo, niebla y marcas |
| [Sigilo](sigilo.md) | centinelas, conos de visión, alarma y esconderse |
| [Iluminación](iluminacion.md) | ambientes, luces y el shader |
| [Cinemáticas](cinematicas.md) | diálogos, retratos, ilustraciones y títulos |
| [Autoscroll](autoscroll.md) | la vista de los matamarcianos: oleadas, trayectorias y patrones de disparo |
| [Monedas y tiendas](tiendas.md) | el vendedor y lo que vende |
| [Las fuentes](fuentes.md) | las letras del juego, cómo se hornean y `core/text.lua` |
| [Idiomas](idiomas.md) | el juego en varios idiomas: textos, recursos por idioma, letras y la prueba de lo que falta |
| [Windows](windows.md) | lo que haría falta para exportar y hacer juegos en Windows (no hecho) |
| [Los efectos de sonido](sonidos.md) | el sintetizador y qué sonido suena cuándo |
| [La música](musica-del-juego.md) | qué suena en cada momento |
| [Música con trackers](trackers.md) | programas y webs para componer módulos en Linux |

## Publicar

| Documento | Qué cuenta |
|---|---|
| [Exportar un juego](exportar.md) | Linux, Steam Deck, web, Android... |
| [Licencias de assets](licencias-de-assets.md) | qué se puede subir y publicar, y dónde va cada recurso |

## El proyecto

| Documento | Qué cuenta |
|---|---|
| [Hoja de ruta](hoja-de-ruta.md) | qué está hecho y qué viene |
| [Plan detallado](plan.md) | el diseño acordado de cada punto |
| [README del proyecto](../../README.md) | la portada del repositorio |
| [CLAUDE.md](../../CLAUDE.md) | las instrucciones para Claude: la arquitectura y las reglas del proyecto, resumidas |
