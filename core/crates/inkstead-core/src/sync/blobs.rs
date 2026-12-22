// SPDX-License-Identifier: GPL-3.0-or-later

//! Files that are not CRDT documents (images, PDFs, EPUBs, anything else)
//! travel as encrypted blobs (SYN-18), over every transport: the server,
//! LAN peers and cloud folders. See `docs/formats/sync-client.md` (Files).
//!
//! - Blob id: keyed BLAKE3 (`bid` subkey of the first epoch) over the
//!   plaintext, lowercase hex in the manifest. A device computes it from
//!   the file itself and sets `blob: {id, size}` in the manifest right away;
//!   no transport is needed for that. Items without one (imported before
//!   sync was on, or by an older build) get one on the next pass.
//! - Stored and sent bytes ("sealed"): `u32 BE epoch ‖ nonce ‖
//!   XChaCha20-Poly1305(content)` with the `blob` subkey of that epoch and
//!   the blob id (32 bytes) as associated data. The nonce is the first 24
//!   bytes of `BLAKE3-keyed(blob subkey, "inkstead-blob-nonce-v1" ‖ id)`,
//!   so a blob sealed twice in the same epoch gives the same bytes: a
//!   download cut off halfway goes on from where it stopped, whichever
//!   device sends the rest.
//! - A device that wants a blob takes it from whichever transport has it
//!   first; one download per blob at a time ([`BlobState::claim`]). What
//!   arrived is checked (decryption and the keyed hash), kept in
//!   `<app-data>/libraries/<id>/blobs/<id>` and written into the library.
//! - With a server, every blob a device has is also uploaded there (once;
//!   the server deduplicates), so devices that only use the server get it.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs;
use std::io::{Seek, SeekFrom, Write};
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use reqwest::Method;
use tokio::sync::watch;

use super::config::SyncConfig;
use super::crypto::{decrypt, encrypt_with_nonce, library_subkey, subkey};
use super::engine::Engine;
use super::trace;
use crate::error::{Error, IoContext, Result};
use crate::library::Library;
use crate::manifest::BlobRef;
use crate::tree::ItemKind;
use crate::util::{b64_encode, hex, unhex, write_atomic};

/// Largest file synced as a blob in this version.
pub(crate) const MAX_BLOB: u64 = 256 * 1024 * 1024;
/// Bytes of a sealed blob in one cloud part file.
pub(crate) const PART: usize = 4 * 1024 * 1024;
/// Bytes of a sealed blob in one LAN message. Small, so a change made while
/// a file is in transit waits behind one part at most, also on a slow
/// network: the session sends both over one connection.
pub(crate) const LAN_PART: usize = 256 * 1024;
const NONCE_LABEL: &[u8] = b"inkstead-blob-nonce-v1";
/// After an upload to the server failed, try again after this.
const SERVER_RETRY: Duration = Duration::from_secs(30);
/// After the server did not have a wanted blob, ask again after this, then
/// after twice as long each time up to [`MISS_MAX`]: the device that has
/// the file is often still uploading it.
const MISS_FIRST: Duration = Duration::from_secs(2);
const MISS_MAX: Duration = Duration::from_secs(60);

/// Test hooks: part size (0: [`PART`]) and a pause before each LAN part.
static TEST_PART: AtomicUsize = AtomicUsize::new(0);
static TEST_PART_DELAY_MS: AtomicU64 = AtomicU64::new(0);
/// Test hook: the bandwidth of the LAN in bytes per second (0: no limit).
static TEST_LAN_BPS: AtomicU64 = AtomicU64::new(0);

pub(crate) fn part_size() -> usize {
    match TEST_PART.load(Ordering::SeqCst) {
        0 => PART,
        n => n,
    }
}

pub(crate) fn lan_part_size() -> usize {
    match TEST_PART.load(Ordering::SeqCst) {
        0 => LAN_PART,
        n => n,
    }
}

/// Test hooks: how long one LAN part of `bytes` waits before it is sent
/// (a fixed pause, plus the time a slow network would take).
pub(crate) fn part_delay(bytes: usize) -> Option<Duration> {
    let fixed = TEST_PART_DELAY_MS.load(Ordering::SeqCst);
    let bps = TEST_LAN_BPS.load(Ordering::SeqCst);
    let wire = (bytes as u64 * 1000).checked_div(bps).unwrap_or(0);
    match fixed + wire {
        0 => None,
        ms => Some(Duration::from_millis(ms)),
    }
}

