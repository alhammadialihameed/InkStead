// SPDX-License-Identifier: AGPL-3.0-or-later

//! inkstead-sync: stores and forwards end-to-end encrypted sync messages
//! for Inkstead. The protocol is in docs/sync-protocol.md.

pub mod admin;
pub mod api;
pub mod blobs;
pub mod committer;
pub mod config;
pub mod hub;
pub mod jobs;
pub mod metrics;
pub mod pair;
pub mod poll;
pub mod ratelimit;
pub mod session;
pub mod state;
pub mod store;
pub mod util;
pub mod ws;

use std::net::SocketAddr;
use std::sync::{Arc, Mutex};

use axum::serve::ListenerExt as _;
use tokio::net::TcpListener;
use tokio::sync::oneshot;

use crate::committer::Committer;
use crate::config::Config;
use crate::hub::Hub;
use crate::metrics::Metrics;
use crate::state::AppState;
use crate::store::{SqliteStore, Store};

/// Opens storage and builds the shared state.
pub async fn build_state(cfg: Config) -> Result<Arc<AppState>, String> {
    let db = cfg.database_path()?;
    let blob_dir = cfg.blob_path()?;
    std::fs::create_dir_all(&blob_dir).map_err(|e| format!("{}: {e}", blob_dir.display()))?;
    let store: Arc<dyn Store> = Arc::new(
        SqliteStore::open(&db, &cfg.data_dir.join("backup"))
            .await
            .map_err(|e| format!("cannot open {}: {e}", db.display()))?,
    );
    let metrics = Arc::new(Metrics::default());
    let hub = Arc::new(Hub::new(metrics.clone()));
    let committer = Committer::start(
        store.clone(),
        hub.clone(),
        metrics.clone(),
        cfg.max_space_bytes,
    );
    Ok(Arc::new(AppState {
        public_url: cfg.public_url_or_default(),
        admin_token: cfg.admin_token(),
        blob_dir,
        store,
        hub,
        committer,
        metrics,
        limiter: Default::default(),
        auth: Default::default(),
        pairs: Default::default(),
        blob_busy: Mutex::default(),
        cfg,
    }))
}

/// A running server.
pub struct Server {
    pub addr: SocketAddr,
    pub state: Arc<AppState>,
    shutdown: Option<oneshot::Sender<()>>,
    task: tokio::task::JoinHandle<()>,
}

impl Server {
    /// Starts serving on `listener`.
    pub async fn start(cfg: Config, listener: TcpListener) -> Result<Server, String> {
        let state = build_state(cfg).await?;
        Ok(Server::start_with_state(state, listener))
    }

    pub fn start_with_state(state: Arc<AppState>, listener: TcpListener) -> Server {
        let addr = listener.local_addr().expect("listener address");
        jobs::spawn(state.clone());
        let app = api::router(state.clone()).into_make_service_with_connect_info::<SocketAddr>();
        let (tx, rx) = oneshot::channel::<()>();
        let hub = state.hub.clone();
        let task = tokio::spawn(async move {
            let shutdown = async move {
                let _ = rx.await;
                hub.close_all(1012);
            };
            // Live changes are small frames: send each at once instead of
            // holding it back until the previous one is acknowledged
            // (Nagle), which can add a delayed-ACK wait per frame.
            let listener = listener.tap_io(|tcp| {
                let _ = tcp.set_nodelay(true);
            });
            if let Err(err) = axum::serve(listener, app)
                .with_graceful_shutdown(shutdown)
                .await
            {
                tracing::error!("server stopped: {err}");
            }
        });
        Server {
            addr,
            state,
            shutdown: Some(tx),
            task,
        }
    }

    /// Closes all connections and waits for the server to stop.
    pub async fn stop(mut self) {
        if let Some(tx) = self.shutdown.take() {
            let _ = tx.send(());
        }
        let _ = self.task.await;
    }
}
