//! Archivos de un proyecto que el editor puede escribir o borrar
//! (PUT/DELETE /api/projects/{p}/file/{ruta}). Solo los de esta lista, y
//! comprobando que son lo que dicen ser:
//!
//!   assets/elements.json                catálogo de baldosas, decorados y objetos
//!   src/data/game.json                  título, música del título...
//!   src/data/characters/<c>.json        un personaje (se apunta solo en index.json)
//!   src/data/physics/<c>.json           su física
//!   assets/anims/<sprite>.json          las animaciones de un sprite
//!   assets/<carpeta>/<nombre>.png       dibujos: baldosas (tiles/), fotogramas...
//!   assets/music/<nombre>.<ext>         música: ogg, wav, mp3, xm, mod, s3m, it
//!   assets/sfx/<nombre>.json            parámetros del sintetizador de un sonido
//!   src/sfx/<nombre>.wav                cambiar un sonido del juego (no se borran:
//!                                       el juego los pide por su nombre)
//!
//! Las rutas generadas (src/sprites.png, assets/sprites/, src/data/anims/...)
//! no se tocan: las rehace tools/pack-sprites.py.

use std::fs;
use std::path::Path;

use anyhow::{Result, anyhow, bail};
use serde_json::{Value, json};

use crate::projects::{self, read_json, valid_name, write_json};

pub const MUSIC_EXTS: &[&str] = &["ogg", "wav", "mp3", "xm", "mod", "s3m", "it"];

/// Carpetas de assets/ que no son de dibujos que se suben.
const NOT_ART: &[&str] = &["sprites", "anims", "music", "sfx", "fonts", "licensed"];

const MAX_PNG: usize = 4 << 20;
const MAX_MUSIC: usize = 30 << 20;
const MAX_JSON: usize = 2 << 20;
const MAX_SOUND: usize = 5 << 20;
/// El tamaño máximo del cuerpo de una petición (la música es lo más grande).
pub const MAX_BODY: usize = MAX_MUSIC + 1024;

#[derive(Debug, PartialEq)]
pub enum Kind {
    /// Un JSON; `deletable`: se puede borrar (personajes, física, sprites).
    Json { deletable: bool },
    Png,
    Music,
    Sound,
}

fn stem_ext(file: &str) -> Option<(&str, &str)> {
    file.rsplit_once('.')
}

/// Qué es una ruta (relativa a games/<p>/), o error si no se puede tocar.
pub fn classify(rel: &str) -> Result<Kind> {
    let parts: Vec<&str> = rel.split('/').collect();
    let bad = || anyhow!("no se puede escribir {rel:?} desde el editor");
    let named = |file: &str, ext: &str| stem_ext(file).is_some_and(|(s, e)| e == ext && valid_name(s));
    match parts.as_slice() {
        ["assets", "elements.json"] | ["src", "data", "game.json"] => Ok(Kind::Json { deletable: false }),
        ["src", "data", "characters", f] if named(f, "json") && *f != "index.json" => {
            Ok(Kind::Json { deletable: true })
        }
        // Los parámetros del sintetizador de un sonido (tools/sfxlib.py).
        ["assets", "sfx", f] if named(f, "json") => Ok(Kind::Json { deletable: false }),
        ["src", "data", "physics", f] | ["assets", "anims", f] if named(f, "json") => {
            Ok(Kind::Json { deletable: true })
        }
        ["assets", "music", f] => match stem_ext(f) {
            Some((s, e)) if valid_name(s) && MUSIC_EXTS.contains(&e) => Ok(Kind::Music),
            _ => Err(bad()),
        },
        ["src", "sfx", f] if named(f, "wav") => Ok(Kind::Sound),
        ["assets", dir, f] if valid_name(dir) && !NOT_ART.contains(dir) && named(f, "png") => Ok(Kind::Png),
        _ => Err(bad()),
    }
}

/// Ancho y alto de un PNG (de su cabecera IHDR).
pub fn png_size(data: &[u8]) -> Result<(u32, u32)> {
    if data.len() < 24 || !data.starts_with(b"\x89PNG\r\n\x1a\n") || &data[12..16] != b"IHDR" {
        bail!("no es una imagen PNG");
    }
    let n = |i: usize| u32::from_be_bytes([data[i], data[i + 1], data[i + 2], data[i + 3]]);
    Ok((n(16), n(20)))
}

