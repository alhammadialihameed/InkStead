// SPDX-License-Identifier: GPL-3.0-or-later

//! Speech models (AUD-09): the supported Whisper models, which ones suit
//! the device, the signed model manifest, downloads that resume, the
//! SHA-256 check and the local registry.
//!
//! Models never live in the library. They sit in the app's data folder,
//! `<app data>/models/whisper/`, next to `models.json` (name, version,
//! hash, last use) and the last verified `manifest.json`. They do not
//! sync; the default model choice is a synced setting.
//!
//! Hashes come only from a manifest signed with the project's Ed25519 key
//! (`manifest.json` and `manifest.json.sig`, the signature in base64 over
//! the exact bytes). The key is built in with `INKSTEAD_MODEL_MANIFEST_KEY`
//! (32 bytes in base64) when the core is compiled; a build without it
//! accepts no manifest and so downloads no models.

use std::collections::{BTreeMap, HashMap};
use std::fs;
use std::io::{ErrorKind, Read, Write};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;

use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use crate::error::{Error, IoContext, Result};
use crate::library::Library;
use crate::util::{now_ms, write_atomic};

/// Folder of the models inside the app data folder.
pub const MODEL_DIR: &str = "models/whisper";
pub const REGISTRY_FILE: &str = "models.json";
pub const MANIFEST_FILE: &str = "manifest.json";
pub const SIGNATURE_FILE: &str = "manifest.json.sig";
pub const MANIFEST_FORMAT: &str = "inkstead-model-manifest/1";
const REGISTRY_FORMAT: &str = "inkstead-models/1";
/// The default transcription model (Q-AUD-2).
pub const DEFAULT_MODEL: &str = "small-q5_1";
/// The model id of a platform's own speech recognizer, offered as an
/// option where the platform has one on the device (Q-AUD-6). It needs no
/// model file; jobs with it run only with an engine from the app.
pub const SYSTEM_MODEL: &str = "system";
/// Where the manifest is published: the project's own mirror first.
pub const MANIFEST_URLS: &[&str] = &[
    "https://github.com/alhammadialihameed/inkstead/releases/download/speech-models/manifest.json",
];
/// Models unused this long are suggested for deletion.
pub const UNUSED_DAYS: i64 = 90;

/// The manifest key built into this core, base64.
const BUILT_IN_KEY: Option<&str> = option_env!("INKSTEAD_MODEL_MANIFEST_KEY");

/// The name a model has in the app ("Very fast", "Standard", ...).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Tier {
    VeryFast,
    Fast,
    Standard,
    Accurate,
    VeryAccurate,
    English,
}

/// A supported model (the table in AUD-09).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CatalogEntry {
    pub id: &'static str,
    pub tier: Tier,
    /// File name in the whisper.cpp model archive.
    pub file: &'static str,
    /// Approximate download size and memory use, for the list.
    pub size_mb: u32,
    pub ram_mb: u32,
    /// Devices with less memory than this are not offered the model.
    pub min_device_ram_mb: u32,
    pub english_only: bool,
}

pub const CATALOG: &[CatalogEntry] = &[
    CatalogEntry {
        id: "tiny-q5_1",
        tier: Tier::VeryFast,
        file: "ggml-tiny-q5_1.bin",
        size_mb: 32,
        ram_mb: 200,
        min_device_ram_mb: 0,
        english_only: false,
    },
    CatalogEntry {
        id: "base-q5_1",
        tier: Tier::Fast,
        file: "ggml-base-q5_1.bin",
        size_mb: 60,
        ram_mb: 300,
        min_device_ram_mb: 1500,
        english_only: false,
    },
    CatalogEntry {
        id: "small-q5_1",
        tier: Tier::Standard,
        file: "ggml-small-q5_1.bin",
        size_mb: 190,
        ram_mb: 700,
        min_device_ram_mb: 2500,
        english_only: false,
    },
    CatalogEntry {
        id: "large-v3-turbo-q5_0",
        tier: Tier::Accurate,
        file: "ggml-large-v3-turbo-q5_0.bin",
        size_mb: 575,
        ram_mb: 1600,
        min_device_ram_mb: 5000,
        english_only: false,
    },
    CatalogEntry {
        id: "medium-q5_0",
        tier: Tier::VeryAccurate,
        file: "ggml-medium-q5_0.bin",
        size_mb: 540,
        ram_mb: 1400,
        min_device_ram_mb: 5000,
        english_only: false,
    },
    CatalogEntry {
        id: "base.en-q5_1",
        tier: Tier::English,
        file: "ggml-base.en-q5_1.bin",
        size_mb: 60,
        ram_mb: 300,
        min_device_ram_mb: 1500,
        english_only: true,
    },
    CatalogEntry {
        id: "small.en-q5_1",
        tier: Tier::English,
        file: "ggml-small.en-q5_1.bin",
        size_mb: 190,
        ram_mb: 700,
        min_device_ram_mb: 2500,
        english_only: true,
    },
];

