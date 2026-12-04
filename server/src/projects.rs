//! Los proyectos en disco: games/<proyecto>/ es un juego del kit.
//!
//!   games/<p>/assets/elements.json      catálogo de baldosas y objetos
//!   games/<p>/assets/tiles/*.png        sus dibujos
//!   games/<p>/src/usagi.conf            nombre, game_id, tamaño de pantalla
//!   games/<p>/src/data/game.json        título, jugadores, música...
//!   games/<p>/src/data/characters/      personajes (jugador y enemigos)
//!   games/<p>/src/data/anims/           animaciones empaquetadas (celdas de sprites.png)
//!   games/<p>/assets/anims/             animaciones de cada sprite (de qué imágenes)
//!   games/<p>/assets/behaviors.json     comportamientos y sus stats (para el editor de personajes)
//!   games/<p>/src/data/levels/          niveles + index.json
//!
//! Un proyecto nuevo es una copia de plantillas/<plantilla>/.

use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{Context, Result, anyhow, bail};
use serde::Serialize;
use serde_json::{Map, Value, json};

/// La plantilla por defecto de los proyectos nuevos (plataformas, 640x360).
/// Las demás: plantillas/arriba (vista desde arriba) y plantillas/naves
/// (matamarcianos, autoscroll).
pub const TEMPLATE: &str = "plataformas";

/// Las plantillas que hay (carpetas de plantillas/ con un juego dentro).
pub fn templates(root: &Path) -> Vec<String> {
    let mut out: Vec<String> = fs::read_dir(root.join("plantillas"))
        .map(|rd| {
            rd.flatten()
                .map(|e| e.file_name().to_string_lossy().to_string())
                .filter(|n| valid_name(n) && root.join("plantillas").join(n).join("src/main.lua").is_file())
                .collect()
        })
        .unwrap_or_default();
    out.sort();
    out
}

/// Nombres de carpeta y de nivel: minúsculas, números y _, empezando por letra.
pub fn valid_name(s: &str) -> bool {
    let mut chars = s.chars();
    matches!(chars.next(), Some(c) if c.is_ascii_lowercase())
        && chars.all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_')
        && s.len() <= 40
}

fn check(name: &str, what: &str) -> Result<()> {
    if valid_name(name) {
        Ok(())
    } else {
        bail!("{what} no válido: {name:?} (minúsculas, números y _, empezando por una letra)")
    }
}

pub fn game_dir(root: &Path, name: &str) -> Result<PathBuf> {
    check(name, "nombre de proyecto")?;
    let dir = root.join("games").join(name);
    if !dir.join("src/main.lua").is_file() {
        bail!("no existe el proyecto {name}");
    }
    Ok(dir)
}

pub fn read_json(path: &Path) -> Result<Value> {
    let text = fs::read_to_string(path).with_context(|| format!("leyendo {}", path.display()))?;
    serde_json::from_str(&text).with_context(|| format!("{} no es JSON válido", path.display()))
}

/// Escribe JSON con sangría de 2 (como las herramientas de Python), de forma
/// segura: primero a un temporal y luego lo renombra.
pub fn write_json(path: &Path, value: &Value) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut text = serde_json::to_string_pretty(value)?;
    text.push('\n');
    let tmp = path.with_extension("json.tmp");
    fs::write(&tmp, text)?;
    fs::rename(&tmp, path)?;
    Ok(())
}

/// usagi.conf: `clave = valor` por línea.
fn read_conf(path: &Path) -> Map<String, Value> {
    let mut out = Map::new();
    for line in fs::read_to_string(path).unwrap_or_default().lines() {
        let line = line.trim();
        if line.starts_with('#') || line.starts_with("--") {
            continue;
        }
        if let Some((k, v)) = line.split_once('=') {
            let v = v.trim();
            let value = v.parse::<i64>().map(Value::from).unwrap_or_else(|_| Value::from(v));
            out.insert(k.trim().to_string(), value);
        }
    }
    out
}

