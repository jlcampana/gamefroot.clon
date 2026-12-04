//! Las rutas HTTP.
//!
//!   GET  /api/projects                          lista
//!   POST /api/projects {name, title, template?} crea (copia de la plantilla)
//!   GET  /api/projects/{p}                      todo lo que usa el editor
//!   GET  /api/projects/{p}/levels/{l}           un nivel
//!   PUT  /api/projects/{p}/levels/{l}           guarda (o crea) un nivel
//!   DELETE /api/projects/{p}/levels/{l}         borra un nivel (no el último)
//!   POST /api/projects/{p}/play {level, debug}  lo prueba en Usagi
//!   POST /api/projects/{p}/play-web {level}     lo exporta a web: {url}
//!   POST /api/play/stop                         cierra el juego
//!   GET  /api/projects/{p}/log                  la salida del juego
//!   GET  /files/{p}/...                         archivos del proyecto (dibujos)
//!   PUT  /api/projects/{p}/file/{ruta}          escribe un archivo (lista en files.rs)
//!   DELETE /api/projects/{p}/file/{ruta}        lo borra
//!   POST /api/projects/{p}/pack                 empaqueta los dibujos (pack-sprites)
//!   POST /api/projects/{p}/export {target}      exporta (linux, windows, android, web): {url}
//!   GET  /export/{p}/...                        lo exportado (descargas y "probar en el navegador")
//!   GET  /api/backup                            configuración (sin el token) y estado de la copia
//!   PUT  /api/backup {enabled, remote, user, token?, author_name, author_email}
//!   POST /api/backup/now                        commit y subida a GitHub, esperando
//!   GET  /...                                   el editor (editor/)

use axum::body::Bytes;
use axum::extract::{DefaultBodyLimit, Path, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post};
use axum::{Json, Router};
use serde::Deserialize;
use serde_json::{Value, json};
use tower_http::services::ServeDir;

use crate::{Shared, backup, files, play, projects};

/// Los errores salen como {"error": "..."} con 400.
struct ApiError(anyhow::Error);

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        (StatusCode::BAD_REQUEST, Json(json!({"error": format!("{:#}", self.0)}))).into_response()
    }
}

impl<E: Into<anyhow::Error>> From<E> for ApiError {
    fn from(e: E) -> Self {
        ApiError(e.into())
    }
}

type ApiResult = Result<Json<Value>, ApiError>;

/// Con contraseña, todas las rutas piden autenticación básica de HTTP (el
/// navegador la pregunta una vez y la recuerda). El usuario da igual.
async fn require_password(
    State(password): State<std::sync::Arc<String>>,
    req: axum::extract::Request,
    next: axum::middleware::Next,
) -> Response {
    use base64::Engine;
    let ok = req
        .headers()
        .get(axum::http::header::AUTHORIZATION)
        .and_then(|h| h.to_str().ok())
        .and_then(|h| h.strip_prefix("Basic "))
        .and_then(|b| base64::engine::general_purpose::STANDARD.decode(b).ok())
        .and_then(|d| String::from_utf8(d).ok())
        .and_then(|d| d.split_once(':').map(|(_, p)| constant_eq(p.as_bytes(), password.as_bytes())))
        .unwrap_or(false);
    if ok {
        return next.run(req).await;
    }
    (
        StatusCode::UNAUTHORIZED,
        [(axum::http::header::WWW_AUTHENTICATE, "Basic realm=\"gamefroot.clon\", charset=\"UTF-8\"")],
        "Hace falta la contraseña",
    )
        .into_response()
}

/// Comparación que tarda lo mismo acierte o no (para no dar pistas por el tiempo).
fn constant_eq(a: &[u8], b: &[u8]) -> bool {
    a.len() == b.len() && a.iter().zip(b).fold(0u8, |acc, (x, y)| acc | (x ^ y)) == 0
}

pub fn router(state: Shared, password: Option<String>) -> Router {
    let editor = ServeDir::new(state.root.join("editor"));
    let files = ServeDir::new(state.root.join("games"));
    let app = Router::new()
        .route("/api/projects", get(list).post(create))
        .route("/api/projects/{p}", get(load))
        .route("/api/projects/{p}/levels/{l}", get(get_level).put(put_level).delete(delete_level))
        .route("/api/projects/{p}/play", post(play_start))
        .route("/api/projects/{p}/log", get(log))
        .route("/api/projects/{p}/play-web", post(play_web))
        .route("/api/projects/{p}/export", post(export))
        .route(
            "/api/projects/{p}/file/{*path}",
            axum::routing::put(file_put).delete(file_delete).layer(DefaultBodyLimit::max(files::MAX_BODY)),
        )
        .route("/api/projects/{p}/pack", post(pack))
        .route("/api/play/stop", post(play_stop))
        .route("/api/backup", get(backup_get).put(backup_put))
        .route("/api/backup/now", post(backup_now))
        .nest_service("/files", files)
        .nest_service("/export", ServeDir::new(state.root.join("export")))
        .fallback_service(editor)
        .with_state(state);
    match password {
        Some(pw) => app.layer(axum::middleware::from_fn_with_state(std::sync::Arc::new(pw), require_password)),
        None => app,
    }
}