pub fn catalog_entry(id: &str) -> Option<&'static CatalogEntry> {
    CATALOG.iter().find(|e| e.id == id)
}

/// Whether a device with `ram_mb` of memory can use the model. 0 means
/// unknown: everything is offered.
pub fn fits(entry: &CatalogEntry, ram_mb: u64) -> bool {
    ram_mb == 0 || ram_mb >= u64::from(entry.min_device_ram_mb)
}

/// The three models shown the first time (AUD-09 step 1), best first.
pub fn recommended(ram_mb: u64) -> [&'static str; 3] {
    let ids = if ram_mb == 0 || ram_mb >= 5000 {
        ["large-v3-turbo-q5_0", "small-q5_1", "base-q5_1"]
    } else if ram_mb >= 2500 {
        ["small-q5_1", "base-q5_1", "tiny-q5_1"]
    } else {
        ["base-q5_1", "tiny-q5_1", "base.en-q5_1"]
    };
    ids.map(|id| {
        if fits(catalog_entry(id).unwrap_or(&CATALOG[0]), ram_mb) {
            id
        } else {
            "tiny-q5_1"
        }
    })
}

/// The next smaller model that fits, for "Not enough memory" and "Not
/// enough space".
pub fn smaller_than(id: &str, ram_mb: u64) -> Option<&'static str> {
    let entry = catalog_entry(id)?;
    CATALOG
        .iter()
        .filter(|e| {
            e.size_mb < entry.size_mb && e.english_only == entry.english_only && fits(e, ram_mb)
        })
        .max_by_key(|e| e.size_mb)
        .map(|e| e.id)
}