/// Where a blob came from, for the counters.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Via {
    Server,
    Lan,
    Cloud,
}

/// Blob bookkeeping shared by the transports of one library.
pub(crate) struct BlobState {
    claims: Mutex<HashSet<String>>,
    /// Bumped when blob references or blobs changed: LAN sessions and
    /// cloud folders look for work again.
    pub(crate) changed: watch::Sender<u64>,
    /// Blobs the server did not have: when to ask again, and the wait.
    server_misses: Mutex<HashMap<String, (Instant, Duration)>>,
    /// Uploads to the server that failed, by blob id: tried again after
    /// this time, so one file the server refuses neither stops the others
    /// nor is sent again on every pass.
    upload_failures: Mutex<HashMap<String, Instant>>,
    pub(crate) fetched_server: AtomicU64,
    pub(crate) fetched_lan: AtomicU64,
    pub(crate) fetched_cloud: AtomicU64,
    /// Sealed bytes received over the LAN.
    pub(crate) lan_bytes: AtomicU64,
}

impl Default for BlobState {
    fn default() -> Self {
        BlobState {
            claims: Mutex::new(HashSet::new()),
            changed: watch::channel(0).0,
            server_misses: Mutex::new(HashMap::new()),
            upload_failures: Mutex::new(HashMap::new()),
            fetched_server: AtomicU64::new(0),
            fetched_lan: AtomicU64::new(0),
            fetched_cloud: AtomicU64::new(0),
            lan_bytes: AtomicU64::new(0),
        }
    }
}

impl BlobState {
    /// Takes the download of `id` for one transport; false while another
    /// one has it.
    pub(crate) fn claim(&self, id: &str) -> bool {
        self.claims
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .insert(id.to_owned())
    }

    pub(crate) fn release(&self, id: &str) {
        self.claims
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(id);
    }

    pub(crate) fn bump(&self) {
        self.changed.send_modify(|v| *v += 1);
    }

    pub(crate) fn count(&self, via: Via) {
        let c = match via {
            Via::Server => &self.fetched_server,
            Via::Lan => &self.fetched_lan,
            Via::Cloud => &self.fetched_cloud,
        };
        c.fetch_add(1, Ordering::SeqCst);
    }
}

/// The keys blobs need.
#[derive(Clone)]
pub(crate) struct Keys {
    bid: [u8; 32],
    epoch: u32,
    blob: [u8; 32],
}

pub(crate) fn keys(cfg: &SyncConfig) -> Option<Keys> {
    let first = *cfg.shared.keys.keys().next()?;
    let epoch = cfg.shared.current_epoch();
    Some(Keys {
        bid: library_subkey(&cfg.shared.key(first)?, subkey::BID),
        epoch,
        blob: library_subkey(&cfg.shared.key(epoch)?, subkey::BLOB),
    })
}

/// The blob id of some plaintext, hex.
pub(crate) fn blob_id(keys: &Keys, bytes: &[u8]) -> String {
    hex(blake3::keyed_hash(&keys.bid, bytes).as_bytes())
}

/// The blob id of a file's content, hex; `None` when it can't be read.
pub(crate) fn id_of_file(keys: &Keys, path: &std::path::Path) -> Option<String> {
    super::files::hash_file(blake3::Hasher::new_keyed(&keys.bid), path)
}

fn nonce(blob_key: &[u8; 32], bid: &[u8]) -> [u8; 24] {
    let mut input = NONCE_LABEL.to_vec();
    input.extend_from_slice(bid);
    let h = blake3::keyed_hash(blob_key, &input);
    let mut out = [0u8; 24];
    out.copy_from_slice(&h.as_bytes()[..24]);
    out
}

