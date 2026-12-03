//! Servidor local de gamefroot.clon: sirve el editor web (editor/), lee y
//! guarda los proyectos (games/<proyecto>/) y los arranca con Usagi.
//!
//!   cargo run --release -p gamefroot-server            # http://127.0.0.1:7878
//!   cargo run --release -- --port 8000 --no-open
//!   cargo run --release -- --host 0.0.0.0     # desde otros ordenadores de casa
//!
//! Todo se guarda en disco, en el formato de juego del kit de Lua (core/kit):
//! un proyecto es un juego de Usagi listo para `tools/dev.sh <proyecto>`.

mod api;
mod play;
mod projects;

use std::net::SocketAddr;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use anyhow::{Context, Result, bail};

/// Lo que comparten todas las peticiones.
pub struct AppState {
    /// La raíz del repositorio (donde está .usagi-version).
    pub root: PathBuf,
    /// El juego arrancado desde el editor (uno a la vez).
    pub player: play::Player,
}

pub type Shared = Arc<AppState>;

/// Busca la raíz del repositorio hacia arriba desde `start`.
fn find_root(start: &Path) -> Option<PathBuf> {
    start
        .ancestors()
        .find(|p| p.join(".usagi-version").is_file() && p.join("core").is_dir())
        .map(Path::to_path_buf)
}

struct Args {
    port: u16,
    host: std::net::IpAddr,
    open: bool,
    root: Option<PathBuf>,
}

fn parse_args() -> Result<Args> {
    let mut args = Args { port: 7878, host: [127, 0, 0, 1].into(), open: true, root: None };
    let mut it = std::env::args().skip(1);
    while let Some(a) = it.next() {
        match a.as_str() {
            "--port" => args.port = it.next().context("falta el puerto")?.parse()?,
            "--host" => args.host = it.next().context("falta la dirección")?.parse()?,
            "--no-open" => args.open = false,
            "--root" => args.root = Some(it.next().context("falta la carpeta")?.into()),
            "-h" | "--help" => {
                println!("gamefroot-server [--host IP] [--port N] [--no-open] [--root CARPETA]\n  --host 0.0.0.0  para entrar desde otros ordenadores de casa");
                std::process::exit(0);
            }
            other => bail!("opción desconocida: {other}"),
        }
    }
    Ok(args)
}

#[tokio::main]
async fn main() -> Result<()> {
    let args = parse_args()?;
    let root = match args.root {
        Some(r) => r.canonicalize()?,
        None => {
            let cwd = std::env::current_dir()?;
            let exe = std::env::current_exe()?;
            find_root(&cwd)
                .or_else(|| find_root(&exe))
                .context("no encuentro la raíz del proyecto (la carpeta con .usagi-version); usa --root")?
        }
    };
    std::fs::create_dir_all(root.join("games"))?;

    let state = Arc::new(AppState { root: root.clone(), player: play::Player::default() });
    let app = api::router(state);

    // Por defecto, solo en este ordenador: el editor escribe en el disco.
    // Con --host 0.0.0.0, desde la red de casa (nazarick).
    let addr = SocketAddr::new(args.host, args.port);
    let listener = tokio::net::TcpListener::bind(addr)
        .await
        .with_context(|| format!("no se puede abrir el puerto {}", args.port))?;
    let url = format!("http://{addr}/");
    println!("gamefroot.clon en {url}  (proyectos en {})", root.join("games").display());
    if args.open {
        let _ = open::that(&url);
    }
    axum::serve(listener, app).await?;
    Ok(())
}