/// The signed list of models (`manifest.json`).
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Manifest {
    pub format: String,
    /// Grows with every new manifest.
    pub version: u64,
    #[serde(default)]
    pub published: String,
    pub models: Vec<ManifestModel>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ManifestModel {
    pub id: String,
    pub version: String,
    pub file: String,
    pub size: u64,
    /// Lowercase hex.
    pub sha256: String,
    #[serde(default)]
    pub license: String,
    /// Language codes, `["*"]` for all Whisper languages.
    #[serde(default)]
    pub languages: Vec<String>,
    #[serde(default)]
    pub min_ram_mb: u64,
    /// Our mirror first, then the official archive.
    pub urls: Vec<String>,
    /// `speech` (a Whisper model, also when empty), `llm` or `embed`
    /// (AUD-15). The same list carries every model the apps download.
    #[serde(default)]
    pub kind: String,
    /// For `llm`: `small`, `standard` or `large`.
    #[serde(default)]
    pub class: String,
    /// For `llm`: the context the model was trained with, in tokens.
    #[serde(default)]
    pub context_tokens: u32,
    /// For `embed`: text put before a question and before a passage, as
    /// some embedding models want (`query: ` and `passage: ` for E5).
    #[serde(default)]
    pub query_prefix: String,
    #[serde(default)]
    pub passage_prefix: String,
}

fn decode_key(b64: &str) -> Option<[u8; 32]> {
    let bytes = crate::util::b64_decode(b64.trim())?;
    bytes.try_into().ok()
}

/// Keys the core's own tests sign their test manifests with.
#[cfg(test)]
pub(crate) static TEST_KEYS: std::sync::Mutex<Vec<[u8; 32]>> = std::sync::Mutex::new(Vec::new());

/// The keys manifests are checked against.
pub fn manifest_keys() -> Vec<[u8; 32]> {
    #[allow(unused_mut)]
    let mut keys: Vec<[u8; 32]> = BUILT_IN_KEY.and_then(decode_key).into_iter().collect();
    #[cfg(test)]
    keys.extend(
        TEST_KEYS
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .copied(),
    );
    keys
}

/// Signs a model list with the Ed25519 key made from `seed`: the signature
/// for `manifest.json.sig` and the public key for
/// `INKSTEAD_MODEL_MANIFEST_KEY`, both in base64. For the project's own
/// list and for test lists (`tools/models/`).
pub fn sign_manifest(json: &[u8], seed: &[u8; 32]) -> (String, String) {
    let key = crate::sync::crypto::SignKey::from_seed(seed);
    (
        crate::util::b64_encode(&key.sign(json)),
        crate::util::b64_encode(&key.public),
    )
}

fn valid_hex(s: &str) -> bool {
    s.len() == 64
        && s.bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
}

/// Checks a manifest's signature (base64 Ed25519 over `json`) against
/// `keys` and reads it.
pub fn verify_manifest(json: &[u8], signature: &str, keys: &[[u8; 32]]) -> Result<Manifest> {
    let bad = |m: &str| Error::InvalidArgument(format!("model manifest: {m}"));
    if keys.is_empty() {
        return Err(bad("this build has no key to check it with"));
    }
    let sig = crate::util::b64_decode(signature.trim()).ok_or_else(|| bad("bad signature"))?;
    if !keys
        .iter()
        .any(|k| crate::sync::crypto::verify(k, json, &sig))
    {
        return Err(bad("the signature does not match"));
    }
    let m: Manifest = serde_json::from_slice(json).map_err(|e| bad(&e.to_string()))?;
    if m.format != MANIFEST_FORMAT {
        return Err(bad("unknown format"));
    }
    for model in &m.models {
        if !valid_hex(&model.sha256)
            || model.file.contains(['/', '\\'])
            || model.file.starts_with('.')
        {
            return Err(bad(&format!("bad entry {}", model.id)));
        }
    }
    Ok(m)
}

/// A model on this device, in `models.json`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Installed {
    pub version: String,
    pub file: String,
    pub sha256: String,
    pub size: u64,
    pub installed_ms: i64,
    #[serde(default)]
    pub last_used_ms: i64,
}

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct Registry {
    format: String,
    #[serde(default)]
    pub(crate) models: BTreeMap<String, Installed>,
}

/// A model as the settings screen shows it.
#[derive(Clone, Debug, PartialEq)]
pub struct ModelState {
    pub entry: CatalogEntry,
    /// From the verified manifest; without it the model cannot be
    /// downloaded.
    pub manifest: Option<ManifestModel>,
    pub installed: Option<Installed>,
    /// One of the three recommended for this device.
    pub recommended: bool,
    pub fits: bool,
    /// A newer version in the manifest than the one installed. Never
    /// installed by itself.
    pub newer_version: Option<String>,
    /// Unused for 90 days.
    pub unused: bool,
}

/// How a download stands.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DownloadState {
    Downloading,
    Verifying,
    Done,
    Stopped,
    Failed,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Download {
    pub id: String,
    pub bytes: u64,
    pub total: u64,
    pub state: DownloadState,
    pub message: String,
}

/// Running and finished downloads of this app run.
#[derive(Default)]
pub(crate) struct Downloads {
    list: std::sync::Mutex<HashMap<String, (Download, Arc<AtomicBool>)>>,
}

impl Downloads {
    fn lock(&self) -> std::sync::MutexGuard<'_, HashMap<String, (Download, Arc<AtomicBool>)>> {
        self.list.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn update(&self, id: &str, f: impl FnOnce(&mut Download)) {
        if let Some((d, _)) = self.lock().get_mut(id) {
            f(d);
        }
    }
}

pub(crate) fn read_registry(dir: &Path) -> Registry {
    fs::read(dir.join(REGISTRY_FILE))
        .ok()
        .and_then(|b| serde_json::from_slice::<Registry>(&b).ok())
        .filter(|r| r.format == REGISTRY_FORMAT)
        .unwrap_or_else(|| Registry {
            format: REGISTRY_FORMAT.to_owned(),
            models: BTreeMap::new(),
        })
}

