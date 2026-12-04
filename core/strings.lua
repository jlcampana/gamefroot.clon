-- Los textos del core y del kit, en cada idioma (core/i18n.lua: I18n.t).
-- Clave -> { idioma = texto }. {nombre} se cambia por un valor:
-- I18n.t("best", { n = 100 }) -> "Récord: 100".
--
-- Un juego puede cambiar cualquiera en data/strings.json (el mismo formato).
-- Para añadir un idioma: su texto en cada clave (tests/sync/check_i18n.py
-- avisa de lo que falta) y su nombre en LANG_NAMES (core/i18n.lua).
-- En japonés, kana con espacios entre palabras (como en los juegos para
-- niños): las fuentes de píxeles no traen todos los kanji.

return {
  -- Título
  new_game = { es = "Nueva partida", en = "New game", ja = "はじめから" },
  continue = { es = "Continuar: {name}", en = "Continue: {name}", ja = "つづきから: {name}" },
  world = { es = "Mundo: {name}", en = "World: {name}", ja = "ワールド: {name}" },
  best = { es = "Récord: {n}", en = "Best: {n}", ja = "ハイスコア: {n}" },
  difficulty = { es = "Dificultad: < {name} >", en = "Difficulty: < {name} >", ja = "むずかしさ: < {name} >" },
  language = { es = "Idioma: < {name} >", en = "Language: < {name} >", ja = "ことば: < {name} >" },
  press_start = { es = "{btn}: empezar", en = "{btn}: start", ja = "{btn}: スタート" },
  diff_easy = { es = "FÁCIL", en = "EASY", ja = "やさしい" },
  diff_normal = { es = "NORMAL", en = "NORMAL", ja = "ふつう" },
  diff_hard = { es = "DIFÍCIL", en = "HARD", ja = "むずかしい" },

  -- Menú de pausa (core/kit/game/pause.lua)
  pause_title = { es = "PAUSA", en = "PAUSE", ja = "ポーズ" },
  pause_continue = { es = "Continuar", en = "Continue", ja = "つづける" },
  pause_music = { es = "Música: < {n} >", en = "Music: < {n} >", ja = "おんがく: < {n} >" },
  pause_to_title = { es = "Volver al título", en = "Back to title", ja = "タイトルへ もどる" },
  pause_help = { es = "arriba/abajo: elegir   izquierda/derecha: cambiar   saltar: aceptar",
                 en = "up/down: choose   left/right: change   jump: accept",
                 ja = "うえ/した: えらぶ   ひだり/みぎ: かえる   ジャンプ: けってい" },

  -- Resultado y créditos
  stage_clear = { es = "¡NIVEL SUPERADO!", en = "STAGE CLEAR!", ja = "ステージクリア!" },
  game_over = { es = "GAME OVER", en = "GAME OVER", ja = "ゲームオーバー" },
  score = { es = "Puntos: {n}", en = "Score: {n}", ja = "スコア: {n}" },
  back_to_title = { es = "{btn}: volver al título", en = "{btn}: back to title", ja = "{btn}: タイトルへ" },
  credits_next = { es = "{btn}: seguir", en = "{btn}: continue", ja = "{btn}: つぎへ" },
  the_end = { es = "FIN", en = "THE END", ja = "おわり" },
  player_short = { es = "J{n}", en = "P{n}", ja = "P{n}" },

  -- Marcador y avisos
  hud_score = { es = "PUNTOS", en = "SCORE", ja = "スコア" },
  hud_bombs = { es = "BOMBAS {n}", en = "BOMBS {n}", ja = "ボム {n}" },
  hud_power = { es = "ARMA {n}/{max}", en = "POWER {n}/{max}", ja = "パワー {n}/{max}" },
  hud_coins = { es = "MONEDAS {n}", en = "COINS {n}", ja = "コイン {n}" },
  notice_ration = { es = "RACIÓN ({n})", en = "RATION ({n})", ja = "レーション ({n})" },
  notice_power_max = { es = "ARMA AL MÁXIMO", en = "MAX POWER", ja = "パワー MAX" },
  notice_power = { es = "ARMA {n}", en = "POWER {n}", ja = "パワー {n}" },
  notice_bomb = { es = "BOMBA +1", en = "BOMB +1", ja = "ボム +1" },
  notice_saved = { es = "PARTIDA GUARDADA", en = "GAME SAVED", ja = "セーブ しました" },
  notice_checkpoint = { es = "PUNTO DE CONTROL", en = "CHECKPOINT", ja = "チェックポイント" },
  notice_equip = { es = "EQUIPA: {name}", en = "EQUIP: {name}", ja = "そうび: {name}" },
  notice_eat = { es = "RACIÓN: +1 VIDA", en = "RATION: +1 LIFE", ja = "レーション: ライフ +1" },
  notice_full_lives = { es = "YA TIENES TODAS LAS VIDAS", en = "YOUR LIVES ARE FULL", ja = "ライフは もう いっぱい" },
  notice_cant_use = { es = "ESO NO SE USA ASÍ", en = "YOU CAN'T USE THAT HERE", ja = "ここでは つかえない" },
  notice_nothing = { es = "NO LLEVAS NADA", en = "YOU HAVE NOTHING", ja = "なにも もっていない" },
  alarm_alert = { es = "¡ALERTA!", en = "ALERT!", ja = "アラート!" },
  alarm_evasion = { es = "EVASIÓN", en = "EVASION", ja = "エバージョン" },

  -- Mapa
  map_help = { es = "MAPA  mover: flechas  marca: saltar  color: disparar  cerrar: botón del mapa",
               en = "MAP  move: arrows  mark: jump  color: shoot  close: map button",
               ja = "マップ  いどう: やじるし  マーク: ジャンプ  いろ: ショット  とじる: マップ ボタン" },
  map_help_short = { es = "MAPA  (mover: flechas, cerrar: el botón del mapa)",
                     en = "MAP  (move: arrows, close: the map button)",
                     ja = "マップ  (いどう: やじるし、とじる: マップ ボタン)" },
  map_world = { es = "MAPA DEL MUNDO: {name}", en = "WORLD MAP: {name}", ja = "ワールド マップ: {name}" },
  map_rest = { es = "ARRIBA: descansar", en = "UP: rest", ja = "うえ: やすむ" },
  map_updated = { es = "MAPA ACTUALIZADO", en = "MAP UPDATED", ja = "マップを こうしん" },
  map_missing = { es = "Todavía no tienes el mapa de este nivel", en = "You don't have this level's map yet",
                  ja = "まだ この ステージの マップを もっていない" },

  -- Tienda e inventario
  shop_title = { es = "TIENDA", en = "SHOP", ja = "おみせ" },
  shop_coins = { es = "Monedas: {n}", en = "Coins: {n}", ja = "コイン: {n}" },
  shop_hint = { es = "ARRIBA: tienda", en = "UP: shop", ja = "うえ: おみせ" },
  shop_help = { es = "saltar: comprar   disparar: salir", en = "jump: buy   shoot: leave",
                ja = "ジャンプ: かう   ショット: でる" },
  shop_thanks = { es = "¡Gracias!", en = "Thank you!", ja = "ありがとう!" },
  shop_sold_out = { es = "agotado", en = "sold out", ja = "うりきれ" },
  shop_owned = { es = "ya lo tienes", en = "you already have it", ja = "もう もっている" },
  shop_no_coins = { es = "faltan monedas", en = "not enough coins", ja = "コインが たりない" },
  item_map = { es = "Mapa", en = "Map", ja = "マップ" },
  item_compass = { es = "Brújula", en = "Compass", ja = "コンパス" },
  item_life = { es = "Ración (+1 vida)", en = "Ration (+1 life)", ja = "レーション (ライフ +1)" },
  item_power = { es = "Mejora de arma", en = "Weapon upgrade", ja = "パワーアップ" },
  item_bomb = { es = "Bomba", en = "Bomb", ja = "ボム" },
  inv_title = { es = "EQUIPO", en = "ITEM", ja = "そうび" },
  notice_ration_used = { es = "RACIÓN USADA", en = "RATION USED", ja = "レーションを つかった" },
  inv_ration = { es = "Ración x{n}", en = "Ration x{n}", ja = "レーション x{n}" },
  inv_nothing = { es = "(nada)", en = "(nothing)", ja = "(なし)" },

  -- Controles y "¿Quién juega?"
  controls_keys1 = { es = "Teclado: flechas, saltar . disparar - y mapa ,", en = "Keyboard: arrows, jump . shoot - map ,",
                     ja = "キーボード: やじるし、ジャンプ . ショット - マップ ," },
  controls_keys2 = { es = "Teclado: W A S D, saltar F, disparar G y mapa H", en = "Keyboard: W A S D, jump F, shoot G, map H",
                     ja = "キーボード: W A S D、ジャンプ F、ショット G、マップ H" },
  controls_any = { es = "Teclado o mando", en = "Keyboard or gamepad", ja = "キーボード または コントローラー" },
  controls_pad = { es = "Mando {n}", en = "Gamepad {n}", ja = "コントローラー {n}" },
  join_title = { es = "¿QUIÉN JUEGA?", en = "WHO'S PLAYING?", ja = "だれが あそぶ?" },
  join_full = { es = "Ya están todos ({n} como máximo)", en = "Everyone is in ({n} at most)",
                ja = "もう いっぱい (さいだい {n}にん)" },
  join_split = { es = "Con varios jugadores, cada uno con su mitad del teclado (o su mando)",
                 en = "With several players, each one uses half of the keyboard (or a gamepad)",
                 ja = "ふたり いじょうは キーボードを はんぶんずつ (または コントローラー)" },
  join_press = { es = "J{n}: pulsa SALTAR para unirte", en = "P{n}: press JUMP to join", ja = "P{n}: ジャンプで さんか" },
  join_help1 = { es = "Saltar para unirse  -  izquierda/derecha: personaje", en = "Jump to join  -  left/right: character",
                 ja = "ジャンプで さんか  -  ひだり/みぎ: キャラクター" },
  join_help2 = { es = "Teclado derecha: flechas . -    Teclado izquierda: W A S D F G",
                 en = "Right keyboard: arrows . -    Left keyboard: W A S D F G",
                 ja = "みぎ キーボード: やじるし . -    ひだり キーボード: W A S D F G" },
  join_help3 = { es = "Un solo jugador: Z / X o el mando", en = "One player: Z / X or a gamepad",
                 ja = "ひとりで: Z / X または コントローラー" },
  join_start = { es = "J1: DISPARAR para empezar", en = "P1: SHOOT to start", ja = "P1: ショットで スタート" },
  join_locked = { es = "Ese personaje aún está bloqueado", en = "That character is still locked",
                  ja = "その キャラクターは まだ つかえない" },

  -- Elegir personaje (un jugador) y desbloquear (core/kit/game/unlocks.lua)
  choose_title = { es = "ELIGE PERSONAJE", en = "CHOOSE YOUR CHARACTER", ja = "キャラクターを えらぼう" },
  choose_help = { es = "Izquierda / derecha: cambiar", en = "Left / right: change", ja = "ひだり / みぎ: かえる" },
  locked_hint = { es = "Pásate el juego para desbloquearlo", en = "Beat the game to unlock it",
                  ja = "ゲームを クリアすると つかえる" },
  unlocked_new = { es = "¡Nuevo personaje: {name}!", en = "New character: {name}!", ja = "あたらしい キャラクター: {name}!" },
}
