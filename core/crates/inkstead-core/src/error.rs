// SPDX-License-Identifier: GPL-3.0-or-later

use std::io;
use std::path::PathBuf;

/// Errors returned by the core.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error("this PDF requires a password")]
    PdfPasswordRequired,
    #[error("incorrect PDF password")]
    PdfPasswordIncorrect,
    #[error("PDF opening cancelled")]
    PdfOpenCancelled,

    #[error("unlock the library and make all its files available before undoing an import")]
    ImportUndoUnavailable,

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

    /// An encrypted note (SYN-23) was read while the library is locked.
    #[error("locked: unlock the encrypted notes first")]
    Locked,

    /// An encrypted archive needs a password.
    #[error("an archive password is required")]
    PasswordRequired,

    /// A password or recovery code is wrong.
    #[error("wrong password")]
    WrongPassword,

    /// The library's encryption setting is stored but can't be read: damaged, or from a newer version of Inkstead
    /// (EN-1). It never counts as "not set up", and it is never rewritten.
    #[error("the encryption setting can't be read; nothing was changed")]
    EncryptionSettingUnreadable,

    /// A new password for encrypted notes is too easy to guess.
    #[error("the password is too weak")]
    WeakPassword,

    /// This device's sync keys are gone from the platform's keystore (it was reset) while the library is set up to
    /// sync: the person rejoins with the recovery code. New keys are never made: they would orphan the library.
    #[error("sync keys missing: rejoin with the recovery code")]
    SecretsMissing,

    /// The platform's keystore cannot be read yet (before the first unlock): sync waits and tries again.
    #[error("Sync keys aren't readable yet. Unlock this device.")]
    SecretsUnavailable,

    /// A WebDAV or Nextcloud address uses plain http to a server outside the
    /// person's own network (#877): the apps offer to edit the address.
    #[error("Use an https:// address. Plain http:// works only for a server on your own network.")]
    InsecureTransport,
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