pub(crate) fn write_registry(dir: &Path, r: &Registry) -> Result<()> {
    let value = serde_json::to_value(r).unwrap_or(serde_json::Value::Null);
    write_atomic(
        &dir.join(REGISTRY_FILE),
        crate::util::to_pretty_json(&value).as_bytes(),
    )
}

/// Checks `file` against `m` and moves it into `dir`, noting it in the
/// registry there. A file that does not match is deleted.
pub(crate) fn install_into(dir: &Path, m: &ManifestModel, file: &Path) -> Result<Installed> {
    let size = fs::metadata(file).at(file)?.len();
    let hash = file_sha256(file)?;
    if size != m.size || hash != m.sha256 {
        let _ = fs::remove_file(file);
        return Err(Error::Format {
            path: file.to_owned(),
            message: "the downloaded model does not match the manifest and was deleted".into(),
        });
    }
    let target = dir.join(&m.file);
    if file != target && fs::rename(file, &target).is_err() {
        fs::copy(file, &target).at(&target)?;
        let _ = fs::remove_file(file);
    }
    let installed = Installed {
        version: m.version.clone(),
        file: m.file.clone(),
        sha256: hash,
        size,
        installed_ms: now_ms(),
        last_used_ms: 0,
    };
    let mut r = read_registry(dir);
    r.models.insert(m.id.clone(), installed.clone());
    write_registry(dir, &r)?;
    Ok(installed)
}

/// SHA-256 of a file, lowercase hex.
pub fn file_sha256(path: &Path) -> Result<String> {
    let mut f = fs::File::open(path).at(path)?;
    let mut h = Sha256::new();
    let mut buf = vec![0u8; 1 << 20];
    loop {
        let n = f.read(&mut buf).at(path)?;
        if n == 0 {
            break;
        }
        h.update(&buf[..n]);
    }
    Ok(crate::util::hex(&h.finalize()))
}

pub(crate) fn http() -> reqwest::Client {
    reqwest::Client::builder()
        .connect_timeout(Duration::from_secs(15))
        .user_agent(concat!("inkstead-core/", env!("CARGO_PKG_VERSION")))
        .build()
        .unwrap_or_default()
}

/// Downloads `url` into `part`, going on from its length with an HTTP
/// Range request. `progress` gets the bytes so far.
pub(crate) async fn fetch(
    url: &str,
    part: &Path,
    stop: &AtomicBool,
    progress: &(dyn Fn(u64, u64) + Sync),
) -> std::result::Result<(), String> {
    let have = fs::metadata(part).map(|m| m.len()).unwrap_or(0);
    let mut req = http().get(url);
    if have > 0 {
        req = req.header(reqwest::header::RANGE, format!("bytes={have}-"));
    }
    let mut resp = req.send().await.map_err(|e| e.to_string())?;
    let status = resp.status().as_u16();
    let append = match status {
        206 => true,
        200 => false,
        // Asked past the end: the file is complete already.
        416 if have > 0 => return Ok(()),
        s => return Err(format!("HTTP {s}")),
    };
    let total = resp
        .content_length()
        .map_or(0, |n| if append { n + have } else { n });
    let mut file = if append {
        fs::OpenOptions::new().append(true).open(part)
    } else {
        fs::File::create(part)
    }
    .map_err(|e| e.to_string())?;
    let mut done = if append { have } else { 0 };
    progress(done, total);
    while let Some(chunk) = resp.chunk().await.map_err(|e| e.to_string())? {
        if stop.load(Ordering::SeqCst) {
            let _ = file.flush();
            return Err("stopped".into());
        }
        file.write_all(&chunk).map_err(|e| e.to_string())?;
        done += chunk.len() as u64;
        progress(done, total);
    }
    file.sync_all().map_err(|e| e.to_string())
}

impl Library {
    /// `<app data>/models/whisper/`, made when missing.
    pub fn speech_models_dir(&self) -> Result<PathBuf> {
        let base = self
            .app_data_dir()
            .ok_or_else(|| Error::NotFound("no app data folder for speech models".into()))?;
        let dir = base.join(MODEL_DIR);
        fs::create_dir_all(&dir).at(&dir)?;
        Ok(dir)
    }

