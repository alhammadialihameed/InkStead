// SPDX-License-Identifier: GPL-3.0-or-later

//! Local language and embedding models (AUD-15): the catalog from the
//! signed model manifest, downloads, and loading them into llama.cpp.
//!
//! The models come from the same signed `manifest.json` as the speech
//! models (AUD-09), as entries with `"kind": "llm"` or `"kind": "embed"`.
//! They never live in the library or the app: they are downloaded into
//! `<app data>/models/llm/` and `<app data>/models/embed/`, each folder with
//! its own `models.json`, and they do not sync. Which models get in is
//! decided when the manifest is published (Q-AUD-5), so the core has no
//! list of its own.
//!
//! Without the `llama` feature the catalog and the downloads still work,
//! but [`Assistant::load_local_models`] loads nothing: questions then run
//! on keywords only, and "Local model" is not available unless the app
//! provides a model itself.

use std::fs;
use std::io::ErrorKind;
use std::path::PathBuf;

use super::config::{EngineKind, Feature, ModelClass, classes_for, default_class};
use super::{Assistant, lock};
use crate::error::{Error, IoContext, Result};
use crate::library::Library;
use crate::speech::models::{
    Download, Installed, Manifest, ManifestModel, install_into, read_registry, write_registry,
};

pub const LLM_DIR: &str = "models/llm";
pub const EMBED_DIR: &str = "models/embed";

/// What a local model does.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum LocalKind {
    /// Answers: summaries, questions, quiz questions.
    Chat,
    /// Vectors for search by meaning and questions.
    Embed,
}

impl LocalKind {
    /// From the manifest's `kind`.
    pub fn parse(kind: &str) -> Option<Self> {
        match kind {
            "llm" => Some(LocalKind::Chat),
            "embed" => Some(LocalKind::Embed),
            _ => None,
        }
    }

    pub fn as_str(self) -> &'static str {
        match self {
            LocalKind::Chat => "llm",
            LocalKind::Embed => "embed",
        }
    }

    fn dir(self) -> &'static str {
        match self {
            LocalKind::Chat => LLM_DIR,
            LocalKind::Embed => EMBED_DIR,
        }
    }
}

/// A local model as the settings screen shows it.
#[derive(Clone, Debug, PartialEq)]
pub struct LocalModel {
    pub id: String,
    pub kind: LocalKind,
    /// For answer models.
    pub class: Option<ModelClass>,
    /// From the verified manifest; without it the model cannot be
    /// downloaded (an installed model stays usable).
    pub manifest: Option<ManifestModel>,
    pub installed: Option<Installed>,
    /// The device has the memory for it.
    pub fits: bool,
    /// The catalog default for this device: the first answer model of the
    /// default class, the first embedding model that fits.
    pub recommended: bool,
    /// A newer version in the manifest than the one installed. Never
    /// installed by itself.
    pub newer_version: Option<String>,
}

/// What [`Assistant::load_local_models`] did.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct LocalStatus {
    /// This core has llama.cpp built in.
    pub runtime: bool,
    /// The answer model in use (or that would be, without the runtime).
    pub chat: Option<String>,
    /// The embedding model in use (or that would be).
    pub embed: Option<String>,
    /// Why a model did not load.
    pub error: Option<String>,
}

/// Whether this core has llama.cpp built in.
pub fn local_runtime() -> bool {
    cfg!(feature = "llama")
}

fn fits(m: &ManifestModel, class: Option<ModelClass>, ram_bytes: u64) -> bool {
    if ram_bytes == 0 {
        return true;
    }
    let class_ok = class.is_none_or(|c| classes_for(ram_bytes).contains(&c));
    class_ok && ram_bytes >= m.min_ram_mb.saturating_mul(1 << 20)
}

/// The catalog from `manifest` and what is installed in `dirs` (the chat
/// and the embed folder), for a device with `ram_bytes` of memory (0 when
/// unknown).
pub(crate) fn catalog(
    manifest: Option<&Manifest>,
    installed: &[(LocalKind, Vec<(String, Installed)>)],
    ram_bytes: u64,
) -> Vec<LocalModel> {
    let mut out: Vec<LocalModel> = Vec::new();
    for m in manifest.map(|m| m.models.as_slice()).unwrap_or_default() {
        let Some(kind) = LocalKind::parse(&m.kind) else {
            continue;
        };
        let class = ModelClass::parse(&m.class);
        let inst = installed
            .iter()
            .filter(|(k, _)| *k == kind)
            .flat_map(|(_, list)| list)
            .find(|(id, _)| *id == m.id)
            .map(|(_, i)| i.clone());
        let newer_version = inst
            .as_ref()
            .filter(|i| i.version != m.version)
            .map(|_| m.version.clone());
        out.push(LocalModel {
            id: m.id.clone(),
            kind,
            class,
            fits: fits(m, class, ram_bytes),
            manifest: Some(m.clone()),
            installed: inst,
            recommended: false,
            newer_version,
        });
    }
    // Models still on the device that left the manifest.
    for (kind, list) in installed {
        for (id, i) in list {
            if !out.iter().any(|m| m.kind == *kind && m.id == *id) {
                out.push(LocalModel {
                    id: id.clone(),
                    kind: *kind,
                    class: None,
                    manifest: None,
                    installed: Some(i.clone()),
                    fits: true,
                    recommended: false,
                    newer_version: None,
                });
            }
        }
    }
    let default = default_class(ram_bytes);
    let pick = out
        .iter()
        .position(|m| {
            m.kind == LocalKind::Chat && m.manifest.is_some() && m.fits && m.class == default
        })
        .or_else(|| {
            out.iter()
                .position(|m| m.kind == LocalKind::Chat && m.manifest.is_some() && m.fits)
        });
    if let Some(i) = pick {
        out[i].recommended = true;
    }
    if let Some(i) = out
        .iter()
        .position(|m| m.kind == LocalKind::Embed && m.manifest.is_some() && m.fits)
    {
        out[i].recommended = true;
    }
    out
}

