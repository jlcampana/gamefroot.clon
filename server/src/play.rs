//! Probar un proyecto: arranca `tools/dev.sh <proyecto> --level <nivel>`
//! (copia core/ al juego, lo vigila y abre Usagi con recarga en vivo).
//! Un juego a la vez: al probar otro, se cierra el anterior.
//!
//! La salida del juego (errores de Lua incluidos) va a logs/<proyecto>.log.

use std::fs::{self, File};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::Mutex;

use anyhow::{Context, Result, bail};

use crate::projects;

#[derive(Default)]
pub struct Player {
    running: Mutex<Option<(String, Child)>>,
}

impl Player {
    pub fn start(&self, root: &Path, project: &str, level: Option<&str>, debug: bool) -> Result<()> {
        projects::game_dir(root, project)?;
        if let Some(level) = level
            && !projects::valid_name(level)
        {
            bail!("nombre de nivel no válido: {level:?}");
        }
        if !root.join("bin/usagi").is_file() {
            bail!("falta el motor (bin/usagi): ejecuta scripts/install-usagi.sh");
        }
        self.stop();

        let logs = root.join("logs");
        fs::create_dir_all(&logs)?;
        let log = File::create(logs.join(format!("{project}.log")))?;
        let mut cmd = Command::new(root.join("tools/dev.sh"));
        cmd.arg(project).current_dir(root);
        if let Some(level) = level {
            cmd.args(["--level", level]);
        }
        if debug {
            cmd.arg("--debug");
        }
        let child = cmd
            .stdin(Stdio::null())
            .stdout(log.try_clone()?)
            .stderr(log)
            // Su propio grupo de procesos: así se cierra también Usagi
            // (y el vigilante de core/) al parar.
            .process_group(0)
            .spawn()
            .context("no se pudo arrancar tools/dev.sh")?;
        *self.running.lock().unwrap() = Some((project.to_string(), child));
        Ok(())
    }

    pub fn stop(&self) {
        if let Some((_, mut child)) = self.running.lock().unwrap().take() {
            // Al grupo entero (pid negativo): dev.sh, su vigilante y Usagi.
            let _ = Command::new("kill").args(["-TERM", &format!("-{}", child.id())]).status();
            let _ = child.wait();
        }
    }

    /// El proyecto que se está jugando, si sigue abierto.
    pub fn current(&self) -> Option<String> {
        let mut guard = self.running.lock().unwrap();
        let done = match guard.as_mut() {
            Some((_, child)) => !matches!(child.try_wait(), Ok(None)),
            None => return None,
        };
        if done {
            *guard = None;
            return None;
        }
        guard.as_ref().map(|(p, _)| p.clone())
    }
}

/// Destinos de exportación que ofrece el editor: (destino de
/// tools/export.py, extensión del archivo que deja).
pub const TARGETS: &[(&str, &str)] = &[("linux", "zip"), ("windows", "zip"), ("android", "apk"), ("web", "zip")];

// Una exportación a la vez: comparten la copia de core/, las letras y los
// sprites que prepara tools/export.py.
static EXPORTING: Mutex<()> = Mutex::new(());

/// Ejecuta tools/export.py (prepara core/, letras, sprites y música, y
/// llama a `usagi export` con las plantillas del fork) y deja el resultado
/// en `out`. Devuelve la ruta del archivo.
fn run_export(root: &Path, project: &str, target: &str, out: &Path) -> Result<PathBuf> {
    projects::game_dir(root, project)?;
    if !root.join("bin/usagi").is_file() {
        bail!("falta el motor (bin/usagi): ejecuta scripts/install-usagi.sh");
    }
    let ext = TARGETS
        .iter()
        .find(|(t, _)| *t == target)
        .map(|(_, e)| *e)
        .ok_or_else(|| anyhow::anyhow!("destino desconocido: {target}"))?;
    let res = Command::new("python3")
        .arg(root.join("tools/export.py"))
        .args([project, target, "--out"])
        .arg(out)
        .current_dir(root)
        .stdin(Stdio::null())
        .output()
        .context("no se pudo ejecutar tools/export.py (¿está python3?)")?;
    if !res.status.success() {
        let text = String::from_utf8_lossy(&res.stderr).to_string() + &String::from_utf8_lossy(&res.stdout);
        let tail: Vec<&str> = text.trim().lines().rev().take(8).collect();
        bail!("no se pudo exportar: {}", tail.into_iter().rev().collect::<Vec<_>>().join("\n"));
    }
    let file = out.join(format!("{project}-{target}.{ext}"));
    if !file.is_file() {
        bail!("la exportación no dejó {}", file.display());
    }
    Ok(file)
}