    /// The last verified manifest on this device.
    pub fn speech_manifest(&self) -> Option<Manifest> {
        let dir = self.speech_models_dir().ok()?;
        let json = fs::read(dir.join(MANIFEST_FILE)).ok()?;
        let sig = fs::read_to_string(dir.join(SIGNATURE_FILE)).ok()?;
        verify_manifest(&json, &sig, &manifest_keys()).ok()
    }

    /// Checks and keeps a manifest the app fetched itself (or that a
    /// managed configuration supplied). An older manifest than the one
    /// kept is refused. Returns its version.
    pub fn set_speech_manifest(&self, json: &[u8], signature: &str) -> Result<u64> {
        let m = verify_manifest(json, signature, &manifest_keys())?;
        if let Some(old) = self.speech_manifest()
            && old.version > m.version
        {
            return Err(Error::InvalidArgument(format!(
                "model manifest {} is older than {}",
                m.version, old.version
            )));
        }
        let dir = self.speech_models_dir()?;
        write_atomic(&dir.join(MANIFEST_FILE), json)?;
        write_atomic(&dir.join(SIGNATURE_FILE), signature.trim().as_bytes())?;
        Ok(m.version)
    }

    /// Fetches the manifest from the mirror (or `base_url/manifest.json`
    /// when a managed setting names one) and keeps it. Blocking.
    pub fn refresh_speech_manifest(&self, base_url: Option<&str>) -> Result<u64> {
        let urls: Vec<String> = match base_url.map(str::trim).filter(|u| !u.is_empty()) {
            Some(b) => vec![format!("{}/{MANIFEST_FILE}", b.trim_end_matches('/'))],
            None => MANIFEST_URLS.iter().map(|u| (*u).to_owned()).collect(),
        };
        let mut last = String::from("no address");
        for url in urls {
            let got = crate::sync::runtime().block_on(async {
                let json = http().get(&url).send().await.map_err(|e| e.to_string())?;
                if !json.status().is_success() {
                    return Err(format!("HTTP {}", json.status().as_u16()));
                }
                let json = json.bytes().await.map_err(|e| e.to_string())?;
                let sig = http()
                    .get(format!("{url}.sig"))
                    .send()
                    .await
                    .map_err(|e| e.to_string())?;
                if !sig.status().is_success() {
                    return Err(format!("HTTP {}", sig.status().as_u16()));
                }
                let sig = sig.text().await.map_err(|e| e.to_string())?;
                Ok::<_, String>((json.to_vec(), sig))
            });
            match got {
                Ok((json, sig)) => return self.set_speech_manifest(&json, &sig),
                Err(e) => last = format!("{url}: {e}"),
            }
        }
        Err(Error::NotFound(format!(
            "model manifest not available ({last})"
        )))
    }

    /// Every supported model with what this device knows about it.
    /// `ram_mb` is the device's memory (0 when unknown).
    pub fn speech_models(&self, ram_mb: u64) -> Vec<ModelState> {
        let manifest = self.speech_manifest();
        let registry = self
            .speech_models_dir()
            .map(|d| read_registry(&d))
            .unwrap_or_default();
        let rec = recommended(ram_mb);
        let now = now_ms();
        CATALOG
            .iter()
            .map(|e| {
                let m = manifest
                    .as_ref()
                    .and_then(|m| m.models.iter().find(|x| x.id == e.id).cloned());
                let installed = registry.models.get(e.id).cloned();
                let newer_version = match (&m, &installed) {
                    (Some(m), Some(i)) if m.version != i.version => Some(m.version.clone()),
                    _ => None,
                };
                let unused = installed.as_ref().is_some_and(|i| {
                    let last = i.last_used_ms.max(i.installed_ms);
                    now - last > UNUSED_DAYS * 86_400_000
                });
                ModelState {
                    entry: *e,
                    manifest: m,
                    installed,
                    recommended: rec.contains(&e.id),
                    fits: fits(e, ram_mb),
                    newer_version,
                    unused,
                }
            })
            .collect()
    }

