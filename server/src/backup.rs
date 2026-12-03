//! Copia de seguridad de los proyectos en un repositorio de GitHub.
//!
//! games/ es un repositorio git. Cada vez que se guarda algo, se hace un
//! commit (al momento, es local y rápido) y se sube a GitHub en segundo plano
//! con la cuenta configurada en el editor (la de quien hace los juegos).
//!
//! La configuración, con el token, está en ~/.config/gamefroot-clon/backup.json
//! (permisos 600), fuera del repositorio. El token nunca se devuelve al
//! navegador ni se escribe en .git/config: se le pasa a git con GIT_ASKPASS.

use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Output, Stdio};
use std::sync::{Arc, Mutex};

use anyhow::{Context, Result, bail};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

#[derive(Serialize, Deserialize, Default, Clone)]
pub struct Config {
    #[serde(default)]
    pub enabled: bool,
    /// https://github.com/<usuario>/<repositorio>.git
    #[serde(default)]
    pub remote: String,
    /// Usuario de GitHub (para entrar con el token).
    #[serde(default)]
    pub user: String,
    /// Token de acceso (fine-grained, con permiso de escritura en ese repositorio).
    #[serde(default)]
    pub token: String,
    /// Nombre y correo de los commits.
    #[serde(default)]
    pub author_name: String,
    #[serde(default)]
    pub author_email: String,
}

/// Lo que se ve en el editor.
#[derive(Default, Clone, Serialize)]
pub struct Status {
    pub last_commit: Option<String>,
    pub last_push: Option<String>,
    pub error: Option<String>,
    pub pushing: bool,
}

#[derive(Default)]
pub struct Backup {
    /// Un git a la vez sobre games/.
    git: Mutex<()>,
    status: Arc<Mutex<Status>>,
    /// Hay cambios sin subir (se vuelve a intentar al siguiente guardado).
    push_pending: Arc<Mutex<bool>>,
}

fn config_dir() -> Result<PathBuf> {
    let base = std::env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
        .context("no encuentro la carpeta de configuración (HOME)")?;
    Ok(base.join("gamefroot-clon"))
}

pub fn load_config() -> Config {
    config_dir()
        .ok()
        .and_then(|d| fs::read_to_string(d.join("backup.json")).ok())
        .and_then(|t| serde_json::from_str(&t).ok())
        .unwrap_or_default()
}

fn save_config(c: &Config) -> Result<()> {
    let dir = config_dir()?;
    fs::create_dir_all(&dir)?;
    fs::set_permissions(&dir, fs::Permissions::from_mode(0o700))?;
    let path = dir.join("backup.json");
    let tmp = dir.join("backup.json.tmp");
    fs::write(&tmp, serde_json::to_string_pretty(c)? + "\n")?;
    fs::set_permissions(&tmp, fs::Permissions::from_mode(0o600))?;
    fs::rename(&tmp, &path)?;
    Ok(())
}

/// La configuración para el editor: sin el token.
pub fn public_config(c: &Config) -> Value {
    json!({
        "enabled": c.enabled,
        "remote": c.remote,
        "user": c.user,
        "has_token": !c.token.is_empty(),
        "author_name": c.author_name,
        "author_email": c.author_email,
    })
}

fn valid_remote(r: &str) -> bool {
    let Some(rest) = r.strip_prefix("https://github.com/") else { return false };
    let rest = rest.strip_suffix(".git").unwrap_or(rest);
    let parts: Vec<&str> = rest.split('/').collect();
    parts.len() == 2
        && parts.iter().all(|p| {
            !p.is_empty() && p.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
        })
}

/// Cambia la configuración. `token` vacío o ausente = se queda el que había.
pub fn update_config(body: &Value) -> Result<Config> {
    let mut c = load_config();
    let text = |k: &str| body.get(k).and_then(Value::as_str).map(|s| s.trim().to_string());
    if let Some(v) = body.get("enabled").and_then(Value::as_bool) {
        c.enabled = v;
    }
    if let Some(v) = text("remote") {
        let v = if v.is_empty() || v.ends_with(".git") { v } else { format!("{v}.git") };
        if !v.is_empty() && !valid_remote(&v) {
            bail!("el repositorio debe ser https://github.com/<usuario>/<repositorio>");
        }
        c.remote = v;
    }
    if let Some(v) = text("user") {
        c.user = v;
    }
    if let Some(v) = text("token").filter(|t| !t.is_empty()) {
        c.token = v;
    }
    if body.get("forget_token").and_then(Value::as_bool) == Some(true) {
        c.token.clear();
    }
    if let Some(v) = text("author_name") {
        c.author_name = v;
    }
    if let Some(v) = text("author_email") {
        c.author_email = v;
    }
    if c.enabled && (c.remote.is_empty() || c.user.is_empty() || c.token.is_empty()) {
        bail!("para activar la copia hacen falta el repositorio, el usuario y el token");
    }
    save_config(&c)?;
    Ok(c)
}