/// The sealed form of a blob (see the module notes).
pub(crate) fn seal(keys: &Keys, id: &str, plain: &[u8]) -> Result<Vec<u8>> {
    let bid = unhex(id).ok_or_else(|| Error::Sync("invalid blob id".into()))?;
    let sealed = encrypt_with_nonce(&keys.blob, &nonce(&keys.blob, &bid), plain, &bid)?;
    let mut out = Vec::with_capacity(4 + sealed.len());
    out.extend_from_slice(&keys.epoch.to_be_bytes());
    out.extend_from_slice(&sealed);
    Ok(out)
}

/// The epoch a sealed blob starts with.
pub(crate) fn sealed_epoch(sealed: &[u8]) -> Option<u32> {
    Some(u32::from_be_bytes(sealed.get(..4)?.try_into().ok()?))
}

/// Opens a sealed blob and checks it is the blob `id`.
pub(crate) fn open(cfg: &SyncConfig, id: &str, sealed: &[u8]) -> Option<Vec<u8>> {
    let bid = unhex(id)?;
    let epoch = sealed_epoch(sealed)?;
    let key = cfg.shared.key(epoch)?;
    let plain = decrypt(&library_subkey(&key, subkey::BLOB), &sealed[4..], &bid).ok()?;
    let keys = keys(cfg)?;
    (blob_id(&keys, &plain) == id).then_some(plain)
}

// What the library has and wants.

fn blobs_dir(lib: &Library) -> Option<PathBuf> {
    lib.data_dir().map(|d| d.join("blobs"))
}

/// Blobs the manifest names whose file is neither in the library (or older
/// there) nor in the blobs folder, one per id.
pub(crate) fn wanted(lib: &Library) -> Vec<BlobRef> {
    let tree = lib.tree();
    let holding = super::files::Holding::of(lib);
    let mut out: BTreeMap<String, BlobRef> = BTreeMap::new();
    for (id, path) in &tree.paths {
        let Some(entry) = tree.entry(id) else {
            continue;
        };
        if entry.kind != ItemKind::File {
            continue;
        }
        let Some(blob) = &entry.blob else { continue };
        if blob.size > MAX_BLOB || !valid_id(&blob.id) || out.contains_key(&blob.id) {
            continue;
        }
        let here = crate::paths::fs_path(lib.root(), path).is_file() && !holding.behind(entry);
        if here || lib.blob_file(&blob.id).is_some() {
            continue;
        }
        out.insert(blob.id.clone(), blob.clone());
    }
    for book in lib.notebook_assets() {
        for (src, blob) in &book.refs {
            if !asset_ref_ok(src, blob) || out.contains_key(&blob.id) {
                continue;
            }
            if crate::vault::files::file_exists(&book.dir.join(src))
                || lib.blob_file(&blob.id).is_some()
            {
                continue;
            }
            out.insert(blob.id.clone(), blob.clone());
        }
    }
    super::derived::wanted(lib, &mut out);
    out.into_values().collect()
}

/// A file in a notebook folder that syncs as a blob: a picture or sticker
/// in `assets/`, or a recording in `audio/` (M5).
fn is_notebook_blob(src: &str) -> bool {
    crate::assets::is_asset_src(src) || crate::audio::is_audio_src(src)
}

/// A notebook asset reference worth syncing: an asset name, a blob id and
/// a size within the limit.
fn asset_ref_ok(src: &str, blob: &BlobRef) -> bool {
    is_notebook_blob(src) && valid_id(&blob.id) && blob.size <= MAX_BLOB
}

/// Blobs this device may be able to give: the manifest names them and the
/// file is in the library or the blobs folder (checked when read).
pub(crate) fn local_refs(lib: &Library) -> Vec<BlobRef> {
    let tree = lib.tree();
    let holding = super::files::Holding::of(lib);
    let mut out: BTreeMap<String, BlobRef> = BTreeMap::new();
    for (id, path) in &tree.paths {
        let Some(entry) = tree.entry(id) else {
            continue;
        };
        if entry.kind != ItemKind::File {
            continue;
        }
        let Some(blob) = &entry.blob else { continue };
        if blob.size > MAX_BLOB || !valid_id(&blob.id) {
            continue;
        }
        let here = crate::paths::fs_path(lib.root(), path).is_file() && !holding.behind(entry);
        if here || lib.blob_file(&blob.id).is_some() {
            out.insert(blob.id.clone(), blob.clone());
        }
    }
    for book in lib.notebook_assets() {
        for (src, blob) in &book.refs {
            if asset_ref_ok(src, blob)
                && (book.dir.join(src).is_file() || lib.blob_file(&blob.id).is_some())
            {
                out.insert(blob.id.clone(), blob.clone());
            }
        }
    }
    super::derived::local_refs(lib, &mut out);
    out.into_values().collect()
}

