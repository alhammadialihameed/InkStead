// SPDX-License-Identifier: GPL-3.0-or-later

//! The pipeline every transport shares (SYN-04, SYN-09, SYN-29).
//!
//! - **Sealing**: local updates wait in the outbox. [`seal`] merges the
//!   unsealed ones per document, gives each a `client_msg_id` and builds
//!   its signed, encrypted envelope once. The envelope goes into the
//!   [`Store`]; with a server the outbox row stays until the server
//!   acknowledges it, without one it is removed.
//! - **Ingest**: envelopes from the server, LAN peers and cloud folders
//!   all end in [`ingest_opened`], which skips any `(sender, msg)` already
//!   in the store, applies the rest as one batch and stores them, so LAN
//!   peers can be given them in turn.
//! - **Members**: the roster ([`Roster`]) together with the server's
//!   device list, when there is a server.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::{envelope_aad, envelope_signing_bytes};
use inkstead_sync_proto::v1::{self as pb, DeviceAction, Kind};
use tokio::sync::watch;
use yrs::updates::decoder::Decode;
use yrs::updates::encoder::Encode;

use super::cloud::CloudLink;
use super::config::SyncConfig;
use super::crypto::{
    decrypt_detached_nonce, doc_tag, library_subkey, person_meta_key, random, seal as seal_box,
    subkey, unpack_payload, verify,
};
use super::engine::{Engine, open_meta, seal_meta};
use super::lan::Lan;
use super::pairing::Pending;
use super::roster::{Member, Roster};
use super::store::Store;
use super::trace;
use super::transport::{LanPeer, Link, Transport};
use super::{DeviceInfo, PairingRequest, SyncState};
use crate::error::{Error, Result};
use crate::util::{b64_encode, now_ms};

pub(crate) const ROSTER_KEY: &str = "roster";
const BASELINE_KEY: &str = "baseline";
const WAITING_FOR_VAULT: &str = "waiting_for_vault";
pub(crate) const LAN_ENABLED_KEY: &str = "lan_enabled";
/// Local updates that arrive within this time are sealed together and go
/// out together (SYN-04).
const BATCH_WINDOW: std::time::Duration = std::time::Duration::from_millis(30);

/// An envelope that passed the checks, with what it carries.
pub(crate) struct Opened {
    pub env: pb::Envelope,
    pub doc: String,
    /// Yrs v1.
    pub update: Vec<u8>,
}

/// An offer to add a device over the LAN (the QR code's secret).
#[derive(Clone)]
pub(crate) struct LanOffer {
    pub pair_id: [u8; 16],
    pub secret: [u8; 32],
    pub expires_ms: i64,
}

pub(crate) struct Mesh {
    pub(crate) store: Store,
    seal_lock: Mutex<()>,
    ingest_lock: tokio::sync::Mutex<()>,
    /// Bumped when the store got envelopes (LAN peers send them on).
    pub(crate) changed: watch::Sender<u64>,
    /// Bumped when the roster changed.
    pub(crate) roster_changed: watch::Sender<u64>,
    roster: Mutex<Roster>,
    pub(crate) lan: Mutex<Option<Arc<Lan>>>,
    pub(crate) clouds: Mutex<Vec<Arc<CloudLink>>>,
    pub(crate) lan_offer: Mutex<Option<LanOffer>>,
    stopped: AtomicBool,
    pub(crate) paused: AtomicBool,
    pub(crate) online: AtomicBool,
    pub(crate) applied: AtomicU64,
    pub(crate) skipped: AtomicU64,
    /// Test hook: cloud poll interval in ms (0: the default).
    pub(crate) poll_ms: AtomicU64,
    /// Files in transit (SYN-18), whichever transport carries them.
    pub(crate) blobs: super::blobs::BlobState,
}

impl Mesh {
    pub(crate) fn open(data_dir: &std::path::Path) -> Result<Mesh> {
        let store = Store::open(data_dir)?;
        let roster = store
            .get(ROSTER_KEY)
            .and_then(|b| Roster::from_bytes(&b))
            .unwrap_or_else(Roster::new);
        Ok(Mesh {
            store,
            seal_lock: Mutex::new(()),
            ingest_lock: tokio::sync::Mutex::new(()),
            changed: watch::channel(0).0,
            roster_changed: watch::channel(0).0,
            roster: Mutex::new(roster),
            lan: Mutex::new(None),
            clouds: Mutex::new(Vec::new()),
            lan_offer: Mutex::new(None),
            stopped: AtomicBool::new(false),
            paused: AtomicBool::new(false),
            online: AtomicBool::new(true),
            applied: AtomicU64::new(0),
            skipped: AtomicU64::new(0),
            poll_ms: AtomicU64::new(0),
            blobs: Default::default(),
        })
    }