    /// The file of an installed model, when it is there.
    pub fn speech_model_file(&self, id: &str) -> Option<PathBuf> {
        let dir = self.speech_models_dir().ok()?;
        let installed = read_registry(&dir).models.get(id).cloned()?;
        let path = dir.join(&installed.file);
        path.is_file().then_some(path)
    }

    /// Notes that a model was used now ("last used" in the list).
    pub(crate) fn touch_speech_model(&self, id: &str) {
        let Ok(dir) = self.speech_models_dir() else {
            return;
        };
        let mut r = read_registry(&dir);
        if let Some(m) = r.models.get_mut(id) {
            m.last_used_ms = now_ms();
            let _ = write_registry(&dir, &r);
        }
    }

    /// Deletes a downloaded model.
    pub fn delete_speech_model(&self, id: &str) -> Result<()> {
        let dir = self.speech_models_dir()?;
        let mut r = read_registry(&dir);
        let file = r
            .models
            .remove(id)
            .map(|m| m.file)
            .or_else(|| catalog_entry(id).map(|e| e.file.to_owned()))
            .ok_or_else(|| Error::NotFound(format!("speech model {id}")))?;
        for p in [dir.join(&file), dir.join(format!("{file}.part"))] {
            match fs::remove_file(&p) {
                Ok(()) => {}
                Err(e) if e.kind() == ErrorKind::NotFound => {}
                Err(e) => return Err(e).at(&p),
            }
        }
        write_registry(&dir, &r)
    }

    /// Checks a downloaded file against the manifest and moves it into
    /// the model folder. A file that does not match is deleted (AUD-09
    /// step 4).
    pub fn install_speech_model(&self, id: &str, file: &Path) -> Result<Installed> {
        let m = self
            .speech_manifest()
            .and_then(|m| m.models.into_iter().find(|x| x.id == id))
            .ok_or_else(|| Error::NotFound(format!("speech model {id} in the manifest")))?;
        install_into(&self.speech_models_dir()?, &m, file)
    }

    /// Downloads a model in the manifest, going on from a partial file,
    /// trying each address in turn (or `base_url/<file>` when a managed
    /// setting names one), then checks and installs it. Blocking: run it
    /// off the main thread and poll [`Library::speech_model_download`].
    /// `ram_mb` is the device's memory: a model that does not fit is
    /// refused.
    pub fn download_speech_model(
        &self,
        id: &str,
        ram_mb: u64,
        base_url: Option<&str>,
    ) -> Result<Installed> {
        let entry =
            catalog_entry(id).ok_or_else(|| Error::NotFound(format!("speech model {id}")))?;
        if !fits(entry, ram_mb) {
            return Err(Error::InvalidArgument(format!(
                "{id} needs more memory than this device has"
            )));
        }
        let m = self
            .speech_manifest()
            .and_then(|m| m.models.into_iter().find(|x| x.id == id))
            .ok_or_else(|| {
                Error::NotFound("the model list is not available; connect and try again".into())
            })?;
        self.download_into(&self.speech_models_dir()?, &m, base_url)
    }

    /// How the download of a model stands in this app run.
    pub fn speech_model_download(&self, id: &str) -> Option<Download> {
        self.speech.downloads.lock().get(id).map(|(d, _)| d.clone())
    }

    /// Pauses a download; the part downloaded so far is kept and the next
    /// download goes on from there.
    pub fn stop_speech_model_download(&self, id: &str) {
        if let Some((_, stop)) = self.speech.downloads.lock().get(id) {
            stop.store(true, Ordering::SeqCst);
        }
    }