/// The plaintext of blob `id`, from the blobs folder or a library file
/// with that reference, after checking its hash.
pub(crate) fn source(lib: &Library, keys: &Keys, id: &str) -> Option<Vec<u8>> {
    if let Some(path) = lib.blob_file(id)
        && let Ok(bytes) = fs::read(&path)
        && blob_id(keys, &bytes) == id
    {
        return Some(bytes);
    }
    let tree = lib.tree();
    for (item, path) in &tree.paths {
        let Some(entry) = tree.entry(item) else {
            continue;
        };
        if entry.kind != ItemKind::File || entry.blob.as_ref().is_none_or(|b| b.id != id) {
            continue;
        }
        let abs = crate::paths::fs_path(lib.root(), path);
        if let Ok(bytes) = fs::read(&abs)
            && blob_id(keys, &bytes) == id
        {
            return Some(bytes);
        }
    }
    for book in lib.notebook_assets() {
        for (src, blob) in &book.refs {
            if blob.id != id || !is_notebook_blob(src) {
                continue;
            }
            if let Ok(bytes) = crate::vault::files::read(&book.dir.join(src))
                && blob_id(keys, &bytes) == id
            {
                return Some(bytes);
            }
        }
    }
    super::derived::source(lib, keys, id)
}

/// Takes the references of the files on this device away when a new sync
/// space starts: its keys make other ids, so no device could ever send what
/// the old ones name. The first pass gives the files new ones.
pub(crate) fn forget_refs(lib: &Library) -> Result<()> {
    let _tree = lib.lock_tree();
    let mut changed = super::files::forget_refs(lib);
    for book in lib.notebook_assets() {
        for src in book.refs.keys() {
            if crate::vault::files::file_exists(&book.dir.join(src)) {
                changed |= lib
                    .manifest
                    .clear_asset(&book.item, src, crate::crdt::origin::LOCAL_UI);
            }
        }
    }
    if changed {
        lib.commit_manifest()?;
    }
    Ok(())
}

/// Gives every file whose content has no blob reference one: file items
/// (new or changed, `files.rs`), notebook assets and derived files. True
/// when the manifest changed. Nothing once sync `stopped` (asked under the
/// tree lock): a pass that still runs then has the keys of the old space.
pub(crate) fn assign_refs(lib: &Library, keys: &Keys, stopped: &dyn Fn() -> bool) -> Result<bool> {
    let mut changed = super::files::assign_refs(lib, keys, stopped)?;
    // Notebook assets (images, sticker art, recordings) on disk without a
    // reference.
    for book in lib.notebook_assets() {
        let mut new_refs = Vec::new();
        for folder in [crate::assets::DIR, crate::audio::DIR] {
            let dir = book.dir.join(folder);
            let Ok(files) = fs::read_dir(&dir) else {
                continue;
            };
            for file in files.filter_map(|f| f.ok()) {
                let Some(name) = file.file_name().to_str().map(str::to_owned) else {
                    continue;
                };
                // In an encrypted notebook the reference is to the plain name.
                let name = name
                    .strip_suffix(crate::vault::ENCRYPTED_EXT)
                    .map(str::to_owned)
                    .unwrap_or(name);
                let src = format!("{folder}/{name}");
                if !is_notebook_blob(&src)
                    || book.refs.contains_key(&src)
                    || book.gone.contains(&src)
                {
                    continue;
                }
                let Ok(meta) = file.metadata() else { continue };
                if !meta.is_file() || meta.len() == 0 || meta.len() > MAX_BLOB {
                    continue;
                }
                let Ok(bytes) = crate::vault::files::read(&book.dir.join(&src)) else {
                    continue;
                };
                new_refs.push((
                    src,
                    BlobRef {
                        id: blob_id(keys, &bytes),
                        size: bytes.len() as u64,
                    },
                ));
            }
        }
        if !new_refs.is_empty() {
            changed |= lib.set_asset_refs(&book.item, &new_refs, stopped)?;
        }
    }
    changed |= super::derived::assign_refs(lib, keys, stopped)?;
    Ok(changed)
}