/// Cambia (o añade) claves de usagi.conf sin tocar el resto.
fn set_conf(path: &Path, changes: &[(&str, String)]) -> Result<()> {
    let text = fs::read_to_string(path)?;
    let mut lines: Vec<String> = text.lines().map(String::from).collect();
    for (key, value) in changes {
        let new = format!("{key} = {value}");
        match lines
            .iter_mut()
            .find(|l| l.split_once('=').is_some_and(|(k, _)| k.trim() == *key))
        {
            Some(l) => *l = new,
            None => lines.push(new),
        }
    }
    fs::write(path, lines.join("\n") + "\n")?;
    Ok(())
}

#[derive(Serialize)]
pub struct Summary {
    pub name: String,
    pub title: String,
}

pub fn list(root: &Path) -> Result<Vec<Summary>> {
    let mut out = Vec::new();
    for entry in fs::read_dir(root.join("games"))? {
        let entry = entry?;
        let name = entry.file_name().to_string_lossy().to_string();
        if !valid_name(&name) || !entry.path().join("src/main.lua").is_file() {
            continue;
        }
        out.push(Summary { title: title_of(&entry.path()), name });
    }
    out.sort_by(|a, b| a.name.cmp(&b.name));
    Ok(out)
}

fn title_of(dir: &Path) -> String {
    read_json(&dir.join("src/data/game.json"))
        .ok()
        .and_then(|g| g.pointer("/info/title").and_then(Value::as_str).map(String::from))
        .or_else(|| read_conf(&dir.join("src/usagi.conf")).get("name").and_then(Value::as_str).map(String::from))
        .unwrap_or_default()
}

/// Copia una carpeta entera (sin la copia de core/, que pone tools/sync-core.sh).
fn copy_dir(from: &Path, to: &Path) -> Result<()> {
    fs::create_dir_all(to)?;
    for entry in fs::read_dir(from)? {
        let entry = entry?;
        let name = entry.file_name();
        let (src, dst) = (entry.path(), to.join(&name));
        if entry.file_type()?.is_dir() {
            if src.ends_with("src/core") {
                continue;
            }
            copy_dir(&src, &dst)?;
        } else {
            fs::copy(&src, &dst)?;
        }
    }
    Ok(())
}

pub fn create(root: &Path, name: &str, title: &str, template: Option<&str>) -> Result<Summary> {
    check(name, "nombre de proyecto")?;
    let title = title.trim();
    if title.is_empty() || title.chars().count() > 60 || title.contains(['\n', '\r']) {
        bail!("el título debe tener entre 1 y 60 letras, en una línea");
    }
    let dir = root.join("games").join(name);
    if dir.exists() {
        bail!("ya existe games/{name}/");
    }
    let template = template.unwrap_or(TEMPLATE);
    check(template, "nombre de plantilla")?;
    let template = root.join("plantillas").join(template);
    if !template.join("src/main.lua").is_file() {
        bail!("falta la plantilla {}", template.display());
    }
    copy_dir(&template, &dir)?;

    set_conf(
        &dir.join("src/usagi.conf"),
        &[("name", title.to_string()), ("game_id", format!("com.gamefrootclon.{}", name.replace('_', "")))],
    )?;
    let game_path = dir.join("src/data/game.json");
    let mut game = read_json(&game_path)?;
    game["info"]["title"] = Value::from(title.to_uppercase());
    write_json(&game_path, &game)?;
    Ok(Summary { name: name.to_string(), title: title.to_uppercase() })
}

/// Lee los JSON de una carpeta (sin index.json): {id: datos}.
fn read_folder(dir: &Path) -> Result<Map<String, Value>> {
    let mut out = Map::new();
    let Ok(entries) = fs::read_dir(dir) else { return Ok(out) };
    let mut paths: Vec<PathBuf> = entries.filter_map(|e| e.ok().map(|e| e.path())).collect();
    paths.sort();
    for p in paths {
        let stem = p.file_stem().unwrap_or_default().to_string_lossy().to_string();
        if p.extension().is_some_and(|e| e == "json") && stem != "index" {
            out.insert(stem, read_json(&p)?);
        }
    }
    Ok(out)
}

pub fn level_names(dir: &Path) -> Result<Vec<String>> {
    let index = read_json(&dir.join("src/data/levels/index.json")).unwrap_or(json!({"levels": []}));
    Ok(index["levels"]
        .as_array()
        .map(|a| a.iter().filter_map(|v| v.as_str().map(String::from)).collect())
        .unwrap_or_default())
}