/// The installed model of `kind` to use: `wanted` when it is installed,
/// else the recommended one, else one that fits, else any.
pub(crate) fn choose<'a>(
    models: &'a [LocalModel],
    kind: LocalKind,
    wanted: Option<&str>,
) -> Option<&'a LocalModel> {
    let installed = || {
        models
            .iter()
            .filter(move |m| m.kind == kind && m.installed.is_some())
    };
    wanted
        .and_then(|w| installed().find(|m| m.id == w))
        .or_else(|| installed().find(|m| m.recommended))
        .or_else(|| installed().find(|m| m.fits))
        .or_else(|| installed().next())
}

impl Library {
    /// `<app data>/models/llm/` or `models/embed/`, made when missing.
    pub fn local_models_dir(&self, kind: LocalKind) -> Result<PathBuf> {
        let base = self
            .app_data_dir()
            .ok_or_else(|| Error::NotFound("no app data folder for local models".into()))?;
        let dir = base.join(kind.dir());
        fs::create_dir_all(&dir).at(&dir)?;
        Ok(dir)
    }

    fn installed_local(&self) -> Vec<(LocalKind, Vec<(String, Installed)>)> {
        [LocalKind::Chat, LocalKind::Embed]
            .into_iter()
            .map(|k| {
                let list = self
                    .local_models_dir(k)
                    .map(|d| read_registry(&d).models.into_iter().collect())
                    .unwrap_or_default();
                (k, list)
            })
            .collect()
    }

    /// Every local model in the manifest, and those still installed.
    /// `ram_bytes` is the device's memory (0 when unknown).
    pub fn local_models(&self, ram_bytes: u64) -> Vec<LocalModel> {
        catalog(
            self.speech_manifest().as_ref(),
            &self.installed_local(),
            ram_bytes,
        )
    }

    fn local_entry(&self, id: &str) -> Result<(LocalKind, ManifestModel)> {
        self.speech_manifest()
            .and_then(|m| {
                m.models
                    .into_iter()
                    .find_map(|x| Some((LocalKind::parse(&x.kind)?, x)).filter(|(_, x)| x.id == id))
            })
            .ok_or_else(|| {
                Error::NotFound("the model list is not available; connect and try again".into())
            })
    }

    /// Downloads a local model in the manifest, going on from a partial
    /// file, then checks and installs it. Blocking: run it off the main
    /// thread and poll [`Library::local_model_download`]. A model the
    /// device has too little memory for is refused.
    pub fn download_local_model(
        &self,
        id: &str,
        ram_bytes: u64,
        base_url: Option<&str>,
    ) -> Result<Installed> {
        let (kind, m) = self.local_entry(id)?;
        if !fits(&m, ModelClass::parse(&m.class), ram_bytes) {
            return Err(Error::InvalidArgument(format!(
                "{id} needs more memory than this device has"
            )));
        }
        self.download_into(&self.local_models_dir(kind)?, &m, base_url)
    }

    /// Checks a file the app downloaded itself against the manifest and
    /// installs it.
    pub fn install_local_model(&self, id: &str, file: &std::path::Path) -> Result<Installed> {
        let (kind, m) = self.local_entry(id)?;
        install_into(&self.local_models_dir(kind)?, &m, file)
    }

    /// How the download of a local model stands in this app run.
    pub fn local_model_download(&self, id: &str) -> Option<Download> {
        self.speech_model_download(id)
    }

    /// Pauses a download; the next one goes on from where it stopped.
    pub fn stop_local_model_download(&self, id: &str) {
        self.stop_speech_model_download(id);
    }

    /// The file of an installed local model.
    pub fn local_model_file(&self, kind: LocalKind, id: &str) -> Option<(PathBuf, Installed)> {
        let dir = self.local_models_dir(kind).ok()?;
        let installed = read_registry(&dir).models.get(id).cloned()?;
        let path = dir.join(&installed.file);
        path.is_file().then_some((path, installed))
    }

