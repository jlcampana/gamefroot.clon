# Idiomas (localización)

Un juego puede estar en varios idiomas: el jugador elige el suyo en la pantalla de título y se guarda. Se traduce **todo**:
- los textos del core (marcador, tienda, menús, resultado);
- los del juego (título, niveles, cinemáticas, créditos, objetos);
- y también los **recursos**: una imagen (un logotipo traducido, una ilustración distinta), un sonido (una voz) o una pista de música.

El código está en `core/i18n.lua`. Los textos del core, en `core/strings.lua`.

## 1. Qué idiomas tiene un juego

En `data/game.json`:

```json
"languages": { "default": "es", "available": ["es", "en", "ja"] }
```

- `default`: el de partida. Se usa cuando falta una traducción.
- `available`: los que se pueden elegir. Sin `languages`, el juego está solo en español y el título no enseña el selector.

En el título, la última fila del menú es **"Idioma: < Español >"**. Con ella elegida, izquierda y derecha cambian el idioma; con cualquier otra fila, cambian la dificultad. El idioma elegido va a `State.lang` y se guarda con la partida (`State.save.lang`).

## 2. Los textos

### Los del juego: el texto en cada idioma

Cualquier texto de los datos puede ser un texto suelto (el mismo en todos los idiomas) o una tabla con uno por idioma:

```json
{ "name": { "es": "El prado", "en": "The meadow", "ja": "そうげん" } }
```

`I18n.text(valor)` da el del idioma actual. Si falta, da el de partida; y si también falta ese, el primero que haya. Lo usan:

| Dónde | Campos |
|---|---|
| `game.json` | `info.title`, `info.credits` |
| un nivel | `name` |
| un mundo | `name` y el `name` de cada zona |
| una cinemática | `text` (de `say` y `title`) y `name` (de `portrait`) |
| `credits.json` | `text` de cada línea, `end` |
| `elements.json` | `label` de los objetos (avisos, tienda, inventario) |
| un personaje | `name` (pantalla "¿Quién juega?") |

### Los del core: claves

`I18n.t("best", { n = 100 })` busca la clave en `core/strings.lua` y cambia `{n}` por el valor:

```lua
best = { es = "Récord: {n}", en = "Best: {n}", ja = "ハイスコア: {n}" },
```

Un juego puede cambiar cualquiera con `data/strings.json`, en el mismo formato. Por ejemplo, `{"new_game": {"es": "¡A jugar!"}}`. Si una clave no existe, se ve la clave: así se nota lo que falta.

Los textos del modo debug (F1, F2) no se traducen: son para quien hace el juego.

## 3. Los recursos: una versión por idioma

Una imagen, un sonido o una pista puede tener una **versión por idioma**: el mismo nombre con `.<idioma>` al final. Si existe la del idioma actual, se usa esa; si no, la de siempre.

| Recurso | Ejemplo | Dónde se mira |
|---|---|---|
| imagen | `logo.en` en `assets/images.json` | `Cutscene.image`: el logotipo del título, los retratos, las ilustraciones |
| sonido | `src/sfx/voz.ja.wav` | el paso `sfx` de una cinemática y la acción `sfx` de un disparador |
| música | `src/music/titulo.en.ogg` | `Music.play`: título, niveles, cinemáticas, créditos |

Sirve para un logotipo con el nombre traducido, una ilustración distinta (o censurada) en un país, o una voz.

Lua no puede comprobar si un archivo existe, así que el empaquetador (`tools/spritelib.py`, `write_variants`) apunta en `src/data/variants.json` las versiones que encuentra en `src/sfx/` y `src/music/`. `I18n.asset("sfx", "voz")` las consulta. Las imágenes no lo necesitan: están en `data/images.json`.

## 4. Las letras

Cada idioma necesita letras que la fuente tenga. `tools/fonts.py` hornea, además del alfabeto latino, los alfabetos de los idiomas del juego (`LANG_SCRIPTS`):
- japonés: kana, kanji y signos;
- chino o coreano: sus alfabetos;
- ruso: cirílico;
- griego.

Las fuentes de píxeles no traen todos los kanji: DenkiChip, la de Kiko, hornea 1085 letras con el japonés, en una imagen de 512×192. Por eso los textos en japonés van **en kana con espacios entre palabras**, como en los juegos para niños, y solo con los kanji que tenga la fuente.

## 5. En los editores

**Qué idiomas tiene el juego**: editor de mundos, pestaña **Juego**, sección **Idiomas**. Ahí se eligen el idioma de partida y los que puede elegir el jugador.

Con más de un idioma, los editores enseñan arriba el selector **"Idioma: [Español]"**. Los textos que se traducen muestran y guardan el del idioma elegido:

| Editor | Textos |
|---|---|
| de cinemáticas | el nombre de la cinemática, el texto de **Decir** y de **Título**, el nombre de un **Retrato**; la vista previa se dibuja en ese idioma (y con la imagen `<nombre>.<idioma>` si la hay) |
| de niveles | el **Título** del nivel (Propiedades…) |
| de mundos | el nombre del mundo y de las zonas nuevas; en la pestaña Juego, el título del juego |
| de personajes | el nombre |

Al escribir un texto en otro idioma, el texto suelto pasa a ser `{"es": "...", "en": "..."}`: el que había se queda como el del idioma de partida. Con un solo idioma, todo sigue como siempre, con textos sueltos.

Las funciones están en `tools/spritelib.py`:
- `tr(valor)`: el texto que se ve, igual que `I18n.text`;
- `set_tr(valor, texto)`: el valor nuevo;
- `game_langs()`: los idiomas del juego;
- `EDIT_LANG`: el idioma que se edita.

El selector es `LangPicker`, en `tools/tkwidgets.py`. Los editores que solo enseñan nombres (los pinceles del editor de niveles, por ejemplo) los muestran con `tr`. La prueba de los editores (`tests/gui/cutscene_editor_smoke.py`) escribe un diálogo en inglés y comprueba que se guarda junto al español.

## 6. La prueba: `tests/sync/check_i18n.py`

La ejecuta `tests/run.sh`. Para cada juego comprueba dos cosas:
1. **Que no falte ninguna traducción.** Solo si el juego tiene más de un idioma: todo texto de la tabla de la sección 2 tiene que ser `{idioma: texto}` con todos los idiomas. Un texto suelto cuenta como sin traducir; para los nombres propios, se pone el mismo en cada idioma.
2. **Que todas las letras estén en la fuente.** Mira las de todos los textos (también los del core, en cada idioma del juego) en la fuente principal horneada (`src/font.png`, o la de Usagi). Avisa de cada letra que falte y de dónde se usa.

Los textos del core, los imprime `tests/sync/i18n_strings.lua`. `tests/lua/test_i18n.lua` prueba el módulo y que cada clave del core esté en español, inglés y japonés.

Para probar el juego en otro idioma con el bot: `"lang": "en"` en el escenario (`tests/game/harness.lua`).

## 7. Añadir un idioma

1. En `core/strings.lua`, su texto en cada clave. `test_i18n.lua` dice cuáles faltan si lo añades a su lista.
2. Su nombre en `I18n.LANG_NAMES` (`core/i18n.lua`) y en `LANG_NAMES` (`tools/spritelib.py`, los editores), como se escribe en ese idioma.
3. Si no usa el alfabeto latino, sus alfabetos en `LANG_SCRIPTS` (`tools/fonts.py`).
4. En el juego, añadirlo a `languages.available` y traducir sus textos. `check_i18n.py` dice cuáles.