/// Todo lo que necesita el editor para un proyecto.
pub fn load(root: &Path, name: &str) -> Result<Value> {
    let dir = game_dir(root, name)?;
    let conf = read_conf(&dir.join("src/usagi.conf"));
    Ok(json!({
        "name": name,
        "title": title_of(&dir),
        "screen": {
            "w": conf.get("game_width").cloned().unwrap_or(json!(320)),
            "h": conf.get("game_height").cloned().unwrap_or(json!(180)),
        },
        "sprite_size": conf.get("sprite_size").cloned().unwrap_or(json!(16)),
        "game": read_json(&dir.join("src/data/game.json"))?,
        "elements": read_json(&dir.join("assets/elements.json"))?,
        "characters": read_folder(&dir.join("src/data/characters"))?,
        "anims": read_folder(&dir.join("src/data/anims"))?,
        "physics": read_folder(&dir.join("src/data/physics"))?,
        "sprites": read_folder(&dir.join("assets/anims"))?,
        "behaviors": read_json(&dir.join("assets/behaviors.json"))
            .ok()
            .and_then(|b| b.get("behaviors").cloned())
            .unwrap_or(json!({})),
        "music": crate::files::music(&dir),
        "sounds": crate::files::sounds(&dir),
        "levels": level_names(&dir)?,
    }))
}

fn level_path(root: &Path, project: &str, level: &str) -> Result<PathBuf> {
    check(level, "nombre de nivel")?;
    Ok(game_dir(root, project)?.join("src/data/levels").join(format!("{level}.json")))
}

pub fn get_level(root: &Path, project: &str, level: &str) -> Result<Value> {
    let path = level_path(root, project, level)?;
    if !path.is_file() {
        bail!("no existe el nivel {level}");
    }
    read_json(&path)
}

/// Comprobaciones mínimas antes de escribir un nivel: que el juego lo pueda cargar.
fn validate_level(level: &Value) -> Result<()> {
    let obj = level.as_object().ok_or_else(|| anyhow!("el nivel debe ser un objeto"))?;
    for key in ["width", "height", "tile_size"] {
        let n = obj.get(key).and_then(Value::as_u64).ok_or_else(|| anyhow!("falta {key}"))?;
        if n == 0 || n > 2000 {
            bail!("{key} fuera de rango: {n}");
        }
    }
    for key in ["tiles", "objects"] {
        if !obj.get(key).is_some_and(Value::is_array) {
            bail!("falta la lista {key}");
        }
    }
    // Un inicio por jugador: el 1 (sin "slot") es obligatorio; los demás (2..4), opcionales.
    let mut slots: Vec<u64> = obj["objects"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|o| o["type"] == "player")
        .map(|o| o["slot"].as_u64().unwrap_or(1))
        .collect();
    let firsts = slots.iter().filter(|&&s| s == 1).count();
    if firsts != 1 {
        bail!("el nivel necesita exactamente un inicio del jugador (tiene {firsts})");
    }
    slots.sort_unstable();
    if slots.windows(2).any(|w| w[0] == w[1]) || slots.iter().any(|&s| s > 4) {
        bail!("cada jugador (del 1 al 4) tiene un solo inicio");
    }
    Ok(())
}

pub fn put_level(root: &Path, project: &str, level: &str, data: &Value) -> Result<()> {
    validate_level(data)?;
    let path = level_path(root, project, level)?;
    let existed = path.is_file();
    write_json(&path, data)?;
    if !existed {
        let dir = game_dir(root, project)?;
        let mut names = level_names(&dir)?;
        names.push(level.to_string());
        write_json(&dir.join("src/data/levels/index.json"), &json!({"levels": names}))?;
    }
    Ok(())
}

