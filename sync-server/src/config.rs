// SPDX-License-Identifier: AGPL-3.0-or-later

//! Configuration from `inkstead-sync.toml` and `INKSTEAD_*` environment
//! variables (SYN-17). Environment variables win over the file.

use std::path::{Path, PathBuf};

use figment::Figment;
use figment::providers::{Env, Format as _, Serialized, Toml};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Registration {
    Open,
    Invite,
    Closed,
}

impl Registration {
    pub fn as_str(self) -> &'static str {
        match self {
            Registration::Open => "open",
            Registration::Invite => "invite",
            Registration::Closed => "closed",
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Config {
    /// Address embedded in invite links and QR codes.
    pub public_url: Option<String>,
    pub listen: String,
    /// Folder for the database, blobs and backups.
    pub data_dir: PathBuf,
    /// `sqlite://<path>`; defaults to `<data_dir>/inkstead.db`.
    pub database_url: Option<String>,
    /// `file://<path>`; defaults to `<data_dir>/blobs`.
    pub blob_store: Option<String>,
    pub registration: Registration,
    pub max_space_bytes: u64,
    pub max_persons: u64,
    pub max_blob_bytes: u64,
    pub log_retention_days: u32,
    pub push_gateway: bool,
    pub allow_insecure_lan: bool,
    pub acme_domain: Option<String>,
    pub admin_token: Option<String>,
    pub admin_token_file: Option<PathBuf>,
    /// Use the first address of `X-Forwarded-For` as the client address
    /// (only behind a reverse proxy you run).
    pub trust_forwarded_for: bool,
    /// Log filter, for example `info` or `inkstead_sync=debug`.
    pub log: String,
    /// Seconds between background jobs (compaction, blob cleanup).
    pub maintenance_interval_secs: u64,
}

impl Default for Config {
    fn default() -> Self {
        Config {
            public_url: None,
            listen: "0.0.0.0:8080".into(),
            data_dir: PathBuf::from("./data"),
            database_url: None,
            blob_store: None,
            registration: Registration::Invite,
            max_space_bytes: 0,
            max_persons: 0,
            max_blob_bytes: 10 * 1024 * 1024 * 1024,
            log_retention_days: 30,
            push_gateway: false,
            allow_insecure_lan: false,
            acme_domain: None,
            admin_token: None,
            admin_token_file: None,
            trust_forwarded_for: false,
            log: "info".into(),
            maintenance_interval_secs: 600,
        }
    }
}

impl Config {
    /// Loads the configuration. `file` is the TOML file to read; when it is
    /// `None`, `INKSTEAD_CONFIG` or `./inkstead-sync.toml` is used if present.
    pub fn load(file: Option<&Path>) -> Result<Config, String> {
        let path = file
            .map(Path::to_path_buf)
            .or_else(|| std::env::var_os("INKSTEAD_CONFIG").map(PathBuf::from))
            .unwrap_or_else(|| PathBuf::from("inkstead-sync.toml"));
        let mut figment = Figment::from(Serialized::defaults(Config::default()));
        if path.exists() {
            figment = figment.merge(Toml::file(&path));
        } else if file.is_some() {
            return Err(format!("config file {} not found", path.display()));
        }
        figment = figment.merge(Env::prefixed("INKSTEAD_").ignore(&["config"]));
        let config: Config = figment.extract().map_err(|e| e.to_string())?;
        config.validate()?;
        Ok(config)
    }

    fn validate(&self) -> Result<(), String> {
        self.database_path()?;
        self.blob_path()?;
        if let Some(url) = &self.public_url
            && !(url.starts_with("https://") || url.starts_with("http://"))
        {
            return Err("public_url must start with https:// or http://".into());
        }
        Ok(())
    }

    /// Path of the SQLite database.
    pub fn database_path(&self) -> Result<PathBuf, String> {
        match &self.database_url {
            None => Ok(self.data_dir.join("inkstead.db")),
            Some(url) => {
                if let Some(path) = url.strip_prefix("sqlite://") {
                    Ok(PathBuf::from(path))
                } else if url.starts_with("postgres://") || url.starts_with("postgresql://") {
                    Err("PostgreSQL is not supported yet; use sqlite://".into())
                } else {
                    Err(format!("unsupported database_url {url:?}"))
                }
            }
        }
    }

    /// Folder for blobs.
    pub fn blob_path(&self) -> Result<PathBuf, String> {
        match &self.blob_store {
            None => Ok(self.data_dir.join("blobs")),
            Some(url) => url
                .strip_prefix("file://")
                .map(PathBuf::from)
                .ok_or_else(|| format!("unsupported blob_store {url:?}; only file:// for now")),
        }
    }

    /// The admin token, from `admin_token` or `admin_token_file`.
    pub fn admin_token(&self) -> Option<String> {
        if let Some(token) = &self.admin_token {
            let token = token.trim();
            return (!token.is_empty()).then(|| token.to_string());
        }
        let file = self.admin_token_file.as_ref()?;
        match std::fs::read_to_string(file) {
            Ok(text) => {
                let token = text.trim();
                (!token.is_empty()).then(|| token.to_string())
            }
            Err(err) => {
                tracing::warn!("cannot read admin_token_file {}: {err}", file.display());
                None
            }
        }
    }

    /// Public URL without a trailing slash, or a localhost URL derived from
    /// the listen address.
    pub fn public_url_or_default(&self) -> String {
        match &self.public_url {
            Some(url) => url.trim_end_matches('/').to_string(),
            None => {
                let port = self.listen.rsplit(':').next().unwrap_or("8080");
                format!("http://localhost:{port}")
            }
        }
    }
}
