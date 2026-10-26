// SPDX-License-Identifier: GPL-3.0-or-later

use std::io;
use std::path::PathBuf;

/// Errors returned by the core.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error("{}: {source}", path.display())]
    Io {
        path: PathBuf,
        #[source]
        source: io::Error,
    },

    #[error("{}: invalid JSON: {source}", path.display())]
    Json {
        path: PathBuf,
        #[source]
        source: serde_json::Error,
    },

    #[error("{}: {message}", path.display())]
    Format { path: PathBuf, message: String },

    #[error("{}: written by a newer version of Inkstead (format version {version})", path.display())]
    NewerVersion { path: PathBuf, version: u64 },

    #[error("not found: {0}")]
    NotFound(String),

    #[error("{doc}: {message}")]
    Crdt { doc: String, message: String },

    #[error("invalid argument: {0}")]
    InvalidArgument(String),

    /// Sync failed: the server, the network, a code or a key.
    #[error("sync: {0}")]
    Sync(String),

    /// The search index (SQLite, in app-private storage) failed.
    #[error("search index: {0}")]
    Index(String),
}

impl From<rusqlite::Error> for Error {
    fn from(e: rusqlite::Error) -> Self {
        Error::Index(e.to_string())
    }
}

pub type Result<T, E = Error> = std::result::Result<T, E>;

pub(crate) trait IoContext<T> {
    fn at(self, path: impl Into<PathBuf>) -> Result<T>;
}

impl<T> IoContext<T> for io::Result<T> {
    fn at(self, path: impl Into<PathBuf>) -> Result<T> {
        self.map_err(|source| Error::Io {
            path: path.into(),
            source,
        })
    }
}