/// Borra un nivel: lo quita del índice y de los "next" de los demás (que pasan
/// a terminar el juego). No se borra el último que queda.
pub fn delete_level(root: &Path, project: &str, level: &str) -> Result<()> {
    let path = level_path(root, project, level)?;
    let dir = game_dir(root, project)?;
    let names = level_names(&dir)?;
    if !path.is_file() {
        bail!("no existe el nivel {level}");
    }
    if names.len() <= 1 {
        bail!("es el único nivel del juego: no se puede borrar");
    }
    fs::remove_file(&path)?;
    let rest: Vec<String> = names.into_iter().filter(|n| n != level).collect();
    for other in &rest {
        let p = level_path(root, project, other)?;
        let Ok(mut data) = read_json(&p) else { continue };
        if data.get("next").and_then(Value::as_str) == Some(level) {
            data.as_object_mut().map(|o| o.remove("next"));
            write_json(&p, &data)?;
        }
    }
    write_json(&dir.join("src/data/levels/index.json"), &json!({"levels": rest}))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nombres() {
        assert!(valid_name("nivel1"));
        assert!(valid_name("mi_juego"));
        assert!(!valid_name("1nivel"));
        assert!(!valid_name("Mi"));
        assert!(!valid_name("../x"));
        assert!(!valid_name(""));
        assert!(!valid_name(&"a".repeat(41)));
    }

    fn nivel(objects: Value) -> Value {
        json!({"width": 10, "height": 6, "tile_size": 32, "tiles": [], "objects": objects})
    }

    #[test]
    fn un_solo_inicio_del_jugador() {
        assert!(validate_level(&nivel(json!([{"type": "player", "x": 1, "y": 1}]))).is_ok());
        assert!(validate_level(&nivel(json!([]))).is_err());
        let dos = json!([{"type": "player", "x": 1, "y": 1}, {"type": "player", "x": 2, "y": 1}]);
        assert!(validate_level(&nivel(dos)).is_err());
        let con_jugador_2 = json!([{"type": "player", "x": 1, "y": 1}, {"type": "player", "slot": 2, "x": 2, "y": 1}]);
        assert!(validate_level(&nivel(con_jugador_2)).is_ok());
        let dos_2 = json!([{"type": "player", "x": 1, "y": 1}, {"type": "player", "slot": 2, "x": 2, "y": 1},
                           {"type": "player", "slot": 2, "x": 3, "y": 1}]);
        assert!(validate_level(&nivel(dos_2)).is_err());
    }

    #[test]
    fn tamanos_fuera_de_rango() {
        let mut lv = nivel(json!([{"type": "player", "x": 1, "y": 1}]));
        lv["width"] = json!(0);
        assert!(validate_level(&lv).is_err());
        lv["width"] = json!(5000);
        assert!(validate_level(&lv).is_err());
    }

    #[test]
    fn borrar_niveles() {
        let root = std::env::temp_dir().join(format!("gfc-niveles-{}", std::process::id()));
        let dir = root.join("games/juego");
        fs::create_dir_all(dir.join("src/data/levels")).unwrap();
        fs::write(dir.join("src/main.lua"), "").unwrap();
        let mut uno = nivel(json!([{"type": "player", "x": 1, "y": 1}]));
        put_level(&root, "juego", "uno", &uno).unwrap();
        uno["next"] = json!("dos");
        put_level(&root, "juego", "tres", &uno).unwrap();
        put_level(&root, "juego", "dos", &nivel(json!([{"type": "player", "x": 1, "y": 1}]))).unwrap();
        delete_level(&root, "juego", "dos").unwrap();
        assert_eq!(level_names(&dir).unwrap(), ["uno", "tres"]);
        assert!(get_level(&root, "juego", "dos").is_err());
        assert!(get_level(&root, "juego", "tres").unwrap().get("next").is_none());
        delete_level(&root, "juego", "uno").unwrap();
        assert!(delete_level(&root, "juego", "tres").is_err(), "el último no se borra");
        fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn conf_cambia_y_anade() {
        let dir = std::env::temp_dir().join(format!("gfc-test-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let p = dir.join("usagi.conf");
        fs::write(&p, "# comentario\nname = Viejo\ngame_width = 640\n").unwrap();
        set_conf(&p, &[("name", "Nuevo".into()), ("game_id", "com.x.y".into())]).unwrap();
        let c = read_conf(&p);
        assert_eq!(c["name"], "Nuevo");
        assert_eq!(c["game_id"], "com.x.y");
        assert_eq!(c["game_width"], 640);
        fs::remove_dir_all(&dir).unwrap();
    }
}