// Downloads in parts (LAN and cloud folders).

/// A blob id as the manifest holds it: 64 lowercase hex digits (never a
/// path).
pub(crate) fn valid_id(id: &str) -> bool {
    id.len() == 64
        && id
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
}

fn part_paths(lib: &Library, id: &str) -> Option<(PathBuf, PathBuf)> {
    if !valid_id(id) {
        return None;
    }
    let dir = blobs_dir(lib)?;
    Some((
        dir.join(format!("{id}.part")),
        dir.join(format!("{id}.part.json")),
    ))
}

/// A download cut off earlier: bytes so far, the sealed total and the
/// epoch it was sealed in.
pub(crate) fn partial(lib: &Library, id: &str) -> Option<(u64, u64, u32)> {
    let (part, meta) = part_paths(lib, id)?;
    let total = serde_json::from_slice::<serde_json::Value>(&fs::read(meta).ok()?)
        .ok()?
        .get("total")?
        .as_u64()?;
    let len = fs::metadata(&part).ok()?.len();
    let mut head = [0u8; 4];
    let mut f = fs::File::open(&part).ok()?;
    std::io::Read::read_exact(&mut f, &mut head).ok()?;
    Some((len, total, u32::from_be_bytes(head)))
}

/// Writes received sealed bytes at `offset` (0 starts over). Returns the
/// bytes there are now, or `None` when `offset` is not where the download
/// stands.
pub(crate) fn write_part(
    lib: &Library,
    id: &str,
    offset: u64,
    total: u64,
    data: &[u8],
) -> Result<Option<u64>> {
    let (part, meta) =
        part_paths(lib, id).ok_or_else(|| Error::Sync("no app data folder".into()))?;
    let dir = part.parent().map(PathBuf::from).unwrap_or_default();
    fs::create_dir_all(&dir).at(&dir)?;
    if offset == 0 {
        write_atomic(&meta, format!("{{\"v\":1,\"total\":{total}}}").as_bytes())?;
        fs::write(&part, data).at(&part)?;
        return Ok(Some(data.len() as u64));
    }
    let len = fs::metadata(&part).map(|m| m.len()).unwrap_or(0);
    if len != offset || partial(lib, id).is_none_or(|p| p.1 != total) {
        return Ok(None);
    }
    let mut f = fs::OpenOptions::new().write(true).open(&part).at(&part)?;
    f.seek(SeekFrom::Start(offset)).at(&part)?;
    f.write_all(data).at(&part)?;
    Ok(Some(offset + data.len() as u64))
}

/// Drops a download.
pub(crate) fn drop_part(lib: &Library, id: &str) {
    if let Some((part, meta)) = part_paths(lib, id) {
        let _ = fs::remove_file(part);
        let _ = fs::remove_file(meta);
    }
}

/// A download is complete: checks it, keeps the plaintext in the blobs
/// folder and drops the part. False when it does not check out (dropped).
pub(crate) fn finish_part(lib: &Library, cfg: &SyncConfig, id: &str) -> Result<bool> {
    let (part, _) = part_paths(lib, id).ok_or_else(|| Error::Sync("no app data folder".into()))?;
    let sealed = fs::read(&part).at(&part)?;
    let ok = match open(cfg, id, &sealed) {
        Some(plain) => {
            keep(lib, id, &plain)?;
            true
        }
        None => false,
    };
    drop_part(lib, id);
    Ok(ok)
}

/// Keeps a checked blob in the blobs folder.
pub(crate) fn keep(lib: &Library, id: &str, plain: &[u8]) -> Result<()> {
    if !valid_id(id) {
        return Err(Error::Sync("invalid blob id".into()));
    }
    let dir = blobs_dir(lib).ok_or_else(|| Error::Sync("no app data folder".into()))?;
    fs::create_dir_all(&dir).at(&dir)?;
    write_atomic(&dir.join(id), plain)
}