/// El .gitignore de games/: lo que se genera solo.
const GITIGNORE: &str = "\
# Lo genera el servidor o las herramientas: no hace falta guardarlo.
*/src/core/
*/src/shaders/core_*
*/src/data/dev.json
*/src/data/probar.json
*/assets/sprites/
__pycache__/
";

fn git(games: &Path, c: &Config, args: &[&str]) -> Result<Output> {
    let name = if c.author_name.is_empty() { "gamefroot.clon" } else { &c.author_name };
    let email = if c.author_email.is_empty() { "gamefroot@localhost" } else { &c.author_email };
    let out = Command::new("git")
        .arg("-C")
        .arg(games)
        .args(["-c", &format!("user.name={name}"), "-c", &format!("user.email={email}")])
        .args(args)
        .stdin(Stdio::null())
        .env("GIT_TERMINAL_PROMPT", "0")
        // Mensajes de git en inglés: así se reconocen los errores (ver push).
        .env("LC_ALL", "C")
        .output()
        .context("no se pudo ejecutar git (¿está instalado?)")?;
    Ok(out)
}

fn check(out: Output, what: &str) -> Result<String> {
    let text = String::from_utf8_lossy(&out.stdout).to_string() + &String::from_utf8_lossy(&out.stderr);
    if !out.status.success() {
        bail!("{what}: {}", text.trim().lines().last().unwrap_or(""));
    }
    Ok(text)
}

/// Prepara games/ como repositorio si aún no lo es.
fn ensure_repo(games: &Path, c: &Config) -> Result<()> {
    if !games.join(".git").exists() {
        check(git(games, c, &["init", "-q", "-b", "main"])?, "git init")?;
    }
    let ignore = games.join(".gitignore");
    if !ignore.exists() {
        fs::write(&ignore, GITIGNORE)?;
    }
    Ok(())
}

/// Commit de lo que haya cambiado. Devuelve false si no había nada.
fn commit(games: &Path, c: &Config, message: &str) -> Result<bool> {
    ensure_repo(games, c)?;
    check(git(games, c, &["add", "-A"])?, "git add")?;
    let staged = git(games, c, &["diff", "--cached", "--quiet"])?;
    if staged.status.success() {
        return Ok(false);
    }
    check(git(games, c, &["commit", "-q", "-m", message])?, "git commit")?;
    Ok(true)
}

/// Sube main a GitHub. El usuario y el token llegan a git por GIT_ASKPASS
/// (un script que los lee de variables de entorno de este proceso).
fn push(games: &Path, c: &Config) -> Result<()> {
    let dir = config_dir()?;
    fs::create_dir_all(&dir)?;
    let askpass = dir.join("askpass.sh");
    if !askpass.exists() {
        fs::write(
            &askpass,
            "#!/bin/sh\ncase \"$1\" in\n  Username*) printf '%s\\n' \"$GFC_GIT_USER\" ;;\n  *) printf '%s\\n' \"$GFC_GIT_TOKEN\" ;;\nesac\n",
        )?;
        fs::set_permissions(&askpass, fs::Permissions::from_mode(0o700))?;
    }
    let out = Command::new("git")
        .arg("-C")
        .arg(games)
        // Sin ayudantes de credenciales: que no se guarde el token en ningún sitio.
        .args(["-c", "credential.helper=", "push", "-q", &c.remote, "main:main"])
        .stdin(Stdio::null())
        .env("GIT_TERMINAL_PROMPT", "0")
        .env("LC_ALL", "C")
        .env("GIT_ASKPASS", &askpass)
        .env("GFC_GIT_USER", &c.user)
        .env("GFC_GIT_TOKEN", &c.token)
        .output()
        .context("no se pudo ejecutar git push")?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        let hint = if err.contains("rejected") || err.contains("fetch first") {
            " (el repositorio de GitHub tiene commits que no están aquí: tiene que estar vacío al empezar)"
        } else if ["403", "401", "Authentication", "could not read Username", "Invalid username"]
            .iter()
            .any(|m| err.contains(m))
        {
            " (el usuario o el token no valen, o el token no tiene permiso de escritura en ese repositorio)"
        } else {
            ""
        };
        bail!("no se pudo subir a GitHub{hint}: {}", err.trim().lines().last().unwrap_or(""));
    }
    Ok(())
}

