# Reglas del código (de usagi-core)

Copia de las reglas del `CLAUDE.md` de [usagi-core](https://github.com/jlcampana/usagi-core) (archivado), tomadas de su último commit (`8c0d7b7`), más el menú de pausa de su PR #90. `core/`, `tools/` y `scripts/` salieron de allí y estas reglas siguen valiendo para ellos.

**Si algo de aquí choca con el `CLAUDE.md` de este repositorio o con `docs/`, mandan esos.** Lo que más ha cambiado desde la copia: el dibujo y el script van por separado ([sprites-y-animacion.md](sprites-y-animacion.md), 6.3), así que la caja de colisión puede ser del dibujo. Los juegos de ejemplo que se citan (`game_poc`, `shmup`, `kiko`) se quedaron en usagi-core: aquí los proyectos son los de `games/` y las plantillas de `plantillas/`.

## Licencias

**Lee el fichero de licencias de assets (`docs/tecnica/licencias-de-assets.md`)** antes de tocar sprites, capturas, `.gitignore` o recursos nuevos. Hay sprites que **no se pueden subir al repo**. Lo nuestro va en `games/<juego>/assets/`; lo de otros que **sí** se puede subir, en `assets/thirdparty/<autor>/` con su licencia al lado (lo comprueba `tests/sync/check_assets.py`); lo de otros que **no**, en `assets/licensed/<autor>/` (en `.gitignore`).

## Fuentes de conocimiento (por orden de autoridad)

1. `games/<juego>/src/meta/usagi.lua`: stubs de tipos para el LSP, generados por `usagi init` (se actualizan con `./bin/usagi refresh games/<juego>/src`). Son la fuente más precisa para firmas, tipos y constantes. El `.luarc.json` de la raíz carga los de `game_poc` (son iguales en todos los juegos de la misma versión de Usagi).
2. `docs/tecnica/usagi/usagi-reference.md`: documentación completa (web oficial = `README.md` del repo).
3. `docs/tecnica/usagi/usagi-changelog.md`: historial de versiones.
4. Guías propias del proyecto (`docs/tecnica/core.md`: el mapa de todos los módulos de core/; `docs/tecnica/instalacion.md`: qué instala cada script y Usagi con parches; `docs/tecnica/primeros-pasos.md`: de un ordenador vacío a hacer un juego, con un diagrama mermaid; también `docs/tecnica/fuentes.md`; `docs/tecnica/musica-del-juego.md`; `docs/tecnica/autoscroll.md`: matamarcianos, oleadas, trayectorias y patrones; `docs/tecnica/disparadores.md`: mecanismos, disparadores, reveal y su editor) (en español, para alguien que programa pero es nuevo en Lua y en videojuegos): `docs/tecnica/guia-lua.md` (Lua con ejemplos del proyecto) y `docs/tecnica/fisicas-y-colisiones.md` (bucle de juego, `dt`, cuerpos AABB, `Physics.step` y colisiones) y `docs/tecnica/ia-enemigos.md` (IA: percibir/decidir/actuar, máquinas de estados, aviso y castigo, dificultad) y `docs/tecnica/varios-jugadores.md` (N jugadores, fuentes de entrada, cámara de grupo, fuego amigo). Mantenlas al día cuando cambie la física o la arquitectura.
5. `docs/tecnica/usagi/book/`: el libro de Usagi (CC0). Incluye tutoriales (`01-dodge-em-up`, `02-shoot-em-up`, `snake`) y recetas en `docs/tecnica/usagi/book/recipes/` (scenes, particles, collision-detection, advanced-state, advanced-data, level-editors, dev-mode-functionality, making-dev-tools, style-guide, lua-cheatsheet…). Los capítulos que no aparecen en `SUMMARY.md` (target-practice, sokoban, action-platformer, jrpg) son borradores.

Consulta estas fuentes ante cualquier duda antes de suponer nada. Repo oficial: https://codeberg.org/brettchalupa/usagi (GitHub es un mirror: https://github.com/brettchalupa/usagi). Copias tomadas del commit `39b1375` (2026-10-09). Si hace falta mirar la implementación real, el código está en `src/` (Rust) y los helpers Lua en `runtime/util.lua`.

## El código: core/, el kit y los juegos

Mundos: `tools/dev.sh game_poc --world demo_mundo`. Comandos con un juego: `./bin/usagi dev games/game_poc/src`, `./bin/usagi export games/game_poc/src`, `tools/pack-sprites.py --game game_poc` (sin `--game` si solo hay un juego). Las rutas de `require` son relativas a `src/` del juego (`require("core.kit.scenes.title")` → `src/core/kit/scenes/title.lua`, copia de `core/kit/scenes/title.lua`).

**Debug y opciones de desarrollo:** `tools/dev.sh <juego> --debug --level <nivel>` escribe `src/data/dev.json` (en `.gitignore`, se borra al cerrar); `main.lua` lo lee solo si `usagi.IS_DEV`. F1 alterna `State.debug`; F2 abre el menú de opciones (`Debug.OPTIONS`, en `State.debug_opts`): cajas, datos, visión de enemigos, geometría, ocultar capas (`Debug.show("background"|"decor"|"tiles"|"shadows")`; las sombras con la tecla S), invencible (`Debug.option("god")`, lo mira `Player.hurt`), velocidad (`Debug.time_scale()`, la aplica `main.lua` al dt). `tools/dev.sh --debug --god --slow 0.5`. Cada escena jugable dibuja las sombras (`Shadow.draw_all` / `Shadow.draw`) después del escenario y antes que los personajes, y termina su `draw` con `if State.debug then Debug.draw(cam, {players, enemies, bullets, tilemap|platforms, vision = Enemies.vision_shapes(...), info}) end`; la visión la da cada clase de enemigo con `vision(e, player)` (círculo por defecto si tiene `sight`).

**Cosas que deben coincidir en dos sitios (si cambias una, cambia la otra):**
- Formas de pendiente: `SLOPES` (`tools/spritelib.py`) = `Tilemap.SLOPES` (`core/tilemap.lua`) = `SLOPE_BRUSHES` (`tools/level-editor.py`) = `H.map` (`tests/lua/helpers.lua`).
- Autotiling top/fill: `Tilemap.new` (`core/tilemap.lua`) = `tile_key` (`tools/level-editor.py`).
- Física: `Platformer.move` + `Physics.step` (Lua) = `simulate_jump` (`tools/physicsui.py`); `Walker`/`Guard` = `simulate_fall_walk`; `Flyer` = `simulate_wave`. Parámetros: `Platformer.DEFAULTS` y `<IA>.stats`/`<IA>.physics` (Lua) = `assets/behaviors.json` (rangos y valores por defecto del editor).
- Parallax: `Level.draw_background` (Lua) = `item_screen_positions` (`tools/level-editor.py`).
- Sombras: `Shadow.resolve` / `Shadow.rows` (`core/shadow.lua`) = `shadow_config` / `shadow_rows` (`tools/spritelib.py`, los usa la vista previa del editor de personajes).
- Cinemáticas: `Cutscene.update` / `Cutscene.draw` (`core/cutscene.lua`) = `CutsceneSim` / `render` (`tools/cutscene-editor.py`); el estilo normal: `Cutscene.layout` = `layout`; el estilo radio: `Cutscene.radio_layout` / `draw_radio` = `radio_layout` / `render_radio` (los dos, con la escala del juego `k = Config.px(1)` = `spritelib.pixel_scale()`).
- Trayectorias: `Paths.PRESETS` / `preset_uv` / `to_screen` (`core/paths.lua`) = `PATH_PRESETS` / `_preset_uv` / `to_screen` (`tools/levelmech.py`); `cam.travel` del modo autoscroll = `wave_camera` / `at_from_point` (`tools/levelmech.py`). Patrones: `Patterns.KINDS` = `choices` de `shot_pattern` en `assets/behaviors.json`.
- Texto: `Text.scale` / `Text.wrap` (`core/text.lua`) y el cuadro de diálogo de `Cutscene.draw` = `text_scale` / `wrap_px` / `BakedFont` (`tools/spritelib.py`) y `render` (`tools/cutscene-editor.py`). `tests/sync/check_text.py` lo comprueba.
- Iluminación: `Lighting.factor` / `PRESETS` (`core/lighting.lua`) = el shader (`scripts/gen-lighting-shader.py`) = `light_layer` / `LIGHT_PRESETS` (`tools/levelmech.py`, vista previa del editor). `Lighting.MAX` = `MAX_LIGHTS`; `Lighting.MAX_UI` = `MAX_UI` (zonas del interfaz que la luz no oscurece: todo lo que dibuja el interfaz en un nivel llama a `Lighting.ui(x, y, w, h)`).

**Pruebas:** `tests/run.sh` (Lua 5.5, `tests/lua/`; y `tests/sync/`: lo que debe coincidir en Lua y en Python) antes de subir cambios de `core/`; personajes y niveles solo de prueba en `tests/game/fixtures.json` (los de otro juego, en `fixtures-<juego>.json`; cada escenario dice su juego con `"game"`, por defecto `game_poc`) (los crea `tests/game/fixtures.py` en la copia del juego); al arreglar un fallo de física, primero una prueba que falle (como la de hundirse en pendientes). Las de los editores: `tests/run.sh --gui` (podman + Xvfb). Las del juego: `tests/run.sh --game` (un bot juega `tests/game/scenarios/*.json` en un contenedor con Mesa; funciona con la pantalla bloqueada). Ojo: con la pantalla del escritorio bloqueada, un juego abierto en el escritorio va a 1 fps (vsync); no es un fallo. Para probar el juego sin manos: copia del juego con `game/controls.lua` sustituido por un bot, `print` de estados y capturas con `gfx.get_px` (docs/tecnica/herramientas.md, sección 8).

**Código compartido entre juegos (`core/`, y el código de juego en `core/kit/`):** Usagi no puede cargar código de fuera de la carpeta del juego. Con un enlace simbólico funciona en `usagi dev`, pero `usagi export` no lo sigue (comprobado). Por eso `core/` se **copia** a `games/<juego>/src/core/` con `tools/sync-core.sh`; `tools/dev.sh` lo hace al arrancar y cada medio segundo. En el juego se usa con `require("core.physics")`. **Antes de `usagi export`, ejecuta `tools/sync-core.sh`.** Va a `core/` todo lo que sirva a más de un juego (física, cámara, animación, parallax, herencia, mapas...). El código de juego que pueden compartir varios juegos (jugador, enemigos, combate, escenas) va a `core/kit/`; lo que sea de un solo juego (una escena, una IA propia), en su `src/`.

Librería común `core/` (en el juego: `require("core.<módulo>")`):

```
class.lua      herencia para clases de comportamiento (class.new(base), .super, class.merged(c, "stats"))
camera.lua     cámara con modos "side" | "top" | "fixed" | "screens" (por pantallas: se desliza al cruzar el borde y
               Camera.sliding pausa el juego) | "autoscroll" (avanza sola: scroll_dir, scroll_speed, cam.travel,
               scroll_done, keep_inside); cam.view = la vista del nivel; Camera.sx/sy pasan de mundo a pantalla
parallax.lua   capas de fondo con factor de desplazamiento, por sprite o función de dibujo
physics.lua    Physics.step(body, level, dt): gravedad + plataformas; si level.tilemap, delega en Tilemap.move;
               level.solids (sólidos que se mueven): aterrizaje barrido, Physics.carry(b, solids) antes de mover
platformer.lua Platformer.move(body, intent, tuning, level, dt): correr con aceleración, salto variable,
               coyote time, jump buffer, doble salto (air_jumps); tuning = Characters.physics(id, "side", Platformer.DEFAULTS)
characters.lua personajes de data/characters/: list, get/require, of_type, has_view, anim_for(c, pose),
               physics(id, vista, defaults), stat, lives(c, dificultad)
tilemap.lua    mapa de baldosas: solid/oneway/slope/floor, autotiling, Tilemap.set/clear (en vivo; celdas con
               `mech` las dibuja su mecanismo), Tilemap.move (paredes, techos, escalones,
               pendientes), Tilemap.move_top (vista desde arriba: paredes por los pies), ground_below, solid_at,
               draw (docs/tecnica/niveles.md)
level.lua      niveles del editor: Level.load(nombre) -> lv (lv.physics para la física), Level.view(lv), objects,
               draw_background (parallax), draw_decor, draw_tiles
anim.lua       animaciones desde data/anims/<personaje>.json (frames = lista de índices); sin sprites dibuja rectángulos;
               Anim.pick(sprite, anims, pose, dir) elige "run_up"/"idle_down"... en la vista desde arriba (si no
               existen, la de siempre), Anim.dir_of(dx, dy)
shadow.lua     sombras automáticas (campo "shadow" del personaje): elipse fila a fila, transparente o con trama;
               al saltar se queda en el suelo y encoge. Shadow.draw(body, vista, nivel_física, cam), draw_all
config.lua     configuración del juego (data/game.json): Config.game() con valores por defecto,
               Config.friendly_fire(datos_del_nivel); Config.px(n) = n * "screen.pixel_scale" (3 en un juego de
               1920x1080): TODO tamaño fijo de dibujo del core (márgenes, cajas, radios) va por Config.px
group.lua      varios jugadores: active, nearest (los enemigos van a por el más cercano), box (encuadre de
               la cámara), keep_on_screen (arrastrar al que se queda atrás), can_hurt (fuego amigo)
mechanisms.lua mecanismos del nivel (door, group, spikes, button, spawner, platform, falling; los dos últimos son
               sólidos que se mueven: Mechanisms.solids -> level.solids): init (pone sus celdas), apply(def, s, tm,
               op), update (animación, ciclos, botones pisados/disparados), hazards, sync (recarga en vivo), draw
triggers.lua   disparadores "cuando pase X, haz Y": condiciones (player_enters, button, enemies_dead, timer, start),
               once/enabled, cola de acciones con delay; run(acción) lo da la escena (core/kit/game/actions.lua)
map.lua        mapa del nivel: rejilla desde el tilemap (tm.version), niebla por trozos (see, rest), modos
               always/explore/item/item+explore (chunk_state), tramos de dibujo (runs), layout (dónde cae
               cada celda), toggle_mark (marcas del jugador), draw (docs/tecnica/mapa.md)
config.lua     (también) Config.map(datos_del_nivel): el "map" de game.json con lo que cambie el nivel
world.lua      mundos de salas (data/worlds/<mundo>.json): load, exits (borde en el mundo, zona en el nivel),
               exit_hit, arrival (entrada o borde contrario), transiciones fade/slide/cut (docs/tecnica/mundos.md);
               metroidvania: memory/remember/remote_op, ability/give ("locked"), snapshot/restore (docs/tecnica/metroidvania.md)
stealth.lua    sigilo: in_cone, can_see (Tilemap.ray: las paredes cortan la vista), hidden (hierba alta), alarma
               normal/alert/evasion (raise, update_alarm), hears (docs/tecnica/sigilo.md)
cutscene.lua   cinemáticas (data/cutscenes/<id>.json): pasos say/portrait/illustration/title/fade/letterbox/
               shake/flash/music/sfx/camera/move/face/wait/end; texto letra a letra contando UTF-8; lo que toca
               el mundo va por "ganchos" (docs/tecnica/cinematicas.md)
lighting.lua   iluminación: ambientes, luces (point/spot, flicker, las de los personajes), collect (a pantalla,
               máx. 16, las más cercanas), factor (la fórmula), apply/off (shader core_lighting) (docs/tecnica/iluminacion.md)
shaders/       core_lighting.fs y _es.fs (GENERADOS por scripts/gen-lighting-shader.py); sync-core.sh los copia a
               games/<juego>/src/shaders/
pathfind.lua   buscar camino (A*) en el mapa, 8 direcciones sin cortar esquinas, con el tamaño de quien camina
               (Pathfind.find(tm, sx, sy, gx, gy, size)); lo usan los centinelas (stat pathfind)
patterns.lua   patrones de disparo (aimed, fan, ring, spiral): Patterns.directions -> direcciones (docs/tecnica/autoscroll.md)
paths.lua      trayectorias en coordenadas de pantalla: hechas (straight, sine, dive, loop, swoop) o puntos; to_screen
               gira según la dirección del avance; Paths.at(puntos, distancia)
waves.lua      oleadas del autoscroll: "cuando cam.travel llegue a `at`, salen `count` enemigos" (cola con interval)
i18n.lua       idiomas (docs/tecnica/idiomas.md): I18n.t(clave, {valores}) = los textos del core (strings.lua; el
               juego los cambia en data/strings.json), I18n.text(v) = un texto de los datos ("Hola" o {es, en, ja}),
               I18n.asset/variant = versiones por idioma de imágenes, sonidos y música; idioma en State.lang
               (game.json "languages"). NINGÚN texto visible fijo en el código: siempre I18n.t
text.lua       TODO el texto: Text.draw / measure / centered / wrap / column, tamaños small|normal|big|title sobre
               la escala de game.json, fuente principal (font.png) o extra (sprites.png, data/fonts.json) (docs/tecnica/fuentes.md)
reveal.lua     "mira lo que ha pasado": pan / cut (pausan) / indicator (flecha) / auto
debug.lua      modo debug: cajas, coordenadas, velocidades, estados, geometría; Debug.dev_options() lee data/dev.json
```

Organización del código. **El código de juego compartido** está en `core/kit/` (en el juego: `require("core.kit.<...>")`; ver docs/tecnica/kit.md). Cada juego pone su `main.lua` (qué escenas registra), su `game/controls.lua` (el punto de enganche de la entrada: las pruebas lo sustituyen por el bot) y sus datos:

```
games/<juego>/src/main.lua    -- registro de escenas (las del kit y las suyas), SwitchScene(key), callbacks;
                              -- puede añadir IA con Enemies.register(nombre, clase)
games/<juego>/src/game/controls.lua
                              -- el enganche de la entrada: normalmente `return require("core.kit.game.controls")`
core/kit/game/controls.lua    -- la entrada del kit: Controls.read(source) -> intención {move_x, move_y, jump, jump_held, shoot, crouch,
                              --   left/right/shoot/up/down/map_pressed}; fuentes "any" (acciones de Usagi), "keys1"/"keys2"
                              --   (mitades del teclado), "pad:N" (Usagi parcheado)
core/kit/scenes/              -- una escena por archivo: M.update(dt), M.draw(), opcionales M.init()/M.close()
  join.lua                    --   "¿Quién juega?" (si players.max > 1): cada fuente se une con saltar, elige
                              --   personaje con izq./der.; deja State.members = {{source, character}}
  title.lua                   --   menú: "Nueva partida" (info.start), mundos (y "Continuar") y niveles de
                              --   data/levels/index.json (info.level_select), dificultad; logotipo (info.logo)
  level.lua                   --   LA escena de juego: un nivel del editor (State.level_name) según su vista
                              --   ("side": update_side; "top": update_top + Tilemap.move_top; "autoscroll": la cámara
                              --   avanza y lleva a los jugadores, oleadas, aplastar); caché del módulo =
                              --   recarga en vivo; jugadores, enemigos, mecanismos, disparadores, mapa, mundo,
                              --   cinemáticas, sigilo e iluminación; "next" encadena niveles
  game_over.lua               --   resultado (State.result) y récord
  credits.lua                 --   créditos del final (data/credits.json: líneas que suben, música, "FIN");
                              --   se llega con "next": "scene:credits"; al acabar, game_over (clear)
core/kit/game/                -- reglas del juego
  player_stats.lua            --   la partida (State.stats = {players = {[slot] = {character, source, lives, score,
                              --   out, power, max_power, bombs, chain, chain_t}}, shared_lives}); ensure(members),
                              --   add_score, add_kill (multiplicador), update, on_hurt, lose_life, game_over, total_score
  world_play.lua              --   jugar un mundo: start, arrive, check_exits, transición (State.world); memoria de
                              --   salas, habilidades (can/give), guardar (save/continue/respawn_at_save)
  cutscene_play.lua           --   cinemáticas en la escena: disparadores, on_start/on_finish del nivel, intro/defeat de
                              --   un jefe; ganchos (cámara, mover, sonido); pausa el juego
  pickups.lua                 --   objetos que se tocan: mapa, brújula, mejoras y llaves, raciones, monedas, bancos,
                              --   puntos de guardado, lo que sueltan los enemigos; puertas con cerradura;
                              --   Pickups.give(g, lv, pickup) da cualquier cosa (la usa también la tienda)
  level_map.lua               --   el mapa en la escena: minimapa y mapa completo (BTN3); en un mundo, el del mundo
  actions.lua                 --   acciones de los disparadores (mecanismos, spawn, reveal, cutscene, light, sfx...)
  combat.lua                  --   balas vs enemigos y vs jugadores (fuego amigo: ctx.friendly_fire), enemigos vs jugadores
  hud.lua                     --   marcador por jugador en coordenadas de pantalla
  level_title.lua             --   el título del nivel al empezar (nivel "show_title": true; State.level.title_t)
  shop.lua                    --   tiendas: vendedor ("shop" en elements.json) con "items" [{item, price, once}];
                              --   can_buy, buy (Pickups.give), update/draw (para el juego); monedas en State.stats.coins
  inventory.lua               --   objeto equipado (sigilo): llaves/tarjetas (WorldPlay.owned) y raciones; saltar cambia
                              --   en la vista top; can_open (puertas), absorb (ración en vez de vida), draw
  pause.lua                   --   menú de pausa propio (letra del juego, idiomas): Continuar, Música (volumen),
                              --   Idioma, Controles (teclas y mando), Volver al título; solo sale sin el de
                              --   Usagi (pause_menu = false: web y APK)
  music.lua                   --   la música: qué suena (State.music.current) y la del nivel; play no vuelve a empezar
                              --   la misma; for_level, set_level (disparador), back_to_level (tras una cinemática)
  difficulty.lua              --   presets easy/normal/hard: multiplicadores para enemigos (State.difficulty = nombre)
core/kit/entities/
  player.lua                  --   cuerpo del jugador: Player.new(x, y, id, slot), update_side / update_top /
                              --   update_autoscroll (nave: 8 direcciones, focus_speed, disparo en abanico), crushed, hurt,
                              --   respawn, draw; caja, sprite, poses, controles, stats, física y luz del personaje
  bullet.lua                  --   proyectiles (velocidad y daño del personaje que dispara)
  enemies/init.lua            --   registro de IA (`behaviors` + Enemies.register): spawn(id_personaje, x, y, {view, ...}),
                              --   update_all, draw_all, hit
  enemies/base.lua            --   clase base Enemy (stats, physics por vista, pose, animate, draw con sprite o caja)
  enemies/walker.lua          --   Enemy -> Walker (patrulla; IA "walker")
  enemies/flyer.lua           --   Walker -> Flyer (patrulla ondulando; herencia en 2 niveles)
  enemies/chaser.lua          --   Enemy -> Chaser (persigue volando; side y top)
  enemies/guard.lua           --   Enemy -> Guard (máquina de estados patrol/alert/charge/recover + física)
  enemies/sentinel.lua        --   Enemy -> Sentinel (sigilo, vista top: ruta, cono, ruido, alarma del nivel ctx.alarm)
  enemies/path.lua            --   Enemy -> PathEnemy (IA "path": oleadas del autoscroll, trayectoria en pantalla, after)
  enemies/turret.lua          --   Enemy -> Turret (IA "turret": fija al fondo, apunta y dispara; cualquier vista)
                              --   Cualquier IA dispara con Enemy.shoot (stats shot_*, core/patterns.lua; ctx.bullets, ctx.cam)
```

**Resolución y sprites:** `game_poc` va a **640×360** con `sprite_size = 256` (`src/usagi.conf`). Los personajes salen del pack Ruin Runners de picopico256, a tamaño real: "shaia" (la jugadora), "skeleton" (el enemigo `Guard`) y "harpy" (el enemigo `Flyer`; su pack es otro, `harpy_ver01_01`, misma licencia; los packs están en `games/game_poc/assets/licensed/picopico/`, en `.gitignore`, y qué los usa en `games/game_poc/assets.md`; anclaje manual en el cuerpo para que las garras cuelguen fuera de la caja). **Sprite ≠ personaje:** un sprite es el dibujo animado (`assets/anims/<sprite>.json`, editor de animaciones); un personaje (`src/data/characters/<id>.json`, editor de personajes) usa un sprite (o una caja de color) y añade comportamiento, stats, vidas y física. Cada sprite se define por separado en `assets/anims/<sprite>.json` (carpeta de origen `source`, `scale`, `anchor`, `preview_box` y, por animación, `fps`, `loop` y `frames` = lista de `{file, frame?, hold?}`; admite PNG sueltos, GIF, APNG y WebP animados; formato documentado en `tools/spritelib.py`). `tools/pack-sprites.py` genera su hoja `assets/sprites/<sprite>.png` y su `src/data/anims/<sprite>.json` = `{ cell, anchor_x, foot_y, footprint = {side, top}, anims = { <anim> = {frames = {índices}, fps, loop} } }` (`footprint`: ancho de la huella, para la sombra automática). **Usagi solo admite una imagen de sprites por juego**, así que el script también apila todas las hojas en `src/sprites.png` (celdas = `sprite_size`): cada personaje empieza en una fila nueva y sus índices ya incluyen el desplazamiento. Cada fotograma distinto ocupa una sola celda aunque se repita (`hold`). Si faltan las imágenes de un sprite (su pack no está en ese ordenador), el empaquetador lo omite con un aviso y el juego dibuja a sus personajes como cajas de color. Para añadir un sprite: su JSON en `assets/anims/` y ejecutar el script; para que juegue, un personaje que lo use. En Lua: `Anim.new(sprite, anim)`, `Anim.play`/`update`, `Anim.has(sprite, anim)` y `Anim.draw(state, x, y, w, h, flip)`, que alinea el sprite con la caja de colisión. **Licencia: lee el fichero de licencias de assets (`docs/tecnica/licencias-de-assets.md`)**: hay generados que no se pueden subir. El sprite original mira a la derecha y se voltea con `flip_x`. La caja de colisión es la del dibujo si la tiene (`box` en su definición) y, si no, la del personaje (`size`); ver [sprites-y-animacion.md](sprites-y-animacion.md), 6.3. El texto se dibuja con `core/text.lua` (con la fuente x8y12pxDenkiChip, de 8×12, a escala 2; la de los juegos nuevos).

**Texto:** nunca `gfx.text_ex` con una escala fija ni medidas supuestas ("12 px por letra"): siempre `core/text.lua` (`Text.draw`, `Text.measure`, `Text.line_height`), porque cada juego elige su fuente (docs/tecnica/fuentes.md).

**Cuidado:** `gfx.*` no existe mientras se cargan los módulos (a nivel de archivo), solo dentro de `_init`, `_update` y `_draw`. `usagi.read_json` sí funciona a nivel de archivo. Además, los stubs exigen el `spacing` de `gfx.text_ex`: pásalo siempre (`..., alpha, 0)`).

Reglas de esta arquitectura:
- **Instancias = datos planos, clases = comportamiento.** Los jugadores, enemigos, balas y la cámara son tablas sin funciones ni metatablas guardadas en `State.<escena>`, para que la recarga en vivo funcione. Los enemigos se despachan por `e.behavior` (la IA de su personaje) contra el registro de `core/kit/entities/enemies/init.lua`; `e.kind` es el id del personaje. Nunca pongas `setmetatable` en una instancia.
- **Personajes a partir de datos:** un enemigo nuevo con una IA existente es SOLO datos (editor de personajes): nada de código. Las IA no tienen números fijos: todo sale de `e.<stat>` (personaje + valores por defecto de la IA). Combate (vida, puntos, daño, visión, tiempos) en `stats`; movimiento (velocidad, gravedad...) en `data/physics/<id>.json` por vista.
- **Herencia:** `local Hija = class.new(Base)`. La hija declara solo los `stats` (y `physics`) que cambian y sobrescribe métodos. Para llamar a la base: `Hija.super.metodo(e, ...)`. Para una IA nueva: un archivo en `core/kit/entities/enemies/` con `stats`, `physics`, `pose(e)` y `update`; registrarla en `behaviors` de `init.lua`; describirla en `assets/behaviors.json` (docs/tecnica/ia-enemigos.md, sección 5.2).
- **Input:** solo `game/controls.lua` (normalmente, la del kit: `core/kit/game/controls.lua`) lee `input.*`. El jugador recibe la intención (así se pueden añadir IA, demos o replays). Cada jugador tiene su fuente (`State.stats.players[slot].source`): Usagi junta todos los mandos en las mismas acciones, así que con varios jugadores cada uno usa una mitad del teclado (`input.key_*`) o, con el parche, su mando.
- **Varios jugadores:** `State.level.players` (cuerpos con `slot` y `out`), nunca un único `player`. Los enemigos reciben en `ctx.player` el jugador activo más cercano (lo pone `Enemies.update_all` a partir de `ctx.players`); `Debug.draw` recibe `players`. La cámara sigue `Group.box(players)`. Configuración en `data/game.json` (`players.max`, `friendly_fire`, `shared_lives`; el nivel puede cambiar `friendly_fire`). Ver docs/tecnica/varios-jugadores.md. El registro de movimientos está en `p.state` (`idle/run/jump/fall/crouch`, o `idle/walk` en vista desde arriba), `p.facing`, `p.aim_x/aim_y` y `p.did.{jumped, landed, shot, hurt}`, que solo vale para el frame actual.
- **Cámara:** Usagi no tiene transformaciones. Todo lo del mundo se dibuja con `Camera.sx(cam, x)` y `Camera.sy(cam, y)`, y el HUD con coordenadas de pantalla directas. Para no dibujar lo que queda fuera de pantalla: `Camera.is_visible`.
- **Parallax:** las capas son constantes del módulo de la escena, no van en `State`. Se dibujan de la más lejana a la más cercana antes del mundo. `factor` 0 = fija y 1 = se mueve con el mundo.
- **Dificultad:** nunca escribas `if difficulty == "hard"` en la lógica. Añade un multiplicador o un parámetro al preset de `core/kit/game/difficulty.lua`. Los stats fijos se escalan al crear el enemigo (`Enemies.spawn`); lo que se decide en cada frame se lee de `ctx.difficulty`. Las vidas NO están en los presets: son del personaje jugador, una por dificultad (`"lives": {"easy", "normal", "hard"}`).
- **Datos persistentes y de la partida:** `State.save` (`usagi.save` y `usagi.load`) para el récord; `State.stats` para la partida en curso (la crea la escena de juego con `PlayerStats.ensure(members)`; el título la pone a `nil` al empezar).
- Para añadir una escena: la genérica, en `core/kit/scenes/x.lua`; la de un solo juego, en `games/<juego>/src/scenes/x.lua`. Regístrala en la tabla `scenes` del `main.lua` del juego.
- Sonidos: el código los pide con `sfx.play("<nombre>")` (si el archivo no existe, no suena nada). Los de partida son propios (`tools/gen-sfx.py`, lista en `SOUNDS`); un `sfx.play` con un nombre nuevo se añade allí (docs/tecnica/sonidos.md).
- `game_id = com.jlcampana.usagicore` (en `src/usagi.conf`) determina dónde se guarda la partida. No lo cambies sin motivo, porque se perderían las partidas guardadas.

Estructura de un proyecto Usagi (la carpeta `src/` de cada juego):

```
main.lua       -- obligatorio: punto de entrada
usagi.conf     -- configuración (recomendado)
sprites.png    -- hoja única de sprites (celdas de 16x16 por defecto; Usagi admite 8192px por eje, pero en Android
               --   más de 4096 no se dibuja: el empaquetador la deja en 4096 como mucho, spritelib.MAX_SIDE)
palette.png    -- paleta personalizada (1 píxel por color, orden row-major)
font.png       -- fuente personalizada (generada con `usagi font bake`)
*.lua          -- módulos cargados con require
data/          -- JSON/texto: usagi.read_json("x.json"), usagi.read_text("x.txt")
sfx/           -- .wav; el nombre del archivo sin extensión es el nombre del sfx
music/         -- .ogg (recomendado) / .mp3 / .wav / .flac
shaders/       -- <name>.fs (GLSL 330, escritorio) + <name>_es.fs (GLSL ES 100, web/RPi)
```


## Reglas y convenciones obligatorias (Usagi)

- **Callbacks globales:** `_init()` (al arrancar y en Reset, no en recarga en vivo), `_update(dt)`, `_draw(dt)`.
- **Estado compatible con la recarga en vivo:** todo el estado mutable va en un global `State` asignado **solo dentro de `_init`**. Nunca uses `local State` a nivel de archivo, porque se reinicia en cada guardado. Las constantes van en `local` de archivo. `State` debe contener **solo datos** (números, strings, booleanos y tablas de esos tipos). No guardes ahí funciones ni objetos con metatablas, porque la recarga en vivo no los actualiza. El comportamiento va en funciones fuera de `State` (`docs/tecnica/usagi/book/recipes/advanced-state.md`).
- **Escenas:** usa el patrón del libro (`docs/tecnica/usagi/book/recipes/scenes.md`). Una tabla `local scenes = { key = require("scenes.x") }` y un global `SwitchScene(key)` que guarda `State.pending_scene`. El cambio se aplica al inicio de `_update`, llamando a `close()` e `init()` opcionales de cada escena. Cada escena es un módulo con `update(dt)` y `draw()`.
- **Estilo:** 2 espacios; `snake_case` para locales, funciones y campos; `SCREAMING_SNAKE_CASE` para constantes de archivo; los globales entre frames van en `Capitalized` (`State`, `Player = require("player")`). Una asignación global en minúsculas es un error (el lint `lowercase-global` la marca).
- **Carga de código:** solo `require "mod"` (o `"carpeta.mod"`). Nunca uses `loadfile`, `dofile` ni `io`, porque fallan en web y en los builds exportados.
- **Índices desde 1:** `gfx.spr(1, ...)` es el sprite de arriba a la izquierda; los colores son slots `1..16` (`gfx.COLOR_BLACK = 1`, `gfx.COLOR_RED = 9`). El slot 0 es `gfx.COLOR_TRUE_WHITE` y un índice fuera de rango se dibuja en magenta.
- **Variantes `_ex`:** todos sus argumentos son obligatorios (`spr_ex` 8, `sspr_ex` 13). Usa `gfx.COLOR_TRUE_WHITE` como tinte neutro (`COLOR_WHITE` es cálido). Para escalar sprites se usa `sspr_ex`.
- **Operadores compuestos** (`+=`, `-=`, `*=`, `/=`, `%=`): solo funcionan como sentencia al inicio de línea. No sirven dentro de `if ... then x += 1 end` (ahí hay que escribirlo en forma larga), y el lado izquierdo se evalúa dos veces.
- **Entrada:** usa acciones abstractas (`input.pressed/held/released` con `LEFT/RIGHT/UP/DOWN/BTN1/BTN2/BTN3`). `input.key_*` queda solo para atajos de desarrollo, porque ignora el remapeo y el gamepad.
- **Guardado:** `usagi.save(t)` / `usagi.load()` requieren `game_id` en la config. Las claves de las tablas deben ser todas strings o un array denso `1..n`, sin funciones, NaN ni ciclos.
- **Rendimiento:** evita `gfx.get_px` (cuesta ~10%, sobre todo en web). Para colisiones o niveles con datos de píxeles, usa `gfx.get_spr_px`.
- **Depuración:** `print(usagi.dump(t))`, `assert`, `error` (en dev muestra el overlay de error) y `usagi.IS_DEV` para el código solo de desarrollo.

## Configuración (`usagi.conf`, formato `key = value`)

`name`, `game_id` (reverse-DNS), `icon` (índice de tile), `game_width` (320), `game_height` (180), `sprite_size` (16), `pixel_perfect` (false), `pause_menu` (true), `initial_fullscreen` (false), `gif_length` (5).
Los comentarios `-- key = value` desde la primera línea de `main.lua` tienen prioridad sobre `usagi.conf`. `_config()` está obsoleto. La configuración solo se lee al arrancar: tras cambiarla hay que reiniciar.

## Módulos de la API (resumen; firmas completas en `docs/tecnica/usagi/usagi-reference.md` › Cheatsheet)

- `gfx`: clear, text/text_ex, rect/rect_fill/rect_ex, circ/circ_fill/circ_ex, line/line_ex, tri/tri_fill, px, get_px, spr/spr_ex, get_spr_px, sspr/sspr_ex, shader_set, shader_uniform. Todas aceptan un `alpha?` opcional al final.
- `input`: acciones, ratón (`mouse`, `mouse_pressed`, `mouse_scroll`…), teclado directo, `mapping_for`, `last_source`.
- `sfx`: play, play_ex(name, vol, pitch, pan), stop, stop_all, is_playing (8 voces por sfx).
- `music`: play, loop, stop, play_ex(name, vol, pitch, pan, loop), mutate. Solo suena una pista a la vez.
- `effect`: hitstop, screen_shake, flash, slow_mo, stop.
- `util`: clamp, sign, round, approach, lerp, wrap, flash, remap, vec_*, point_in_*, *_overlap, ease.*. Los vectores son `{x,y}`, los rectángulos `{x,y,w,h}` y los círculos `{x,y,r}`.
- `usagi`: GAME_W/H, SPRITE_SIZE, PLATFORM, IS_DEV/IS_RELEASE, elapsed, measure_text, save/load, read_json/read_text, to_json, dump, menu_item (máx. 3), clear_menu_items, toggle_fullscreen, is_fullscreen, quit.

## Límites del motor (no-objetivos)

Sin móvil ni VR, una sola hoja de sprites, 3 botones de acción y sin lectura directa de sticks ni gatillos. Si el juego necesita más, la salida es `usagi loveify` (Love2D).

## Historial de versiones (`docs/tecnica/usagi/usagi-changelog.md`)

El motor nació en abril de 2026 y cambia rápido. El código antiguo (de internet o de memoria) puede usar API retiradas. **No uses estos nombres antiguos:**

| Antiguo (eliminado) | Actual | Desde |
|---|---|---|
| `input.CONFIRM` / `input.CANCEL` | `input.BTN1` / `input.BTN2` | v0.2.0 |
| `_config().title` | `name` | v0.4.0 |
| `input.down` / `input.mouse_down` | `input.held` / `input.mouse_held` | v0.5.0 |
| Colores 0..15 (`gfx.clear(0)`) | Slots 1..16 o constantes `gfx.COLOR_*` | v0.8.0 |
| `spr_ex`/`sspr_ex` sin rotation/tint/alpha | Con los 3 argumentos finales obligatorios | v0.8.0 |
| `gfx.pixel`, `gfx.px(x,y)` como lector, `gfx.spr_px` | `gfx.px(x,y,color)`, `gfx.get_px`, `gfx.get_spr_px` | v1.0.0 |
| `gfx.text_ex` sin alpha | `alpha` obligatorio; `spacing` opcional (v1.3.3) | v1.0.0 |
| `function _config() return {...} end` | `usagi.conf` o frontmatter (`_config` está obsoleto) | v1.3.0 |

Detalles que solo aparecen en el changelog:
- `dt` está limitado a un máximo de 0.1 s, para evitar saltos al volver de una suspensión o de una pestaña inactiva (v1.2.0).
- `gfx.text` / `gfx.text_ex` aceptan cualquier valor como texto (v1.3.0).
- El motor avisa si un `require` usa una capitalización distinta a la del disco. Respeta siempre las mayúsculas y minúsculas exactas (v1.3.0).
- El menú de pausa permite rotar el juego en pasos de 90°. Es una opción del jugador (v1.3.0).
- La librería estándar `debug` está disponible (`debug.traceback`, `debug.getinfo`) (v1.1.0).
- En los builds web, `?verbose=1` en la URL activa el diagnóstico en la consola (v1.1.1).
- El grabador de GIF solo funciona en `usagi dev` y se desactiva en resoluciones superiores a 720p.
- **Reset (F5 / Ctrl+R / Reset Game) reconstruye la VM de Lua entera.** No sobreviven los globales, `package.loaded` ni ningún estado fuera de `_init`. Está confirmado en el código (`src/session.rs`, `reset_game`, issue #44). La sección "Reset" de `docs/tecnica/usagi/usagi-reference.md` está desactualizada en este punto, porque dice que la VM no se destruye. En cambio, la recarga al guardar sí conserva los globales.

## Ejemplos de referencia

- https://codeberg.org/brettchalupa/usagi/src/branch/main/examples
- Bomberfrog (shmup completo): https://github.com/brettchalupa/bomberfrog/tree/alpha.1
- SokoWorld (puzzle con guardado): https://github.com/brettchalupa/sokoworld