/// Exporta el proyecto para jugarlo fuera del editor: export/<p>/<p>-<destino>.<ext>.
/// Devuelve la URL para descargarlo. Android tarda unos minutos la primera vez
/// (crea el contenedor con el SDK).
pub fn export(root: &Path, project: &str, target: &str) -> Result<String> {
    let _guard = EXPORTING.lock().unwrap_or_else(|e| e.into_inner());
    let file = run_export(root, project, target, &root.join("export").join(project))?;
    let name = file.file_name().unwrap().to_string_lossy();
    Ok(format!("/export/{project}/{name}"))
}

/// Empaqueta los dibujos (tools/pack-sprites.py): src/sprites.png y los JSON
/// de animaciones y elementos que lee el juego y dibuja el editor. Unos
/// segundos. Comparte el turno con las exportaciones.
/// Devuelve los avisos (un sprite al que le faltan imágenes...), si los hay.
pub fn pack(root: &Path, project: &str) -> Result<Vec<String>> {
    projects::game_dir(root, project)?;
    let _guard = EXPORTING.lock().unwrap_or_else(|e| e.into_inner());
    let res = Command::new("python3")
        .arg(root.join("tools/pack-sprites.py"))
        .args(["--game", project])
        .current_dir(root)
        .stdin(Stdio::null())
        .output()
        .context("no se pudo ejecutar tools/pack-sprites.py (¿está python3?)")?;
    let text = String::from_utf8_lossy(&res.stderr).to_string() + &String::from_utf8_lossy(&res.stdout);
    if !res.status.success() {
        let tail: Vec<&str> = text.trim().lines().rev().take(6).collect();
        bail!("no se pudieron preparar los dibujos: {}", tail.into_iter().rev().collect::<Vec<_>>().join("\n"));
    }
    Ok(text.lines().filter(|l| l.contains("AVISO")).map(|l| l.trim().to_string()).collect())
}

/// "Probar en el navegador": exporta a web en export/<p>/probar/ y lo
/// descomprime en export/<p>/probar/web/, que se sirve en
/// /export/<p>/probar/web/. Devuelve esa URL. Tarda unos segundos.
///
/// Con `level`, el juego empieza en ese nivel: se exporta con
/// src/data/probar.json (lo lee el main.lua de la plantilla), que se borra
/// al terminar para que no acabe en una exportación normal.
pub fn export_web(root: &Path, project: &str, level: Option<&str>) -> Result<String> {
    let dir = projects::game_dir(root, project)?;
    let _guard = EXPORTING.lock().unwrap_or_else(|e| e.into_inner());
    let probar = dir.join("src/data/probar.json");
    if let Some(level) = level {
        if !projects::valid_name(level) {
            bail!("nombre de nivel no válido: {level:?}");
        }
        fs::write(&probar, serde_json::json!({ "level": level }).to_string())?;
    }
    let out = root.join("export").join(project).join("probar");
    let result = run_export(root, project, "web", &out);
    let _ = fs::remove_file(&probar);
    let zip = result?;
    let web = out.join("web");
    let _ = fs::remove_dir_all(&web);
    let ok = Command::new("python3")
        .args(["-m", "zipfile", "-e"])
        .arg(&zip)
        .arg(&web)
        .status()?
        .success();
    if !ok {
        bail!("no se pudo descomprimir {}", zip.display());
    }
    // Para no reutilizar una versión vieja que el navegador tenga guardada.
    let stamp = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)?.as_secs();
    Ok(format!("/export/{project}/probar/web/index.html?v={stamp}"))
}

/// Las últimas líneas de la salida del juego.
pub fn log_tail(root: &Path, project: &str, lines: usize) -> Result<String> {
    projects::game_dir(root, project)?;
    let text = fs::read_to_string(root.join("logs").join(format!("{project}.log"))).unwrap_or_default();
    let all: Vec<&str> = text.lines().collect();
    Ok(all[all.len().saturating_sub(lines)..].join("\n"))
}