/// Writes files whose blobs arrived into the library, off the async
/// threads.
pub(crate) async fn arrived(lib: Arc<Library>) {
    let _ = tokio::task::spawn_blocking(move || {
        place_assets(&lib);
        super::derived::place(&lib);
        if let Some(keys) = lib.sync_engine().and_then(|e| keys(&e.config())) {
            super::files::place(&lib, &keys);
        }
        let _ = lib.write_tree();
        // The next pass writes down what this device holds now.
        if let Some(engine) = lib.sync_engine() {
            engine.run_blobs();
        }
    })
    .await;
}

/// Images, which other notebooks share; recordings are only fetched.
fn is_image(src: &str) -> bool {
    src.starts_with(&format!("{}/", crate::assets::DIR))
}

/// Copies arrived notebook assets from the blobs folder into their
/// notebooks, and tells the apps, which drew a gray box until now.
pub(crate) fn place_assets(lib: &Library) {
    place(lib, |_| true);
}

fn place(lib: &Library, wanted: impl Fn(&str) -> bool) {
    for book in lib.notebook_assets() {
        let mut placed = false;
        for (src, blob) in &book.refs {
            if !asset_ref_ok(src, blob) || !wanted(src) {
                continue;
            }
            let dest = book.dir.join(src);
            if crate::vault::files::file_exists(&dest) {
                continue;
            }
            let Some(from) = lib.blob_file(&blob.id) else {
                continue;
            };
            let Ok(bytes) = fs::read(&from) else { continue };
            if let Some(dir) = dest.parent()
                && fs::create_dir_all(dir).is_ok()
                && write_atomic(&dest, &bytes).is_ok()
            {
                placed = true;
            }
        }
        if placed {
            trace::event("asset_placed", format_args!("notebook={}", book.path));
            lib.notify(
                crate::library::ChangeKind::Document,
                Some(book.path.clone()),
            );
        }
    }
}

// The pass every transport shares, and the server part of it.

fn server_path(space_id: &[u8], bid: &[u8]) -> String {
    format!(
        "/v1/spaces/{}/blobs/{}",
        b64_encode(space_id),
        b64_encode(bid)
    )
}

pub(crate) const ON_SERVER_PREFIX: &str = "blob_srv:";

fn on_server_key(id: &str) -> String {
    format!("{ON_SERVER_PREFIX}{id}")
}

/// Library-relative paths of files in the manifest that cannot be uploaded from
/// this device right now (missing locally or over [`MAX_BLOB`]), sorted.
pub(crate) fn unmovable_paths(lib: &Library) -> Vec<String> {
    let mut out = std::collections::BTreeSet::new();
    let tree = lib.tree();
    for (id, path) in &tree.paths {
        let Some(entry) = tree.entry(id) else {
            continue;
        };
        if entry.kind != ItemKind::File || entry.trashed_at.is_some() {
            continue;
        }
        let Some(blob) = &entry.blob else { continue };
        let missing =
            !crate::paths::fs_path(lib.root(), path).is_file() && lib.blob_file(&blob.id).is_none();
        if missing || blob.size > MAX_BLOB {
            out.insert(path.clone());
        }
    }
    for book in lib.notebook_assets() {
        for (src, blob) in &book.refs {
            if !is_notebook_blob(src) || !valid_id(&blob.id) {
                continue;
            }
            let missing = !crate::vault::files::file_exists(&book.dir.join(src))
                && lib.blob_file(&blob.id).is_none();
            if missing || blob.size > MAX_BLOB {
                out.insert(format!("{}/{src}", book.path));
            }
        }
    }
    out.into_iter().collect()
}

/// One round: references for new files, then uploads to and downloads
/// from the server when there is one. LAN peers and cloud folders are
/// told to look for work.
pub(crate) async fn pass(engine: &Arc<Engine>) -> Result<()> {
    let Some(lib) = engine.lib_arc() else {
        return Ok(());
    };
    let cfg = engine.config();
    let Some(keys) = keys(&cfg) else {
        return Ok(());
    };
    let (l, k, e) = (Arc::clone(&lib), keys.clone(), Arc::clone(engine));
    let assigned = tokio::task::spawn_blocking(move || assign_refs(&l, &k, &|| e.is_stopped()))
        .await
        .map_err(|_| Error::Sync("saving a file reference failed".into()))??;
    let blobs = &engine.mesh.blobs;
    if assigned {
        blobs.bump();
        engine.mesh.wake_links();
    }
    if engine.has_server() {
        server_pass(engine, &lib, &cfg, &keys).await?;
    }
    // A notebook can arrive after the blob of its image, when the same
    // bytes came for another notebook: nothing is fetched, but the image
    // still has to be copied in.
    // The same goes for the new content of a changed file.
    let l = Arc::clone(&lib);
    let _ = tokio::task::spawn_blocking(move || {
        place(&l, is_image);
        super::files::place(&l, &keys);
    })
    .await;
    blobs.bump();
    Ok(())
}