    /// Downloads `m` into `dir`, going on from a partial file and trying
    /// each address in turn (or `base_url/<file>`), then checks and
    /// installs it. Speech and language models share this, and the list
    /// of downloads.
    pub(crate) fn download_into(
        &self,
        dir: &Path,
        m: &ManifestModel,
        base_url: Option<&str>,
    ) -> Result<Installed> {
        let id = m.id.as_str();
        let part = dir.join(format!("{}.part", m.file));
        let stop = Arc::new(AtomicBool::new(false));
        {
            let mut list = self.speech.downloads.lock();
            if let Some((d, _)) = list.get(id)
                && matches!(
                    d.state,
                    DownloadState::Downloading | DownloadState::Verifying
                )
            {
                return Err(Error::InvalidArgument(format!(
                    "{id} is downloading already"
                )));
            }
            list.insert(
                id.to_owned(),
                (
                    Download {
                        id: id.to_owned(),
                        bytes: fs::metadata(&part).map(|x| x.len()).unwrap_or(0),
                        total: m.size,
                        state: DownloadState::Downloading,
                        message: String::new(),
                    },
                    Arc::clone(&stop),
                ),
            );
        }
        let urls: Vec<String> = match base_url.map(str::trim).filter(|u| !u.is_empty()) {
            Some(b) => vec![format!("{}/{}", b.trim_end_matches('/'), m.file)],
            None => m.urls.clone(),
        };
        let downloads = &self.speech.downloads;
        let progress = |bytes: u64, _total: u64| {
            downloads.update(id, |d| d.bytes = bytes);
        };
        let mut result: std::result::Result<(), String> = Err("no address".into());
        for url in &urls {
            result = crate::sync::runtime().block_on(fetch(url, &part, &stop, &progress));
            match &result {
                Ok(()) => break,
                Err(e) if e == "stopped" => break,
                // A mirror that is down: the next address.
                Err(_) => continue,
            }
        }
        if let Err(e) = result {
            let stopped = e == "stopped";
            downloads.update(id, |d| {
                d.state = if stopped {
                    DownloadState::Stopped
                } else {
                    DownloadState::Failed
                };
                d.message = e.clone();
            });
            return Err(if stopped {
                Error::InvalidArgument(format!("the download of {id} was stopped"))
            } else {
                Error::NotFound(format!("could not download {id}: {e}"))
            });
        }
        downloads.update(id, |d| d.state = DownloadState::Verifying);
        match install_into(dir, m, &part) {
            Ok(i) => {
                downloads.update(id, |d| {
                    d.state = DownloadState::Done;
                    d.bytes = i.size;
                });
                Ok(i)
            }
            Err(e) => {
                downloads.update(id, |d| {
                    d.state = DownloadState::Failed;
                    d.message = e.to_string();
                });
                Err(e)
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn recommendations_follow_memory() {
        assert_eq!(
            recommended(8192),
            ["large-v3-turbo-q5_0", "small-q5_1", "base-q5_1"]
        );
        assert_eq!(recommended(3000), ["small-q5_1", "base-q5_1", "tiny-q5_1"]);
        // A 3 GB tablet is never offered large-v3-turbo.
        let turbo = catalog_entry("large-v3-turbo-q5_0").unwrap();
        assert!(!fits(turbo, 2900));
        assert!(!recommended(2900).contains(&"large-v3-turbo-q5_0"));
        assert_eq!(
            smaller_than("large-v3-turbo-q5_0", 2900),
            Some("small-q5_1")
        );
        assert_eq!(smaller_than("small.en-q5_1", 8000), Some("base.en-q5_1"));
        assert_eq!(smaller_than("tiny-q5_1", 8000), None);
    }

    #[test]
    fn manifests_must_be_signed() {
        let key = crate::sync::crypto::SignKey::from_seed(&[7u8; 32]);
        let json = br#"{"format":"inkstead-model-manifest/1","version":2,"models":[{"id":"small-q5_1","version":"1","file":"ggml-small-q5_1.bin","size":3,"sha256":"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad","urls":["https://example.org/ggml-small-q5_1.bin"]}]}"#;
        let sig = crate::util::b64_encode(&key.sign(json));
        let m = verify_manifest(json, &sig, &[key.public]).unwrap();
        assert_eq!(m.version, 2);
        assert_eq!(m.models[0].size, 3);
        let mut tampered = json.to_vec();
        tampered[60] ^= 1;
        assert!(verify_manifest(&tampered, &sig, &[key.public]).is_err());
        assert!(verify_manifest(json, &sig, &[]).is_err());
        let other = crate::sync::crypto::SignKey::from_seed(&[8u8; 32]);
        assert!(verify_manifest(json, &sig, &[other.public]).is_err());
    }

    #[test]
    fn hashes_files() {
        let dir = tempfile::tempdir().unwrap();
        let p = dir.path().join("x");
        fs::write(&p, b"abc").unwrap();
        assert_eq!(
            file_sha256(&p).unwrap(),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        );
    }
}