/// ¿Parece de verdad un archivo de música de ese tipo?
fn looks_like_music(ext: &str, d: &[u8]) -> bool {
    match ext {
        "ogg" => d.starts_with(b"OggS"),
        "wav" => d.len() > 12 && d.starts_with(b"RIFF") && &d[8..12] == b"WAVE",
        "mp3" => d.starts_with(b"ID3") || (d.len() > 1 && d[0] == 0xFF && d[1] & 0xE0 == 0xE0),
        "xm" => d.starts_with(b"Extended Module:"),
        "it" => d.starts_with(b"IMPM"),
        "s3m" => d.len() > 48 && &d[44..48] == b"SCRM",
        // Los .mod no tienen firma al principio (la llevan en el byte 1080).
        "mod" => d.len() > 1084,
        _ => false,
    }
}

fn write_atomic(path: &Path, data: &[u8]) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let tmp = path.with_extension("subiendo.tmp");
    fs::write(&tmp, data)?;
    fs::rename(&tmp, path)?;
    Ok(())
}

/// Lista de personajes de characters/index.json.
fn character_index(dir: &Path) -> Vec<String> {
    read_json(&dir.join("src/data/characters/index.json"))
        .ok()
        .and_then(|v| v["characters"].as_array().cloned())
        .map(|a| a.iter().filter_map(|v| v.as_str().map(String::from)).collect())
        .unwrap_or_default()
}

/// Comprobaciones de los JSON que lee el juego.
fn validate_json(rel: &str, v: &Value) -> Result<()> {
    if !v.is_object() {
        bail!("{rel} debe ser un objeto JSON");
    }
    if rel == "assets/elements.json" && !v["tile_size"].as_u64().is_some_and(|n| (8..=512).contains(&n)) {
        bail!("elements.json necesita un tile_size entre 8 y 512");
    }
    if rel.starts_with("src/data/characters/") {
        let t = v["type"].as_str().unwrap_or("");
        if t != "player" && t != "enemy" {
            bail!("un personaje es de tipo \"player\" o \"enemy\"");
        }
        if v["name"].as_str().is_none_or(|n| n.trim().is_empty()) {
            bail!("el personaje necesita un nombre");
        }
    }
    if rel.starts_with("assets/anims/") && !v["animations"].is_object() {
        bail!("un sprite necesita sus \"animations\"");
    }
    Ok(())
}

/// Escribe un archivo del proyecto. Devuelve un texto para el commit de la copia.
pub fn put(root: &Path, project: &str, rel: &str, data: &[u8]) -> Result<String> {
    let dir = projects::game_dir(root, project)?;
    let kind = classify(rel)?;
    let path = dir.join(rel);
    match kind {
        Kind::Json { .. } => {
            if data.len() > MAX_JSON {
                bail!("{rel} es demasiado grande");
            }
            let v: Value = serde_json::from_slice(data).map_err(|e| anyhow!("{rel} no es JSON válido: {e}"))?;
            validate_json(rel, &v)?;
            write_json(&path, &v)?;
            // Un personaje nuevo se apunta en el índice (el juego no puede listar carpetas).
            if let Some(id) = rel.strip_prefix("src/data/characters/").and_then(|f| f.strip_suffix(".json")) {
                let mut ids = character_index(&dir);
                if !ids.iter().any(|c| c == id) {
                    ids.push(id.to_string());
                    write_json(&dir.join("src/data/characters/index.json"), &json!({"characters": ids}))?;
                }
            }
        }
        Kind::Png => {
            if data.len() > MAX_PNG {
                bail!("la imagen pasa de {} MB", MAX_PNG >> 20);
            }
            let (w, h) = png_size(data)?;
            if w == 0 || h == 0 || w > 4096 || h > 4096 {
                bail!("la imagen mide {w}x{h}: como mucho 4096x4096");
            }
            write_atomic(&path, data)?;
        }
        Kind::Music => {
            let (stem, ext) = stem_ext(rel.rsplit('/').next().unwrap()).unwrap();
            if data.len() > MAX_MUSIC {
                bail!("la música pasa de {} MB", MAX_MUSIC >> 20);
            }
            if !looks_like_music(ext, data) {
                bail!("el archivo no parece un .{ext}");
            }
            // Una pista por nombre: si había otra con otra extensión, se quita
            // (Usagi no sabría cuál usar).
            remove_music_variants(&dir, stem, Some(ext))?;
            write_atomic(&path, data)?;
        }
        Kind::Sound => {
            if data.len() > MAX_SOUND {
                bail!("el sonido pasa de {} MB", MAX_SOUND >> 20);
            }
            if !looks_like_music("wav", data) {
                bail!("el sonido tiene que ser un .wav");
            }
            write_atomic(&path, data)?;
        }
    }
    Ok(format!("{project}: {rel}"))
}