async fn server_pass(
    engine: &Arc<Engine>,
    lib: &Arc<Library>,
    cfg: &SyncConfig,
    keys: &Keys,
) -> Result<()> {
    let store = &engine.mesh.store;
    let blobs = &engine.mesh.blobs;
    let now = Instant::now();
    let uploads: Vec<BlobRef> = {
        let failed = blobs
            .upload_failures
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        local_refs(lib)
            .into_iter()
            .filter(|b| store.get(&on_server_key(&b.id)).is_none())
            .filter(|b| failed.get(&b.id).is_none_or(|t| now >= *t))
            .collect()
    };
    let downloads: Vec<BlobRef> = {
        let misses = blobs
            .server_misses
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        wanted(lib)
            .into_iter()
            .filter(|b| misses.get(&b.id).is_none_or(|(t, _)| now >= *t))
            .collect()
    };
    if uploads.is_empty() && downloads.is_empty() {
        return Ok(());
    }
    let token = engine.api.device_token(&cfg.device()).await?;

    let mut upload_error = None;
    for blob in uploads {
        let Some(bid) = unhex(&blob.id) else { continue };
        let path = server_path(&cfg.shared.space_id, &bid);
        if engine.api.blob_complete(&path, &token).await {
            let _ = store.set(&on_server_key(&blob.id), b"1");
            continue;
        }
        let (l, k, id) = (Arc::clone(lib), keys.clone(), blob.id.clone());
        let sealed = tokio::task::spawn_blocking(move || {
            source(&l, &k, &id).map(|plain| seal(&k, &id, &plain))
        })
        .await
        .map_err(|_| Error::Sync("reading a file failed".into()))?;
        let Some(sealed) = sealed else { continue };
        let body = sealed?;
        let len = body.len();
        let started = Instant::now();
        let sent = engine
            .api
            .bytes(
                Method::PUT,
                &path,
                Some(&token),
                Some((body, vec![("Upload-Length", len.to_string())])),
            )
            .await;
        trace::event(
            "blob_upload",
            format_args!(
                "via=server id={} bytes={len} ms={} ok={}",
                &blob.id[..8],
                started.elapsed().as_millis(),
                sent.is_ok()
            ),
        );
        match sent {
            Ok(_) => {
                let _ = store.set(&on_server_key(&blob.id), b"1");
            }
            Err(e) => {
                blobs
                    .upload_failures
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .insert(blob.id.clone(), Instant::now() + SERVER_RETRY);
                upload_error = Some(e);
            }
        }
    }

    let mut fetched = false;
    let mut next_try: Option<Duration> = None;
    for blob in downloads {
        if lib.blob_file(&blob.id).is_some() || !blobs.claim(&blob.id) {
            continue;
        }
        let started = Instant::now();
        let result = async {
            let bid = unhex(&blob.id)?;
            let (_, body) = engine
                .api
                .bytes(
                    Method::GET,
                    &server_path(&cfg.shared.space_id, &bid),
                    Some(&token),
                    None,
                )
                .await
                .ok()?;
            // Checking and keeping a large file takes a while: off the
            // async threads, which carry the live changes.
            let (l, cfg, id) = (Arc::clone(lib), engine.config(), blob.id.clone());
            tokio::task::spawn_blocking(move || {
                open(&cfg, &id, &body).map(|plain| keep(&l, &id, &plain).map(|_| plain.len()))
            })
            .await
            .ok()?
        }
        .await;
        trace::event(
            "blob_done",
            format_args!(
                "via=server id={} ms={} ok={}",
                &blob.id[..8],
                started.elapsed().as_millis(),
                matches!(result, Some(Ok(_)))
            ),
        );
        match result {
            Some(stored) => {
                blobs.release(&blob.id);
                stored?;
                // The server has it: no need to upload it there.
                let _ = engine.mesh.store.set(&on_server_key(&blob.id), b"1");
                blobs.count(Via::Server);
                fetched = true;
            }
            None => {
                blobs.release(&blob.id);
                let mut misses = blobs
                    .server_misses
                    .lock()
                    .unwrap_or_else(|e| e.into_inner());
                let wait = misses
                    .get(&blob.id)
                    .map_or(MISS_FIRST, |(_, w)| (*w * 2).min(MISS_MAX));
                misses.insert(blob.id.clone(), (Instant::now() + wait, wait));
                next_try = Some(next_try.map_or(wait, |t| t.min(wait)));
            }
        }
    }
    if let Some(wait) = next_try {
        // Ask again then, without waiting for the next periodic pass.
        let engine = Arc::downgrade(engine);
        super::runtime().spawn(async move {
            tokio::time::sleep(wait).await;
            if let Some(engine) = engine.upgrade() {
                engine.run_blobs();
            }
        });
    }
    if fetched {
        arrived(Arc::clone(lib)).await;
    }
    match upload_error {
        Some(e) => Err(e),
        None => Ok(()),
    }
}