    /// Deletes a downloaded local model (and a partial download).
    pub fn delete_local_model(&self, id: &str) -> Result<()> {
        for kind in [LocalKind::Chat, LocalKind::Embed] {
            let dir = self.local_models_dir(kind)?;
            let mut r = read_registry(&dir);
            let Some(m) = r.models.remove(id) else {
                continue;
            };
            for p in [dir.join(&m.file), dir.join(format!("{}.part", m.file))] {
                match fs::remove_file(&p) {
                    Ok(()) => {}
                    Err(e) if e.kind() == ErrorKind::NotFound => {}
                    Err(e) => return Err(e).at(&p),
                }
            }
            return write_registry(&dir, &r);
        }
        // Only a partial download, perhaps.
        if let Ok((kind, m)) = self.local_entry(id) {
            let part = self
                .local_models_dir(kind)?
                .join(format!("{}.part", m.file));
            let _ = fs::remove_file(part);
            return Ok(());
        }
        Err(Error::NotFound(format!("local model {id}")))
    }
}

/// The models the core loaded itself, so a model the app provides is
/// never replaced by accident.
#[derive(Default)]
pub(crate) struct LoadedLocal {
    chat: Option<String>,
    embed: Option<String>,
}

impl Assistant {
    /// The answer model the user picked: the model of a "Local model"
    /// engine for questions or the shared one.
    fn wanted_chat(&self) -> Option<String> {
        [Some(Feature::Ask), None]
            .into_iter()
            .map(|f| self.engine_config(f))
            .find(|c| c.engine == EngineKind::Local && !c.model.trim().is_empty())
            .map(|c| c.model.trim().to_owned())
    }

    /// Loads the installed local models into llama.cpp: the answer model
    /// the user picked (else the catalog default) as the local model, and
    /// an embedding model as the embedder. Call it at start and after a
    /// download, a deletion or a change of model or context length; a
    /// model that is loaded already stays. Blocking (loading takes
    /// seconds): run it off the main thread. Without llama.cpp in the
    /// core it only reports which models it would use.
    pub fn load_local_models(&self, ram_bytes: u64) -> LocalStatus {
        let models = self.lib.local_models(ram_bytes);
        let chat = choose(&models, LocalKind::Chat, self.wanted_chat().as_deref());
        let embed = choose(&models, LocalKind::Embed, None);
        #[cfg_attr(not(feature = "llama"), allow(unused_mut))]
        let mut status = LocalStatus {
            runtime: local_runtime(),
            chat: chat.map(|m| m.id.clone()),
            embed: embed.map(|m| m.id.clone()),
            error: None,
        };
        #[cfg(feature = "llama")]
        {
            let mut loaded = lock(&self.loaded_local);
            let context = self.settings().context_tokens;
            let found = |m: &LocalModel| self.lib.local_model_file(m.kind, &m.id);
            // Answers.
            match chat.and_then(|m| Some((m, found(m)?))) {
                Some((m, (path, inst))) => {
                    let context = m
                        .manifest
                        .as_ref()
                        .map(|x| x.context_tokens)
                        .filter(|n| *n > 0)
                        .map_or(context, |n| context.min(n));
                    let key = format!("{}@{}:{context}", m.id, inst.version);
                    if loaded.chat.as_deref() != Some(key.as_str()) {
                        // Free the old model before loading the next one
                        // (only one the core loaded itself).
                        if loaded.chat.take().is_some() {
                            self.set_local_model(None);
                        }
                        match super::llama::Llama::open_chat(&path, &m.id, context) {
                            Ok(model) => {
                                self.set_local_model(Some(std::sync::Arc::new(model)));
                                loaded.chat = Some(key);
                            }
                            Err(e) => {
                                status.chat = None;
                                status.error = Some(e.to_string());
                            }
                        }
                    }
                }
                None => {
                    status.chat = None;
                    if loaded.chat.take().is_some() {
                        self.set_local_model(None);
                    }
                }
            }
            // Vectors.
            match embed.and_then(|m| Some((m, found(m)?))) {
                Some((m, (path, inst))) => {
                    let key = format!("{}@{}", m.id, inst.version);
                    if loaded.embed.as_deref() != Some(key.as_str()) {
                        if loaded.embed.take().is_some() {
                            self.set_embedder(None);
                        }
                        let (q, p) = m
                            .manifest
                            .as_ref()
                            .map(|x| (x.query_prefix.as_str(), x.passage_prefix.as_str()))
                            .unwrap_or_default();
                        match super::llama::Llama::open_embed(&path, &m.id, &key, q, p) {
                            Ok(model) => {
                                self.set_embedder(Some(std::sync::Arc::new(model)));
                                loaded.embed = Some(key);
                            }
                            Err(e) => {
                                status.embed = None;
                                status.error.get_or_insert(e.to_string());
                            }
                        }
                    }
                }
                None => {
                    status.embed = None;
                    if loaded.embed.take().is_some() {
                        self.set_embedder(None);
                    }
                }
            }
        }
        status
    }

    /// Frees the models [`Self::load_local_models`] loaded, for example
    /// when the system is short of memory.
    pub fn unload_local_models(&self) {
        let mut loaded = lock(&self.loaded_local);
        if loaded.chat.take().is_some() {
            self.set_local_model(None);
        }
        if loaded.embed.take().is_some() {
            self.set_embedder(None);
        }
    }
}