    pub(crate) fn stopped(&self) -> bool {
        self.stopped.load(Ordering::SeqCst)
    }

    pub(crate) fn lan(&self) -> Option<Arc<Lan>> {
        self.lan.lock().unwrap_or_else(|e| e.into_inner()).clone()
    }

    pub(crate) fn clouds(&self) -> Vec<Arc<CloudLink>> {
        self.clouds
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    fn links(&self) -> Vec<Arc<dyn Link>> {
        let mut out: Vec<Arc<dyn Link>> = Vec::new();
        if let Some(lan) = self.lan() {
            out.push(lan);
        }
        for c in self.clouds() {
            out.push(c);
        }
        out
    }

    pub(crate) fn wake_links(&self) {
        for l in self.links() {
            l.wake();
        }
    }

    pub(crate) fn stop(&self) {
        self.stopped.store(true, Ordering::SeqCst);
        if let Some(lan) = self.lan.lock().unwrap_or_else(|e| e.into_inner()).take() {
            lan.stop();
        }
        for c in std::mem::take(&mut *self.clouds.lock().unwrap_or_else(|e| e.into_inner())) {
            c.stop();
        }
        self.changed.send_modify(|v| *v += 1);
    }

    // The roster.

    pub(crate) fn roster(&self) -> Roster {
        self.roster
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    fn save_roster(&self, roster: &Roster) -> Result<()> {
        self.store.set(ROSTER_KEY, &roster.to_bytes())?;
        self.roster_changed.send_modify(|v| *v += 1);
        Ok(())
    }

    fn edit_roster(&self, f: impl FnOnce(&mut Roster)) -> Result<()> {
        let snapshot = {
            let mut r = self.roster.lock().unwrap_or_else(|e| e.into_inner());
            let before = r.clone();
            f(&mut r);
            (*r != before).then(|| r.clone())
        };
        match snapshot {
            Some(r) => self.save_roster(&r),
            None => Ok(()),
        }
    }

    /// Every device of the library and whether it was removed: the roster
    /// and the server's list (when there is one), together.
    pub(crate) fn members(&self, engine: &Engine) -> Vec<Member> {
        let cfg = engine.config();
        let mut out: BTreeMap<Vec<u8>, Member> = BTreeMap::new();
        for m in self.roster().members(&cfg.shared.person_id()) {
            out.insert(m.device_pk.clone(), m);
        }
        if let Some(list) = engine.device_list() {
            for d in &list.devices {
                let slot = out.entry(d.device_pk.clone()).or_insert_with(|| Member {
                    device_pk: d.device_pk.clone(),
                    box_pk: d.box_pk.clone(),
                    sealed_meta: d.sealed_meta.clone(),
                    at_ms: d.added_ms,
                    removed: false,
                });
                slot.removed |= d.revoked;
                if slot.at_ms == 0 && d.added_ms > 0 {
                    slot.at_ms = d.added_ms;
                }
                if slot.box_pk.is_empty() {
                    slot.box_pk = d.box_pk.clone();
                    slot.sealed_meta = d.sealed_meta.clone();
                }
            }
        }
        out.into_values().collect()
    }

    pub(crate) fn active_members(&self, engine: &Engine) -> HashMap<Vec<u8>, Member> {
        self.members(engine)
            .into_iter()
            .filter(|m| !m.removed)
            .map(|m| (m.device_pk.clone(), m))
            .collect()
    }

    /// The device whose box key is `box_pk`, if it is an active device of
    /// this person or of another member of a shared library (checked from
    /// the membership log, `docs/collaboration.md` 5).
    pub(crate) fn device_by_box(&self, engine: &Engine, box_pk: &[u8]) -> Option<Vec<u8>> {
        self.active_members(engine)
            .into_values()
            .find(|m| m.box_pk == box_pk)
            .map(|m| m.device_pk)
            .or_else(|| engine.collab.device_by_box(box_pk))
    }

    /// Makes sure this device is in the roster.
    pub(crate) fn ensure_self(&self, engine: &Engine) -> Result<()> {
        let cfg = engine.config();
        let me = cfg.device().public;
        let person = cfg.shared.person_id();
        let present = self
            .roster()
            .members(&person)
            .iter()
            .any(|m| m.device_pk == me);
        if present {
            return Ok(());
        }
        let meta = seal_meta(
            &person_meta_key(&cfg.shared.identity_seed()),
            &cfg.device_name,
            &cfg.platform,
        )?;
        let identity = cfg.shared.identity();
        let boxes = cfg.boxes().public;
        let created = if cfg.created_ms > 0 {
            cfg.created_ms
        } else {
            now_ms()
        };
        self.edit_roster(|r| {
            r.add_entry(&identity, DeviceAction::Add, &me, &boxes, meta, created);
        })
    }

    /// Merges a roster from elsewhere, then takes any new key sealed for
    /// this device. True when this device has been removed.
    pub(crate) fn merge_roster(&self, engine: &Engine, other: &Roster) -> Result<bool> {
        let cfg = engine.config();
        let person = cfg.shared.person_id();
        let mut changed = false;
        self.edit_roster(|r| changed = r.merge(other, &person))?;
        if changed {
            self.open_keys(engine)?;
            super::collab::lan_roster_changed(engine);
            engine.notify_status_change();
        }
        let me = cfg.device().public.to_vec();
        let removed = self
            .roster()
            .members(&person)
            .iter()
            .any(|m| m.device_pk == me && m.removed);
        if removed {
            engine.set_state_message(
                SyncState::Error,
                Some("This device was removed from sync on another device.".into()),
            );
        }
        Ok(removed)
    }

    /// Opens keyboxes in the roster meant for this device.
    pub(crate) fn open_keys(&self, engine: &Engine) -> Result<()> {
        let cfg = engine.config();
        let me = cfg.device().public;
        let opener = cfg.boxes();
        let mut found = Vec::new();
        for (epoch, sealed) in self.roster().keyboxes_for(&cfg.shared.person_id(), &me) {
            if cfg.shared.key(epoch).is_some() {
                continue;
            }
            if let Ok(key) = opener.open(&sealed)
                && let Ok(key) = <[u8; 32]>::try_from(key.as_slice())
            {
                found.push((epoch, key));
            }
        }
        if !found.is_empty() {
            engine.update_config(|c| {
                for (epoch, key) in &found {
                    c.shared.set_key(*epoch, key);
                }
            })?;
        }
        Ok(())
    }

    /// Adds a device (after its user approved): an `ADD` entry and a
    /// keybox for every epoch, in the roster.
    pub(crate) fn add_device(
        &self,
        engine: &Engine,
        device_pk: &[u8],
        box_pk: &[u8],
        name: &str,
        platform: &str,
    ) -> Result<()> {
        let cfg = engine.config();
        let identity = cfg.shared.identity();
        let meta = seal_meta(
            &person_meta_key(&cfg.shared.identity_seed()),
            name,
            platform,
        )?;
        let mut boxes = Vec::new();
        for epoch in cfg.shared.keys.keys() {
            if let Some(key) = cfg.shared.key(*epoch) {
                boxes.push((*epoch, seal_box(&key, box_pk)?));
            }
        }
        let at = now_ms();
        self.edit_roster(|r| {
            r.add_entry(&identity, DeviceAction::Add, device_pk, box_pk, meta, at);
            for (epoch, sealed) in &boxes {
                r.add_keybox(&identity, *epoch, device_pk, sealed);
            }
        })?;
        super::collab::lan_roster_changed(engine);
        Ok(())
    }

    /// Removes a device without a server: a `REMOVE` entry and a new key
    /// for the devices that remain (SYN-08).
    pub(crate) fn revoke(&self, engine: &Engine, device_pk: &[u8]) -> Result<()> {
        let cfg = engine.config();
        let identity = cfg.shared.identity();
        let epoch = cfg.shared.current_epoch() + 1;
        let key: [u8; 32] = random();
        let remaining: Vec<Member> = self
            .active_members(engine)
            .into_values()
            .filter(|m| m.device_pk != device_pk)
            .collect();
        let mut boxes = Vec::new();
        for m in &remaining {
            boxes.push((m.device_pk.clone(), seal_box(&key, &m.box_pk)?));
        }
        let at = now_ms();
        self.edit_roster(|r| {
            r.add_entry(
                &identity,
                DeviceAction::Remove,
                device_pk,
                &[],
                Vec::new(),
                at,
            );
            for (device, sealed) in &boxes {
                r.add_keybox(&identity, epoch, device, sealed);
            }
        })?;
        engine.update_config(|c| c.shared.set_key(epoch, &key))?;
        super::collab::lan_roster_changed(engine);
        if let Some(lan) = self.lan() {
            lan.drop_peer(device_pk);
        }
        self.wake_links();
        engine.notify_status_change();
        Ok(())
    }

    /// Writes the full state of every document as this device's own
    /// envelopes, once, so a device that joins over the LAN or a cloud
    /// folder gets everything this one has (also what came before the
    /// store existed).
    pub(crate) fn ensure_baseline(&self, engine: &Engine) -> Result<()> {
        if self.store.get(BASELINE_KEY).is_some() {
            return Ok(());
        }
        let Some(lib) = engine.lib_arc() else {
            return Ok(());
        };
        let cfg = engine.config();
        let me = cfg.device().public;
        let mut docs: Vec<String> = lib.log().doc_ids()?.into_iter().collect();
        docs.sort_by_key(|d| {
            (
                d != crate::manifest::MANIFEST_DOC,
                d != crate::penbox::SETTINGS_DOC,
                d.clone(),
            )
        });
        let _guard = self.seal_lock.lock().unwrap_or_else(|e| e.into_inner());
        for doc in docs {
            if doc.starts_with("md:") && !doc.starts_with("md:i-") {
                continue;
            }
            for (wire, state) in crate::crdt::outgoing_state(lib.log(), &doc)? {
                let msg = engine.next_msg_id()?;
                if let Ok(mut env) = engine.envelope(&cfg, &wire, &state, msg) {
                    env.seq = 0;
                    self.store.insert(&me, msg, true, &env.encode_to_vec())?;
                }
            }
        }
        self.store.set(BASELINE_KEY, b"1")?;
        self.changed.send_modify(|v| *v += 1);
        Ok(())
    }

    // Status.

    pub(crate) fn configured(&self, engine: &Engine) -> Vec<Transport> {
        let mut out = Vec::new();
        if engine.has_server() {
            out.push(Transport::Server);
        }
        if lan_enabled(engine) {
            out.push(Transport::Lan);
        }
        for c in self.clouds() {
            out.push(c.provider.transport());
        }
        out
    }

    pub(crate) fn active(&self) -> Vec<Transport> {
        self.links()
            .into_iter()
            .filter(|l| l.active())
            .map(|l| l.transport())
            .collect()
    }

    pub(crate) fn lan_peer_count(&self) -> u32 {
        self.lan().map_or(0, |l| l.connected_count())
    }

    /// Own envelopes no transport has delivered yet.
    pub(crate) fn pending(&self, engine: &Engine) -> u32 {
        let delivered = self
            .links()
            .iter()
            .map(|l| l.delivered_through())
            .max()
            .unwrap_or(0);
        let me = engine.config().device().public;
        self.store.count_after(&me, delivered)
    }

    /// State and message of the cloud links, the worst first.
    pub(crate) fn cloud_state(&self) -> Option<(SyncState, Option<String>)> {
        let states: Vec<(SyncState, Option<String>)> =
            self.clouds().iter().map(|c| c.state()).collect();
        let rank = |s: SyncState| match s {
            SyncState::Online => 0,
            SyncState::Connecting => 1,
            SyncState::Offline => 2,
            SyncState::Error => 3,
            SyncState::Off => 4,
        };
        states.into_iter().max_by_key(|(s, _)| rank(*s))
    }

    /// The devices from the roster (for a library without a server).
    pub(crate) fn devices(&self, engine: &Engine) -> Vec<DeviceInfo> {
        let cfg = engine.config();
        let me = cfg.device().public;
        let key = person_meta_key(&cfg.shared.identity_seed());
        let connected: HashSet<Vec<u8>> = self
            .lan()
            .map(|l| l.connected_devices())
            .unwrap_or_default();
        let mut out: Vec<DeviceInfo> = self
            .active_members(engine)
            .into_values()
            .map(|m| {
                let (name, platform) = open_meta(&key, &m.sealed_meta);
                let this = m.device_pk == me;
                DeviceInfo {
                    id: b64_encode(&m.device_pk),
                    name,
                    platform,
                    last_seen_ms: if this {
                        now_ms()
                    } else {
                        self.seen_ms(&m.device_pk, &connected)
                    },
                    this_device: this,
                    fingerprint: super::crypto::device_fingerprint(&m.device_pk),
                    joined_ms: if m.at_ms > 0 {
                        m.at_ms
                    } else if this {
                        cfg.created_ms
                    } else {
                        0
                    },
                }
            })
            .collect();
        out.sort_by(|a, b| b.this_device.cmp(&a.this_device).then(a.name.cmp(&b.name)));
        out
    }

    /// When this device last had contact with `device_pk` over the LAN or
    /// a cloud folder: now while a LAN session is open, else the stored time.
    pub(crate) fn seen_ms(&self, device_pk: &[u8], connected: &HashSet<Vec<u8>>) -> i64 {
        if connected.contains(device_pk) {
            now_ms()
        } else {
            self.store
                .get_u64(&format!("seen:{}", b64_encode(device_pk))) as i64
        }
    }

    /// Devices with an open LAN session.
    pub(crate) fn lan_connected(&self) -> HashSet<Vec<u8>> {
        self.lan()
            .map(|l| l.connected_devices())
            .unwrap_or_default()
    }

    pub(crate) fn saw(&self, device_pk: &[u8]) {
        let _ = self
            .store
            .set_u64(&format!("seen:{}", b64_encode(device_pk)), now_ms() as u64);
    }

    pub(crate) fn lan_peers(&self, engine: &Engine) -> Vec<LanPeer> {
        let me = engine.config().device().public.to_vec();
        let connected: HashSet<Vec<u8>> = self
            .lan()
            .map(|l| l.connected_devices())
            .unwrap_or_default();
        self.devices(engine)
            .into_iter()
            .filter(|d| !d.this_device)
            .filter_map(|d| {
                let pk = crate::util::b64_decode(&d.id)?;
                (pk != me).then(|| LanPeer {
                    connected: connected.contains(&pk),
                    device_id: d.id,
                    name: d.name,
                })
            })
            .collect()
    }

    // A device waiting to be added (the same flow as server pairing).

    /// Asks this device's user to add a device; `None` while another
    /// request is waiting. The app hears `Status` and reads
    /// `pairing_request()`.
    pub(crate) fn ask_user(
        &self,
        engine: &Engine,
        request: PairingRequest,
    ) -> Option<tokio::sync::oneshot::Receiver<bool>> {
        let (tx, rx) = tokio::sync::oneshot::channel();
        {
            let mut slot = engine.pairing.lock().unwrap_or_else(|e| e.into_inner());
            if slot.is_some() {
                return None;
            }
            *slot = Some(Pending::new(request, tx));
        }
        engine.notify_status_change();
        Some(rx)
    }

    /// Clears the request named by `code` once it is answered or gone.
    pub(crate) fn done_asking(&self, engine: &Engine, code: &str) {
        let had = {
            let mut slot = engine.pairing.lock().unwrap_or_else(|e| e.into_inner());
            if slot
                .as_ref()
                .is_some_and(|p| p.request.confirm_code == code)
            {
                slot.take().is_some()
            } else {
                false
            }
        };
        if had {
            engine.notify_status_change();
        }
    }
}

/// LAN sync is on for this device (default on).
pub(crate) fn lan_enabled(engine: &Engine) -> bool {
    engine.cache.get(LAN_ENABLED_KEY).as_deref() != Some(b"0")
}

/// Checks the signature fields' bytes and opens an envelope's payload:
/// the document id and the update (v1). `None` for anything wrong.
pub(crate) fn open_envelope(cfg: &SyncConfig, env: &pb::Envelope) -> Option<(String, Vec<u8>)> {
    let key = cfg.shared.key(env.key_epoch)?;
    let tag_key = cfg.shared.tag_key()?;
    let aad = envelope_aad(
        &env.space_id,
        &env.doc_tag,
        &env.sender_device,
        env.client_msg_id,
        env.key_epoch,
        env.kind,
    );
    let payload = decrypt_detached_nonce(
        &library_subkey(&key, subkey::DOC),
        &env.nonce,
        &env.ciphertext,
        &aad,
    )
    .ok()?;
    let (doc, update_v2) = unpack_payload(&payload)?;
    // A message moved to another document is refused.
    if doc_tag(&tag_key, &doc).as_slice() != env.doc_tag.as_slice() {
        return None;
    }
    if doc.starts_with(crate::vault::SEALED_PREFIX) {
        return Some((doc, update_v2));
    }
    let update = yrs::Update::decode_v2(&update_v2).ok()?;
    Some((doc, update.encode_v1()))
}

/// Outbox rows of one document: their ids, updates and first time.
type Group = (Vec<i64>, Vec<Vec<u8>>, i64);

/// Seals the outbox rows not sealed yet (see the module notes). Returns
/// how many envelopes were made.
pub(crate) fn seal(engine: &Engine) -> Result<usize> {
    let mesh = &engine.mesh;
    let _guard = mesh.seal_lock.lock().unwrap_or_else(|e| e.into_inner());
    let rows = engine.cache.unsent_outbox(2048)?;
    if rows.is_empty() {
        return Ok(0);
    }
    let mut order: Vec<String> = Vec::new();
    let mut groups: HashMap<String, Group> = HashMap::new();
    for row in &rows {
        let g = groups.entry(row.doc.clone()).or_insert_with(|| {
            order.push(row.doc.clone());
            (Vec::new(), Vec::new(), row.created)
        });
        g.0.push(row.id);
        g.1.push(row.data.clone());
    }
    let Some(lib) = engine.lib_arc() else {
        return Ok(0);
    };
    let mut ids = Vec::new();
    let mut merged: Vec<(String, Vec<u8>, i64)> = Vec::new();
    for doc in order {
        let Some((group_ids, updates, created)) = groups.remove(&doc) else {
            continue;
        };
        if doc.starts_with(crate::vault::SEALED_PREFIX) {
            // Sealed records (SYN-23) can't be merged; each goes alone.
            ids.extend(group_ids);
            for data in updates {
                merged.push((doc.clone(), data, created));
            }
            continue;
        }
        let data = if updates.len() == 1 {
            updates.into_iter().next().unwrap_or_default()
        } else {
            let refs: Vec<&[u8]> = updates.iter().map(Vec::as_slice).collect();
            yrs::merge_updates_v1(&refs)
                .map_err(|e| Error::Sync(format!("cannot merge updates: {e}")))?
        };
        let (wire, data) =
            match lib
                .log()
                .prepare_update(&doc, crate::crdt::log::RecordKind::Update, &data)
            {
                Ok(update) => update,
                Err(Error::Locked) => continue,
                Err(error) => return Err(error),
            };
        ids.extend(group_ids);
        merged.push((wire, data, created));
    }
    let cfg = engine.config();
    let me = cfg.device().public;
    let now = now_ms();
    let mut msgs = Vec::with_capacity(merged.len());
    for (doc, data, created) in &merged {
        let msg = engine.next_msg_id()?;
        if !doc.starts_with(crate::vault::SEALED_PREFIX) {
            // This device's own changes (author colors).
            let _ = engine
                .cache
                .add_authors(&super::authors::clients_of(data), &me);
        }
        if let Ok(mut env) = engine.envelope(&cfg, doc, data, msg) {
            env.seq = 0;
            mesh.store.insert(&me, msg, true, &env.encode_to_vec())?;
            trace::event(
                "seal",
                format_args!(
                    "doc={doc} msg={} bytes={} queued_ms={}",
                    trace::msg_id(&me, msg),
                    data.len(),
                    now - created
                ),
            );
        }
        msgs.push(msg);
    }
    if engine.has_server() {
        engine.cache.replace_outbox(&ids, &merged)?;
        let mut slots = ids.clone();
        slots.sort();
        for (slot, msg) in slots.iter().zip(&msgs) {
            engine.cache.set_outbox_msg(*slot, *msg)?;
        }
    } else {
        engine.cache.remove_outbox(&ids)?;
    }
    mesh.changed.send_modify(|v| *v += 1);
    Ok(merged.len())
}

/// Checks envelopes from a LAN peer or a cloud folder (`via`, for the
/// diagnostics) and applies the new ones. Returns how many were new.
pub(crate) async fn ingest(engine: &Engine, envs: Vec<pb::Envelope>, via: &str) -> Result<usize> {
    let mut cfg = engine.config();
    let me = cfg.device().public.to_vec();
    let members = engine.mesh.active_members(engine);
    let mut opened = Vec::new();
    let mut tried_keys = false;
    for env in envs {
        if env.sender_device == me || env.space_id != cfg.shared.space_id {
            continue;
        }
        let kind = Kind::try_from(env.kind).unwrap_or(Kind::Unspecified);
        if !matches!(kind, Kind::Update | Kind::Snapshot) {
            continue;
        }
        // This person's devices, and other people's devices whose role
        // lets them write (a reader's changes are dropped).
        if !members.contains_key(&env.sender_device) && !engine.collab.may_write(&env.sender_device)
        {
            continue;
        }
        if !verify(
            &env.sender_device,
            &envelope_signing_bytes(&env),
            &env.signature,
        ) {
            continue;
        }
        if cfg.shared.key(env.key_epoch).is_none() && !tried_keys {
            tried_keys = true;
            engine.mesh.open_keys(engine)?;
            cfg = engine.config();
        }
        if let Some((doc, update)) = open_envelope(&cfg, &env) {
            opened.push(Opened { env, doc, update });
        }
    }
    ingest_opened(engine, opened, via).await
}

/// Applies checked envelopes that came `via` a transport and are not in
/// the store yet, then stores them. One at a time per library.
pub(crate) async fn ingest_opened(
    engine: &Engine,
    mut opened: Vec<Opened>,
    via: &str,
) -> Result<usize> {
    if opened.is_empty() {
        return Ok(0);
    }
    let mesh = &engine.mesh;
    let received = std::time::Instant::now();
    let _guard = mesh.ingest_lock.lock().await;
    let Some(lib) = engine.lib_arc() else {
        return Ok(0);
    };
    let vault = Arc::clone(lib.log().vault());
    let retry = vault.is_set_up() || opened.iter().any(|o| o.doc == crate::penbox::SETTINGS_DOC);
    let waiting_bytes = mesh.store.get(WAITING_FOR_VAULT);
    let had_waiting = waiting_bytes.is_some();
    let mut waiting = waiting_bytes.map_or_else(
        || Ok(pb::Entries::default()),
        |bytes| {
            pb::Entries::decode(bytes.as_slice()).map_err(|error| Error::Sync(error.to_string()))
        },
    )?;
    if retry && !waiting.entries.is_empty() {
        let cfg = engine.config();
        waiting.entries.retain(|env| {
            if let Some((doc, update)) = open_envelope(&cfg, env) {
                opened.push(Opened {
                    env: env.clone(),
                    doc,
                    update,
                });
                false
            } else {
                true
            }
        });
    }
    let total = opened.len();
    let mut seen = HashSet::new();
    let mut fresh: Vec<Opened> = Vec::with_capacity(total);
    for o in opened {
        let id = (o.env.sender_device.clone(), o.env.client_msg_id);
        if mesh.store.has(&id.0, id.1) || !seen.insert(id) {
            trace::event(
                "dup",
                format_args!(
                    "via={via} doc={} msg={}",
                    o.doc,
                    trace::msg_id(&o.env.sender_device, o.env.client_msg_id)
                ),
            );
            continue;
        }
        fresh.push(o);
    }
    mesh.skipped
        .fetch_add((total - fresh.len()) as u64, Ordering::SeqCst);
    if fresh.is_empty() {
        if retry && had_waiting {
            save_waiting_for_vault(&mesh.store, waiting)?;
        }
        return Ok(0);
    }
    let updates: Vec<(String, Vec<u8>)> = fresh
        .iter()
        .map(|o| (o.doc.clone(), o.update.clone()))
        .collect();
    let waited = received.elapsed();
    let applying = std::time::Instant::now();
    let applied = tokio::task::spawn_blocking(move || lib.apply_remote_batch(&updates))
        .await
        .map_err(|_| Error::Sync("applying changes failed".into()))?;
    match applied {
        Ok(()) => {}
        Err(Error::Locked) if !vault.is_set_up() => {
            // There is no recipient for locked updates yet. Keep the original encrypted
            // envelopes so the transport can continue until it delivers the settings.
            waiting.entries.extend(fresh.into_iter().map(|o| o.env));
            save_waiting_for_vault(&mesh.store, waiting)?;
            return Ok(0);
        }
        Err(e) => {
            trace::event("apply_failed", format_args!("via={via} error={e}"));
            return Err(Error::Sync(format!(
                "Changes from another device could not be saved: {e}"
            )));
        }
    }
    let took = applying.elapsed();
    let learned: Vec<(&pb::Envelope, &[u8])> = fresh
        .iter()
        .filter(|o| !o.doc.starts_with(crate::vault::SEALED_PREFIX))
        .map(|o| (&o.env, o.update.as_slice()))
        .collect();
    super::authors::learn(engine, &learned);
    for o in &fresh {
        trace::event(
            "apply",
            format_args!(
                "via={via} doc={} msg={} wait_ms={} apply_ms={}",
                o.doc,
                trace::msg_id(&o.env.sender_device, o.env.client_msg_id),
                waited.as_millis(),
                took.as_millis()
            ),
        );
    }
    for o in &fresh {
        let mut env = o.env.clone();
        env.seq = 0;
        mesh.store.insert(
            &env.sender_device,
            env.client_msg_id,
            false,
            &env.encode_to_vec(),
        )?;
    }
    if retry && had_waiting {
        save_waiting_for_vault(&mesh.store, waiting)?;
    }
    mesh.applied.fetch_add(fresh.len() as u64, Ordering::SeqCst);
    mesh.changed.send_modify(|v| *v += 1);
    engine.mark_synced();
    // The manifest may name files this device does not have yet.
    engine.run_blobs();
    Ok(fresh.len())
}

fn save_waiting_for_vault(store: &Store, mut waiting: pb::Entries) -> Result<()> {
    if waiting.entries.is_empty() {
        return store.remove_prefix(WAITING_FOR_VAULT);
    }
    let mut seen = HashSet::new();
    waiting
        .entries
        .retain(|env| seen.insert((env.sender_device.clone(), env.client_msg_id)));
    store.set(WAITING_FOR_VAULT, &waiting.encode_to_vec())
}

/// Starts what the mesh runs for a library: the sealer, the LAN and the
/// cloud links set up on this device.
pub(crate) fn start(engine: &Arc<Engine>) {
    let mesh = &engine.mesh;
    if let Err(e) = mesh
        .ensure_self(engine)
        .and_then(|_| mesh.open_keys(engine))
        .and_then(|_| mesh.ensure_baseline(engine))
    {
        engine.set_state_message(SyncState::Error, Some(e.to_string()));
    }
    super::collab::load_lan(engine);
    // The sealer: local updates become envelopes and go to every link.
    let task = Arc::clone(engine);
    super::runtime().spawn(async move {
        let wake = task.outbox_wake();
        loop {
            if task.mesh.stopped() {
                break;
            }
            match seal(&task) {
                Ok(n) if n > 0 => {
                    task.wake_server();
                    task.mesh.wake_links();
                    task.notify_status_change();
                    // New files get their blob references.
                    task.run_blobs();
                }
                Ok(_) => {}
                Err(e) => task.set_state_message(task.status().state, Some(e.to_string())),
            }
            tokio::select! {
                _ = wake.notified() => {}
                _ = tokio::time::sleep(std::time::Duration::from_secs(5)) => {}
            }
            // Local updates that arrive within this time go out together
            // (SYN-04).
            tokio::time::sleep(BATCH_WINDOW).await;
        }
    });
    if lan_enabled(engine) {
        start_lan(engine);
    }
    super::cloud::start_links(engine);
    // Files: references for files that have none yet, and a retry now
    // and then for files no transport had.
    let task = Arc::clone(engine);
    super::runtime().spawn(async move {
        loop {
            if task.mesh.stopped() {
                break;
            }
            task.run_blobs();
            tokio::time::sleep(std::time::Duration::from_secs(20)).await;
        }
    });
}

pub(crate) fn start_lan(engine: &Arc<Engine>) {
    let mesh = &engine.mesh;
    if mesh.stopped() || mesh.lan().is_some() || mesh.paused.load(Ordering::SeqCst) {
        return;
    }
    match Lan::start(engine) {
        Ok(lan) => {
            *mesh.lan.lock().unwrap_or_else(|e| e.into_inner()) = Some(lan);
        }
        Err(e) => engine.set_state_message(
            engine.status().state,
            Some(format!("LAN sync could not start: {e}")),
        ),
    }
}

pub(crate) fn stop_lan(engine: &Engine) {
    if let Some(lan) = engine
        .mesh
        .lan
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .take()
    {
        lan.stop();
    }
    engine.notify_status_change();
}

/// The app went to the background (true) or came back.
pub(crate) fn set_paused(engine: &Arc<Engine>, paused: bool) {
    engine.mesh.paused.store(paused, Ordering::SeqCst);
    if paused {
        stop_lan(engine);
    } else if lan_enabled(engine) {
        start_lan(engine);
    }
    engine.mesh.wake_links();
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::crdt::stored_state;
    use crate::library::Library;
    use crate::manifest::MANIFEST_DOC;
    use crate::penbox::SETTINGS_DOC;
    use yrs::{Text, Transact};

    #[test]
    fn manifest_protection_holds_an_unclassified_update_until_settings() {
        let source_root = tempfile::tempdir().unwrap();
        let source = Library::open(source_root.path()).unwrap();
        source.create_note("", "Private").unwrap();
        let password = "correct horse battery staple";
        source.set_up_encryption(password, false).unwrap();
        source.encrypt_item("Private.md").unwrap();
        let manifest = stored_state(source.log(), MANIFEST_DOC).unwrap().unwrap();
        let settings = stored_state(source.log(), SETTINGS_DOC).unwrap().unwrap();

        let root = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let joined = Arc::new(Library::open(root.path()).unwrap());
        let mut cfg = SyncConfig {
            shared: super::super::config::Shared {
                server_url: String::new(),
                identity_seed: vec![1; 32],
                space_id: vec![2; 16],
                library_id: "manifest-first".into(),
                library_name: "Manifest first".into(),
                keys: Default::default(),
                recovery_secret: vec![3; 28],
            },
            device_seed: vec![4; 32],
            box_seed: vec![5; 32],
            device_name: "Fixture device".into(),
            platform: "test".into(),
            registered: false,
            invite: None,
            created_ms: 0,
        };
        cfg.shared.set_key(1, &[6; 32]);
        let engine = Engine::start(&joined, data.path().to_path_buf(), cfg.clone()).unwrap();
        let opened = |doc: &str, update: Vec<u8>, msg| Opened {
            env: engine.envelope(&cfg, doc, &update, msg).unwrap(),
            doc: doc.to_owned(),
            update,
        };
        let ingest = |updates| {
            crate::sync::runtime()
                .block_on(ingest_opened(&engine, updates, "fixture"))
                .unwrap()
        };
        let stale = yrs::Doc::new();
        let body = stale.get_or_insert_text("text");
        let value = "unclassified note before settings";
        let mut txn = stale.transact_mut();
        body.insert(&mut txn, 0, value);
        let update = txn.encode_update_v1();
        let doc = format!("md:{}", crate::ItemId::generate());

        let count = ingest(vec![
            opened(MANIFEST_DOC, manifest, 1),
            opened(&doc, update, 2),
        ]);
        assert!(!joined.log().vault().is_set_up());
        let id = joined.item_id("Private.md.age").unwrap();
        assert!(joined.log().vault().is_sealed(&format!("md:{id}")));
        assert_eq!(count, 0);
        let waiting = engine.mesh.store.get(WAITING_FOR_VAULT).unwrap();
        let waiting = pb::Entries::decode(waiting.as_slice()).unwrap();
        assert_eq!(waiting.entries.len(), 2);
        assert!(joined.log().read_doc(&doc).unwrap().is_empty());

        assert_eq!(ingest(vec![opened(SETTINGS_DOC, settings, 3)]), 3);
        assert!(joined.log().vault().is_set_up());
        assert!(engine.mesh.store.get(WAITING_FOR_VAULT).is_none());
        assert!(engine.mesh.store.has(&cfg.device().public, 2));
        engine.stop();
    }
}