impl Library {
    /// Test hook: blobs fetched from the server, LAN peers and cloud
    /// folders, and sealed bytes received over the LAN.
    #[doc(hidden)]
    pub fn blob_stats_for_test(&self) -> (u64, u64, u64, u64) {
        match self.sync_engine() {
            Some(e) => {
                let b = &e.mesh.blobs;
                (
                    b.fetched_server.load(Ordering::SeqCst),
                    b.fetched_lan.load(Ordering::SeqCst),
                    b.fetched_cloud.load(Ordering::SeqCst),
                    b.lan_bytes.load(Ordering::SeqCst),
                )
            }
            None => (0, 0, 0, 0),
        }
    }

    /// Test hook: the part size for LAN and cloud transfers (0: the
    /// default) and a pause before each LAN part. Process-wide.
    #[doc(hidden)]
    pub fn set_blob_parts_for_test(part_bytes: usize, delay_ms: u64) {
        TEST_PART.store(part_bytes, Ordering::SeqCst);
        TEST_PART_DELAY_MS.store(delay_ms, Ordering::SeqCst);
    }

    /// Test hook: makes LAN parts take as long as on a network of
    /// `bytes_per_sec` (0: no limit). Process-wide.
    #[doc(hidden)]
    pub fn set_lan_bandwidth_for_test(bytes_per_sec: u64) {
        TEST_LAN_BPS.store(bytes_per_sec, Ordering::SeqCst);
    }

    /// Test hook: the blob reference of a file item, `(id, size)`.
    #[doc(hidden)]
    pub fn blob_ref_for_test(&self, path: &str) -> Option<(String, u64)> {
        let id = self.item_id(path)?;
        let tree = self.tree();
        let blob = tree.entry(&id)?.blob.clone()?;
        Some((blob.id, blob.size))
    }

    /// Test hook: bytes of downloads cut off and kept to go on with.
    #[doc(hidden)]
    pub fn blob_partial_bytes_for_test(&self) -> u64 {
        let Some(dir) = blobs_dir(self) else { return 0 };
        fs::read_dir(dir)
            .into_iter()
            .flatten()
            .flatten()
            .filter(|e| e.file_name().to_string_lossy().ends_with(".part"))
            .filter_map(|e| e.metadata().ok())
            .map(|m| m.len())
            .sum()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn local_file_refs_skip_malformed_blob_ids() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let valid = BlobRef {
            id: "ab".repeat(32),
            size: 3,
        };
        let malformed = BlobRef {
            id: "ab".into(),
            size: 3,
        };
        for (name, blob) in [("valid.pdf", &valid), ("malformed.pdf", &malformed)] {
            fs::write(dir.path().join(name), b"pdf").unwrap();
            lib.set_blob(&lib.item_id(name).unwrap(), blob).unwrap();
        }

        assert_eq!(local_refs(&lib), vec![valid]);
    }
}