async fn list(State(s): State<Shared>) -> ApiResult {
    Ok(Json(json!({
        "projects": projects::list(&s.root)?,
        "templates": projects::templates(&s.root),
        "playing": s.player.current(),
    })))
}

#[derive(Deserialize)]
struct NewProject {
    name: String,
    title: String,
    template: Option<String>,
}

async fn create(State(s): State<Shared>, Json(body): Json<NewProject>) -> ApiResult {
    let made = projects::create(&s.root, &body.name, &body.title, body.template.as_deref())?;
    after_change(&s, format!("Proyecto nuevo: {}", made.name));
    Ok(Json(json!(made)))
}

/// Copia de seguridad tras un cambio (commit y subida), sin hacer esperar.
fn after_change(s: &Shared, message: String) {
    let s = s.clone();
    tokio::task::spawn_blocking(move || s.backup.after_change(&s.root, &message));
}

async fn load(State(s): State<Shared>, Path(p): Path<String>) -> ApiResult {
    Ok(Json(projects::load(&s.root, &p)?))
}

async fn get_level(State(s): State<Shared>, Path((p, l)): Path<(String, String)>) -> ApiResult {
    Ok(Json(projects::get_level(&s.root, &p, &l)?))
}

async fn put_level(
    State(s): State<Shared>,
    Path((p, l)): Path<(String, String)>,
    Json(body): Json<Value>,
) -> ApiResult {
    projects::put_level(&s.root, &p, &l, &body)?;
    after_change(&s, format!("{p}: nivel {l}"));
    Ok(Json(json!({"ok": true})))
}

async fn delete_level(State(s): State<Shared>, Path((p, l)): Path<(String, String)>) -> ApiResult {
    projects::delete_level(&s.root, &p, &l)?;
    after_change(&s, format!("{p}: borrado el nivel {l}"));
    Ok(Json(json!({"ok": true})))
}

#[derive(Deserialize)]
struct PlayReq {
    level: Option<String>,
    #[serde(default)]
    debug: bool,
}

async fn play_start(State(s): State<Shared>, Path(p): Path<String>, Json(body): Json<PlayReq>) -> ApiResult {
    s.player.start(&s.root, &p, body.level.as_deref(), body.debug)?;
    Ok(Json(json!({"ok": true})))
}

async fn play_web(State(s): State<Shared>, Path(p): Path<String>, Json(body): Json<PlayReq>) -> ApiResult {
    let root = s.root.clone();
    let url = tokio::task::spawn_blocking(move || play::export_web(&root, &p, body.level.as_deref())).await??;
    Ok(Json(json!({"url": url})))
}

#[derive(Deserialize)]
struct ExportReq {
    target: String,
}

async fn export(State(s): State<Shared>, Path(p): Path<String>, Json(body): Json<ExportReq>) -> ApiResult {
    let root = s.root.clone();
    let url = tokio::task::spawn_blocking(move || play::export(&root, &p, &body.target)).await??;
    Ok(Json(json!({"url": url})))
}

async fn file_put(State(s): State<Shared>, Path((p, path)): Path<(String, String)>, body: Bytes) -> ApiResult {
    let msg = files::put(&s.root, &p, &path, &body)?;
    after_change(&s, msg);
    Ok(Json(json!({"ok": true})))
}

async fn file_delete(State(s): State<Shared>, Path((p, path)): Path<(String, String)>) -> ApiResult {
    let msg = files::delete(&s.root, &p, &path)?;
    after_change(&s, msg);
    Ok(Json(json!({"ok": true})))
}

async fn pack(State(s): State<Shared>, Path(p): Path<String>) -> ApiResult {
    let root = s.root.clone();
    let warnings = tokio::task::spawn_blocking(move || play::pack(&root, &p)).await??;
    Ok(Json(json!({"warnings": warnings})))
}

async fn play_stop(State(s): State<Shared>) -> ApiResult {
    s.player.stop();
    Ok(Json(json!({"ok": true})))
}

async fn log(State(s): State<Shared>, Path(p): Path<String>) -> ApiResult {
    Ok(Json(json!({"log": play::log_tail(&s.root, &p, 60)?, "playing": s.player.current()})))
}

async fn backup_get(State(s): State<Shared>) -> ApiResult {
    Ok(Json(json!({"config": backup::public_config(&backup::load_config()), "status": s.backup.status()})))
}

async fn backup_put(State(s): State<Shared>, Json(body): Json<Value>) -> ApiResult {
    let c = backup::update_config(&body)?;
    Ok(Json(json!({"config": backup::public_config(&c), "status": s.backup.status()})))
}

async fn backup_now(State(s): State<Shared>) -> ApiResult {
    let s2 = s.clone();
    let status = tokio::task::spawn_blocking(move || s2.backup.now(&s2.root)).await??;
    Ok(Json(json!({"status": status})))
}
