-- Punto de enganche de la entrada (docs/tecnica/kit.md): el kit lee los controles
-- con require("game.controls"). Este juego usa los del kit tal cual; para
-- cambiarlos, copia core/kit/game/controls.lua aquí y edítalo. Las pruebas
-- del juego sustituyen este archivo por un bot (tests/game/bot_controls.lua).
return require("core.kit.game.controls")