/// Quita assets/music/<stem>.* (menos `keep`) y lo preparado en src/music/<stem>.*.
fn remove_music_variants(dir: &Path, stem: &str, keep: Option<&str>) -> Result<()> {
    for sub in ["assets/music", "src/music"] {
        let Ok(entries) = fs::read_dir(dir.join(sub)) else { continue };
        for e in entries.flatten() {
            let name = e.file_name().to_string_lossy().to_string();
            if let Some((s, x)) = stem_ext(&name)
                && s == stem
                && !(sub == "assets/music" && Some(x) == keep)
            {
                fs::remove_file(e.path())?;
            }
        }
    }
    Ok(())
}

/// Borra un archivo del proyecto (no el catálogo ni game.json).
pub fn delete(root: &Path, project: &str, rel: &str) -> Result<String> {
    let dir = projects::game_dir(root, project)?;
    match classify(rel)? {
        Kind::Json { deletable: false } | Kind::Sound => bail!("{rel} no se puede borrar"),
        Kind::Music => {
            let file = rel.rsplit('/').next().unwrap();
            let (stem, _) = stem_ext(file).unwrap();
            remove_music_variants(&dir, stem, None)?;
        }
        _ => {
            let path = dir.join(rel);
            if path.is_file() {
                fs::remove_file(&path)?;
            }
        }
    }
    // Un personaje borrado sale del índice y se lleva su física.
    if let Some(id) = rel.strip_prefix("src/data/characters/").and_then(|f| f.strip_suffix(".json")) {
        let ids: Vec<String> = character_index(&dir).into_iter().filter(|c| c != id).collect();
        write_json(&dir.join("src/data/characters/index.json"), &json!({"characters": ids}))?;
        let _ = fs::remove_file(dir.join(format!("src/data/physics/{id}.json")));
    }
    Ok(format!("{project}: borrado {rel}"))
}

/// Los archivos de música de assets/music/ (nombre con extensión), ordenados.
pub fn music(dir: &Path) -> Vec<String> {
    let mut out: Vec<String> = fs::read_dir(dir.join("assets/music"))
        .map(|rd| {
            rd.flatten()
                .map(|e| e.file_name().to_string_lossy().to_string())
                .filter(|n| stem_ext(n).is_some_and(|(s, e)| valid_name(s) && MUSIC_EXTS.contains(&e)))
                .collect()
        })
        .unwrap_or_default();
    out.sort();
    out
}

/// Los sonidos ya preparados (src/sfx/*.wav, sin extensión).
pub fn sounds(dir: &Path) -> Vec<String> {
    let mut out: Vec<String> = fs::read_dir(dir.join("src/sfx"))
        .map(|rd| {
            rd.flatten()
                .filter_map(|e| {
                    let n = e.file_name().to_string_lossy().to_string();
                    n.strip_suffix(".wav").filter(|s| valid_name(s)).map(String::from)
                })
                .collect()
        })
        .unwrap_or_default();
    out.sort();
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rutas_permitidas() {
        assert_eq!(classify("assets/elements.json").unwrap(), Kind::Json { deletable: false });
        assert_eq!(classify("src/data/characters/rana.json").unwrap(), Kind::Json { deletable: true });
        assert_eq!(classify("assets/tiles/lava_top.png").unwrap(), Kind::Png);
        assert_eq!(classify("assets/rana/salto_1.png").unwrap(), Kind::Png);
        assert_eq!(classify("assets/music/jefe.xm").unwrap(), Kind::Music);
        assert_eq!(classify("src/sfx/jump.wav").unwrap(), Kind::Sound);
        assert_eq!(classify("assets/sfx/jump.json").unwrap(), Kind::Json { deletable: false });
        for bad in [
            "src/main.lua",
            "../x/assets/tiles/a.png",
            "assets/../src/main.lua",
            "assets/tiles/../../x.png",
            "assets/sprites/x.png",
            "assets/tiles/A.png",
            "assets/music/x.exe",
            "src/data/characters/index.json",
            "src/data/levels/nivel1.json",
            "src/sfx/jump.ogg",
            "assets/tiles/a.png/b.png",
            "",
        ] {
            assert!(classify(bad).is_err(), "debería rechazar {bad:?}");
        }
    }

    #[test]
    fn png_cabecera() {
        let mut d = b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR".to_vec();
        d.extend(32u32.to_be_bytes());
        d.extend(48u32.to_be_bytes());
        assert_eq!(png_size(&d).unwrap(), (32, 48));
        assert!(png_size(b"GIF89a.................").is_err());
    }

    #[test]
    fn musica_por_firma() {
        assert!(looks_like_music("ogg", b"OggS\0\0"));
        assert!(!looks_like_music("ogg", b"RIFF"));
        assert!(looks_like_music("xm", b"Extended Module: hola"));
        assert!(!looks_like_music("wav", b"RIFF\0\0\0\0AVI "));
    }
}