fn now() -> String {
    // Hora local legible sin dependencias: la de `date`.
    Command::new("date")
        .arg("+%Y-%m-%d %H:%M:%S")
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        .unwrap_or_default()
}

impl Backup {
    pub fn status(&self) -> Status {
        self.status.lock().unwrap().clone()
    }

    /// Tras guardar: commit y, en segundo plano, subida. Si la copia está
    /// desactivada, no hace nada. Los errores van al estado (no fallan el guardado).
    pub fn after_change(&self, root: &Path, message: &str) {
        let c = load_config();
        if !c.enabled {
            return;
        }
        let games = root.join("games");
        let committed = {
            let _g = self.git.lock().unwrap();
            commit(&games, &c, message)
        };
        match committed {
            Ok(true) => self.status.lock().unwrap().last_commit = Some(format!("{} · {message}", now())),
            Ok(false) => {}
            Err(e) => {
                self.status.lock().unwrap().error = Some(format!("{e:#}"));
                return;
            }
        }
        self.push_in_background(games, c);
    }

    fn push_in_background(&self, games: PathBuf, c: Config) {
        {
            let mut st = self.status.lock().unwrap();
            if st.pushing {
                // Ya hay una subida: al acabar, subirá también esto.
                *self.push_pending.lock().unwrap() = true;
                return;
            }
            st.pushing = true;
        }
        let status = self.status.clone();
        let pending = self.push_pending.clone();
        std::thread::spawn(move || {
            loop {
                *pending.lock().unwrap() = false;
                let res = push(&games, &c);
                let mut st = status.lock().unwrap();
                match res {
                    Ok(()) => {
                        st.last_push = Some(now());
                        st.error = None;
                    }
                    Err(e) => st.error = Some(format!("{e:#}")),
                }
                if !*pending.lock().unwrap() {
                    st.pushing = false;
                    break;
                }
            }
        });
    }

    /// "Guardar copia ahora": commit y subida, esperando el resultado.
    pub fn now(&self, root: &Path) -> Result<Status> {
        let c = load_config();
        if !c.enabled {
            bail!("la copia de seguridad está desactivada");
        }
        let games = root.join("games");
        let _g = self.git.lock().unwrap();
        if commit(&games, &c, "Copia de seguridad")? {
            self.status.lock().unwrap().last_commit = Some(format!("{} · Copia de seguridad", now()));
        }
        let res = push(&games, &c);
        let mut st = self.status.lock().unwrap();
        match res {
            Ok(()) => {
                st.last_push = Some(now());
                st.error = None;
            }
            Err(e) => {
                st.error = Some(format!("{e:#}"));
                return Err(e);
            }
        }
        Ok(st.clone())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Commit y subida contra un repositorio local (sin GitHub).
    #[test]
    fn commit_y_subida() {
        let tmp = std::env::temp_dir().join(format!("gfc-backup-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        let games = tmp.join("games");
        let bare = tmp.join("remoto.git");
        fs::create_dir_all(games.join("juego/src/core")).unwrap();
        fs::write(games.join("juego/nivel.json"), "{}").unwrap();
        fs::write(games.join("juego/src/core/x.lua"), "-- generado").unwrap();
        assert!(Command::new("git").args(["init", "-q", "--bare"]).arg(&bare).status().unwrap().success());
        unsafe { std::env::set_var("XDG_CONFIG_HOME", tmp.join("config")) };
        let c = Config {
            enabled: true,
            remote: format!("file://{}", bare.display()),
            author_name: "Prueba".into(),
            ..Default::default()
        };
        assert!(commit(&games, &c, "primero").unwrap());
        assert!(!commit(&games, &c, "nada").unwrap(), "sin cambios no hay commit");
        push(&games, &c).unwrap();
        let files = Command::new("git").arg("-C").arg(&bare).args(["ls-tree", "-r", "--name-only", "main"]).output().unwrap();
        let files = String::from_utf8_lossy(&files.stdout);
        assert!(files.contains("juego/nivel.json"));
        assert!(!files.contains("src/core"), "la copia de core/ no se guarda");
        fs::remove_dir_all(&tmp).unwrap();
    }

    #[test]
    fn repositorios_validos() {
        assert!(valid_remote("https://github.com/nino/juegos.git"));
        assert!(valid_remote("https://github.com/ni-no_1/mis.juegos.git"));
        assert!(!valid_remote("https://gitlab.com/nino/juegos.git"));
        assert!(!valid_remote("https://github.com/nino.git"));
        assert!(!valid_remote("https://github.com/nino/juegos/otra.git"));
        assert!(!valid_remote("https://github.com/nino/ju egos.git"));
        assert!(!valid_remote("git@github.com:nino/juegos.git"));
    }
}
