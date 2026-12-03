//! Las rutas HTTP.
//!
//!   GET  /api/projects                          lista
//!   POST /api/projects {name, title}            crea (copia de la plantilla)
//!   GET  /api/projects/{p}                      todo lo que usa el editor
//!   GET  /api/projects/{p}/levels/{l}           un nivel
//!   PUT  /api/projects/{p}/levels/{l}           guarda (o crea) un nivel
//!   POST /api/projects/{p}/play {level, debug}  lo prueba en Usagi
//!   POST /api/projects/{p}/play-web {level}     lo exporta a web: {url}
//!   POST /api/play/stop                         cierra el juego
//!   GET  /api/projects/{p}/log                  la salida del juego
//!   GET  /files/{p}/...                         archivos del proyecto (dibujos)
//!   GET  /play/{p}/web/...                      el juego exportado a web
//!   GET  /...                                   el editor (editor/)

use axum::extract::{Path, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post};
use axum::{Json, Router};
use serde::Deserialize;
use serde_json::{Value, json};
use tower_http::services::ServeDir;

use crate::{Shared, play, projects};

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

pub fn router(state: Shared) -> Router {
    let editor = ServeDir::new(state.root.join("editor"));
    let files = ServeDir::new(state.root.join("games"));
    Router::new()
        .route("/api/projects", get(list).post(create))
        .route("/api/projects/{p}", get(load))
        .route("/api/projects/{p}/levels/{l}", get(get_level).put(put_level))
        .route("/api/projects/{p}/play", post(play_start))
        .route("/api/projects/{p}/log", get(log))
        .route("/api/projects/{p}/play-web", post(play_web))
        .route("/api/play/stop", post(play_stop))
        .nest_service("/files", files)
        .nest_service("/play", ServeDir::new(state.root.join("export")))
        .fallback_service(editor)
        .with_state(state)
}

async fn list(State(s): State<Shared>) -> ApiResult {
    Ok(Json(json!({
        "projects": projects::list(&s.root)?,
        "playing": s.player.current(),
    })))
}

#[derive(Deserialize)]
struct NewProject {
    name: String,
    title: String,
}

async fn create(State(s): State<Shared>, Json(body): Json<NewProject>) -> ApiResult {
    Ok(Json(json!(projects::create(&s.root, &body.name, &body.title)?)))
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

async fn play_stop(State(s): State<Shared>) -> ApiResult {
    s.player.stop();
    Ok(Json(json!({"ok": true})))
}

async fn log(State(s): State<Shared>, Path(p): Path<String>) -> ApiResult {
    Ok(Json(json!({"log": play::log_tail(&s.root, &p, 60)?, "playing": s.player.current()})))
}
