// SPDX-License-Identifier: GPL-3.0-or-later

//! LAN sync (SYN-09): devices of one library on the same network find
//! each other and exchange envelopes directly, with or without a server.
//!
//! - Discovery is the app's job ([`LanAdapter`]): the core asks it to
//!   advertise `_inkstead._tcp` on its port with TXT `v=1` and `h=<tag>`,
//!   and the app reports services it finds. The tag is a keyed hash of the
//!   current hour, so only devices with the library key recognize it and it
//!   changes every hour (SYN-28: no names in plain text).
//! - Connection: TCP, then `Noise_XX_25519_ChaChaPoly_BLAKE2s` with the
//!   device box keys (X25519) as static keys and the space id in the
//!   prologue. Each side checks the other's box key against the roster and
//!   the server's device list.
//! - Then both send `Hello` (version vector and roster), whatever the other
//!   lacks, `CaughtUp`, and from then on every new envelope. See
//!   docs/formats/lan-sync.md.

mod addresses;
mod files;
pub(crate) mod invite;
pub(crate) mod pair;
pub(crate) mod wire;

use std::collections::{BTreeMap, HashMap, HashSet, VecDeque};
use std::net::SocketAddr;
use std::sync::atomic::{AtomicBool, AtomicI64, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, Weak};
use std::time::Duration;

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::v1 as pb;
use serde_json::{Value, json};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::watch;

pub(crate) use self::addresses::local_addresses;
use self::wire::{Channel, KIND_PAIR, KIND_SYNC, SYNC_PATTERN, spawn_reader};
use super::crypto::{library_subkey, random};
use super::engine::Engine;
use super::memberlog::LanMembers;
use super::roster::Roster;
use super::trace;
use super::transport::{LanAdapter, Link, Transport};
use crate::error::{Error, Result};
use crate::util::{b64_decode, b64_encode, hex, now_ms};

/// Subkey id of the LAN discovery key (context `inkstlk1`, see crypto.rs).
const LAN_SUBKEY: u64 = 7;
const HELLO: u8 = 1;
const ENVELOPES: u8 = 2;
const ACK: u8 = 3;
const CAUGHT_UP: u8 = 4;
const ROSTER: u8 = 5;
const PING: u8 = 6;
/// A presence plaintext (`docs/collaboration.md` 6), already inside Noise.
const PRESENCE: u8 = 10;
/// The members of a library shared without a server, as this device knows
/// them (`docs/collaboration.md` 3.3).
const MEMBERS: u8 = 11;
const PING_EVERY: Duration = Duration::from_secs(15);
const SILENCE: Duration = Duration::from_secs(45);
const BATCH_BYTES: usize = 1 << 20;
/// Store key of the addresses to try without discovery (after a LAN join).
pub(crate) const HINTS_KEY: &str = "lan_hints";

fn lan_err(what: impl std::fmt::Display) -> Error {
    Error::Sync(format!("LAN: {what}"))
}

fn unreachable(action: &str) -> Error {
    Error::Sync(format!(
        "Could not reach the other device. Check that both devices are on the same Wi-Fi network \
         and Inkstead has Local Network permission. {action}"
    ))
}

/// Older offers included loopback alongside the other device's addresses.
/// Only a loopback-only offer can mean a connection on this device.
fn join_addresses(addresses: &[String]) -> Vec<SocketAddr> {
    let mut targets: Vec<_> = addresses
        .iter()
        .filter_map(|s| s.parse::<SocketAddr>().ok())
        .map(|addr| SocketAddr::new(addr.ip().to_canonical(), addr.port()))
        .collect();
    if targets.iter().any(|a| !a.ip().is_loopback()) {
        targets.retain(|a| !a.ip().is_loopback());
    }
    targets
}

/// The discovery key of a library.
fn discovery_key(engine: &Engine) -> Option<[u8; 32]> {
    let cfg = engine.config();
    let first = *cfg.shared.keys.keys().next()?;
    Some(library_subkey(&cfg.shared.key(first)?, LAN_SUBKEY))
}

/// The TXT `h` value for an hour (Unix time / 3600).
fn hour_tag(key: &[u8; 32], hour: i64) -> String {
    let mut input = b"inkstead-lan-h1".to_vec();
    input.extend_from_slice(&hour.to_be_bytes());
    b64_encode(&blake3::keyed_hash(key, &input).as_bytes()[..8])
}

fn current_hour() -> i64 {
    now_ms().div_euclid(3_600_000)
}

fn prologue(space_id: &[u8]) -> Vec<u8> {
    let mut p = b"inkstead-lan-v1".to_vec();
    p.extend_from_slice(space_id);
    p
}

/// The X25519 secret of this device's box key, for Noise.
fn box_secret(engine: &Engine) -> [u8; 32] {
    let cfg = engine.config();
    let mut seed = [0u8; 32];
    if cfg.box_seed.len() == 32 {
        seed.copy_from_slice(&cfg.box_seed);
    }
    let (_, secret) = dryoc::classic::crypto_box::crypto_box_seed_keypair(&seed);
    secret
}

struct PeerSlot {
    id: u64,
    initiator: Vec<u8>,
    close: watch::Sender<bool>,
}

struct Service {
    host: String,
    port: u16,
    device: Option<Vec<u8>>,
    running: bool,
}

pub(crate) struct Lan {
    engine: Weak<Engine>,
    pub(crate) service_name: String,
    pub(crate) port: u16,
    stop: watch::Sender<bool>,
    stopped: AtomicBool,
    peers: Mutex<HashMap<Vec<u8>, PeerSlot>>,
    services: Mutex<HashMap<String, Service>>,
    advertised_hour: AtomicI64,
    delivered: AtomicU64,
    next_id: AtomicU64,
    /// The last blob sealed to serve, by id (a big file is asked for in
    /// many parts).
    sealed: Mutex<Option<(String, Arc<Vec<u8>>)>>,
}

impl Link for Lan {
    fn transport(&self) -> Transport {
        Transport::Lan
    }

    fn active(&self) -> bool {
        self.connected_count() > 0
    }

    fn delivered_through(&self) -> u64 {
        self.delivered.load(Ordering::SeqCst)
    }

    fn wake(&self) {}

    fn stop(&self) {
        Lan::stop(self);
    }
}

fn adapter(engine: &Engine) -> Option<Arc<dyn LanAdapter>> {
    engine.lib_arc().and_then(|lib| lib.lan_adapter())
}

impl Lan {
    pub(crate) fn start(engine: &Arc<Engine>) -> Result<Arc<Lan>> {
        let _rt = super::runtime().enter();
        let std_listener = std::net::TcpListener::bind(("0.0.0.0", 0)).map_err(lan_err)?;
        std_listener.set_nonblocking(true).map_err(lan_err)?;
        let port = std_listener.local_addr().map_err(lan_err)?.port();
        let listener = TcpListener::from_std(std_listener).map_err(lan_err)?;
        let mut listeners = vec![listener];
        if let Ok(v6) = std::net::TcpListener::bind(("::", port))
            && v6.set_nonblocking(true).is_ok()
            && let Ok(v6) = TcpListener::from_std(v6)
        {
            listeners.push(v6);
        }
        let lan = Arc::new(Lan {
            engine: Arc::downgrade(engine),
            service_name: format!("inkstead-{}", hex(&random::<6>())),
            port,
            stop: watch::channel(false).0,
            stopped: AtomicBool::new(false),
            peers: Mutex::new(HashMap::new()),
            services: Mutex::new(HashMap::new()),
            advertised_hour: AtomicI64::new(0),
            delivered: AtomicU64::new(0),
            next_id: AtomicU64::new(1),
            sealed: Mutex::new(None),
        });
        for listener in listeners {
            let task = Arc::clone(&lan);
            let mut stop = lan.stop.subscribe();
            super::runtime().spawn(async move {
                loop {
                    tokio::select! {
                        accepted = listener.accept() => {
                            let Ok((stream, _)) = accepted else { continue };
                            let task = Arc::clone(&task);
                            super::runtime().spawn(async move { task.incoming(stream).await });
                        }
                        _ = stop.changed() => break,
                    }
                }
            });
        }
        lan.advertise(true);
        if let Some(a) = adapter(engine) {
            a.start_browsing();
        }
        lan.pump_presence();
        // Hourly TXT, and addresses known without discovery.
        let task = Arc::clone(&lan);
        let mut stop = lan.stop.subscribe();
        super::runtime().spawn(async move {
            let mut tick = tokio::time::interval(Duration::from_secs(20));
            loop {
                tokio::select! {
                    _ = tick.tick() => {
                        task.advertise(false);
                        task.dial_hints();
                    }
                    _ = stop.changed() => break,
                }
            }
        });
        Ok(lan)
    }

    fn engine(&self) -> Option<Arc<Engine>> {
        self.engine.upgrade()
    }

    /// Makes the presence messages while the server connection does not
    /// (none, or not live): at the rates of `docs/collaboration.md` 6.2,
    /// for the LAN sessions only.
    fn pump_presence(self: &Arc<Self>) {
        let task = Arc::clone(self);
        let mut stop = self.stop.subscribe();
        super::runtime().spawn(async move {
            let mut repeat = tokio::time::interval(super::presence::REPEAT);
            repeat.tick().await;
            loop {
                let Some(engine) = task.engine() else { break };
                let collab = &engine.collab;
                let sending =
                    || !collab.server_live.load(Ordering::SeqCst) && task.connected_count() > 0;
                let (wait, due) = {
                    let local = collab.local.lock().unwrap_or_else(|e| e.into_inner());
                    (
                        local.wait(std::time::Instant::now()),
                        local.changed() && !local.idle(),
                    )
                };
                if due && sending() {
                    if !wait.is_zero() {
                        tokio::time::sleep(wait).await;
                    }
                    super::collab::next_presence(&engine);
                    continue;
                }
                drop(engine);
                tokio::select! {
                    _ = repeat.tick() => {
                        if let Some(engine) = task.engine()
                            && !engine.collab.server_live.load(Ordering::SeqCst)
                            && task.connected_count() > 0
                        {
                            super::collab::next_presence(&engine);
                        }
                    }
                    _ = async {
                        match task.engine() {
                            Some(engine) => engine.collab.lan_wake.notified().await,
                            None => std::future::pending().await,
                        }
                    } => {}
                    _ = stop.changed() => break,
                }
            }
        });
    }

    pub(crate) fn stopped(&self) -> bool {
        self.stopped.load(Ordering::SeqCst)
    }

    pub(crate) fn stop(&self) {
        if self.stopped.swap(true, Ordering::SeqCst) {
            return;
        }
        let _ = self.stop.send(true);
        for (_, slot) in self.peers.lock().unwrap_or_else(|e| e.into_inner()).drain() {
            let _ = slot.close.send(true);
        }
        if let Some(engine) = self.engine()
            && let Some(a) = adapter(&engine)
        {
            a.stop_advertising();
            a.stop_browsing();
        }
    }

    /// Advertises the service; `force` also when the hour did not change.
    pub(crate) fn advertise(&self, force: bool) {
        let Some(engine) = self.engine() else { return };
        let hour = current_hour();
        if !force && self.advertised_hour.load(Ordering::SeqCst) == hour {
            return;
        }
        let (Some(key), Some(a)) = (discovery_key(&engine), adapter(&engine)) else {
            return;
        };
        self.advertised_hour.store(hour, Ordering::SeqCst);
        let mut txt = HashMap::new();
        txt.insert("v".to_owned(), "1".to_owned());
        txt.insert("h".to_owned(), hour_tag(&key, hour));
        a.start_advertising(&self.service_name, self.port, &txt);
    }

    /// The app (re)installed an adapter.
    pub(crate) fn adapter_changed(&self) {
        if self.stopped() {
            return;
        }
        self.advertise(true);
        if let Some(engine) = self.engine()
            && let Some(a) = adapter(&engine)
        {
            a.start_browsing();
        }
    }

    pub(crate) fn connected_count(&self) -> u32 {
        self.peers.lock().unwrap_or_else(|e| e.into_inner()).len() as u32
    }

    pub(crate) fn connected_devices(&self) -> HashSet<Vec<u8>> {
        self.peers
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .keys()
            .cloned()
            .collect()
    }

    pub(crate) fn drop_peer(&self, device_pk: &[u8]) {
        if let Some(slot) = self
            .peers
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(device_pk)
        {
            let _ = slot.close.send(true);
        }
    }

    /// A service the app found.
    pub(crate) fn service_found(
        self: &Arc<Self>,
        name: &str,
        host: &str,
        port: u16,
        txt: &HashMap<String, String>,
    ) {
        if name == self.service_name || self.stopped() {
            return;
        }
        let Some(engine) = self.engine() else { return };
        let Some(key) = discovery_key(&engine) else {
            return;
        };
        let hour = current_hour();
        let ours = txt
            .get("h")
            .is_some_and(|h| (hour - 1..=hour + 1).any(|x| hour_tag(&key, x) == *h));
        if !ours {
            return;
        }
        let start = {
            let mut services = self.services.lock().unwrap_or_else(|e| e.into_inner());
            let s = services.entry(name.to_owned()).or_insert_with(|| Service {
                host: String::new(),
                port: 0,
                device: None,
                running: false,
            });
            s.host = host.trim_matches(['[', ']']).to_owned();
            s.port = port;
            !std::mem::replace(&mut s.running, true)
        };
        if start {
            let task = Arc::clone(self);
            let name = name.to_owned();
            super::runtime().spawn(async move { task.dial_service(name).await });
        }
    }

    pub(crate) fn service_lost(&self, name: &str) {
        self.services
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(name);
    }

    async fn dial_service(self: Arc<Self>, name: String) {
        loop {
            if self.stopped() {
                break;
            }
            let target = {
                let services = self.services.lock().unwrap_or_else(|e| e.into_inner());
                services
                    .get(&name)
                    .map(|s| (s.host.clone(), s.port, s.device.clone()))
            };
            let Some((host, port, device)) = target else {
                break;
            };
            let busy = device.is_some_and(|d| self.connected_devices().contains(&d));
            if !busy
                && let Ok(device) = self.dial(&host, port).await
                && let Some(s) = self
                    .services
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .get_mut(&name)
            {
                s.device = Some(device);
            }
            tokio::time::sleep(Duration::from_secs(3)).await;
        }
        if let Some(s) = self
            .services
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get_mut(&name)
        {
            s.running = false;
        }
    }

    /// Addresses stored after a LAN join: tried while no peer is connected.
    fn dial_hints(self: &Arc<Self>) {
        if self.stopped() || self.connected_count() > 0 {
            return;
        }
        let Some(engine) = self.engine() else { return };
        let hints: Vec<String> = engine
            .mesh
            .store
            .get(HINTS_KEY)
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default();
        for hint in hints {
            let Ok(addr) = hint.parse::<SocketAddr>() else {
                continue;
            };
            let task = Arc::clone(self);
            super::runtime().spawn(async move {
                let _ = task.dial(&addr.ip().to_string(), addr.port()).await;
            });
        }
    }

    /// Connects to a device and runs the session to its end. Returns the
    /// other device's key.
    pub(crate) async fn dial(self: &Arc<Self>, host: &str, port: u16) -> Result<Vec<u8>> {
        let engine = self.engine().ok_or_else(|| lan_err("stopped"))?;
        let mut stream =
            tokio::time::timeout(Duration::from_secs(5), TcpStream::connect((host, port)))
                .await
                .map_err(|_| lan_err("no answer"))?
                .map_err(lan_err)?;
        let _ = stream.set_nodelay(true);
        stream.write_all(&[KIND_SYNC]).await.map_err(lan_err)?;
        let secret = box_secret(&engine);
        let p = prologue(&engine.config().shared.space_id);
        let hs = snow::Builder::new(SYNC_PATTERN.parse().map_err(lan_err)?)
            .local_private_key(&secret)
            .map_err(lan_err)?
            .prologue(&p)
            .map_err(lan_err)?
            .build_initiator()
            .map_err(lan_err)?;
        let hs = tokio::time::timeout(Duration::from_secs(10), wire::handshake(&mut stream, hs))
            .await
            .map_err(|_| lan_err("handshake timed out"))??;
        self.session(&engine, stream, hs, true).await
    }

    async fn incoming(self: Arc<Self>, mut stream: TcpStream) {
        let Some(engine) = self.engine() else { return };
        let _ = stream.set_nodelay(true);
        let mut kind = [0u8; 1];
        let read =
            tokio::time::timeout(Duration::from_secs(10), stream.read_exact(&mut kind)).await;
        if !matches!(read, Ok(Ok(_))) {
            return;
        }
        match kind[0] {
            KIND_SYNC => {
                let secret = box_secret(&engine);
                let p = prologue(&engine.config().shared.space_id);
                let Ok(hs) = snow::Builder::new(SYNC_PATTERN.parse().expect("valid pattern"))
                    .local_private_key(&secret)
                    .and_then(|b| b.prologue(&p))
                    .and_then(|b| b.build_responder())
                else {
                    return;
                };
                let Ok(Ok(hs)) =
                    tokio::time::timeout(Duration::from_secs(10), wire::handshake(&mut stream, hs))
                        .await
                else {
                    return;
                };
                let _ = self.session(&engine, stream, hs, false).await;
            }
            KIND_PAIR => {
                let _ = pair::respond(&engine, stream).await;
            }
            invite::KIND_JOIN => {
                if let Err(e) = invite::respond(&engine, stream, self.stop.subscribe()).await {
                    trace::event("lan_join_failed", format_args!("error={e}"));
                }
            }
            _ => {}
        }
    }

    /// Registers a session; false when a better connection to the same
    /// device exists. Of two connections between the same devices, the one
    /// opened by the device with the smaller key stays.
    fn register(
        &self,
        peer: &[u8],
        me: &[u8],
        initiator: Vec<u8>,
        close: watch::Sender<bool>,
    ) -> Option<u64> {
        let preferred = if me < peer { me } else { peer }.to_vec();
        let mut peers = self.peers.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(existing) = peers.get(peer)
            && existing.initiator == preferred
            && initiator != preferred
        {
            return None;
        }
        let id = self.next_id.fetch_add(1, Ordering::SeqCst);
        if let Some(old) = peers.insert(
            peer.to_vec(),
            PeerSlot {
                id,
                initiator,
                close,
            },
        ) {
            let _ = old.close.send(true);
        }
        Some(id)
    }

    fn unregister(&self, peer: &[u8], id: u64) {
        let mut peers = self.peers.lock().unwrap_or_else(|e| e.into_inner());
        if peers.get(peer).is_some_and(|s| s.id == id) {
            peers.remove(peer);
        }
    }

    async fn session(
        self: &Arc<Self>,
        engine: &Arc<Engine>,
        stream: TcpStream,
        hs: snow::HandshakeState,
        initiator: bool,
    ) -> Result<Vec<u8>> {
        let transport = hs.into_transport_mode().map_err(lan_err)?;
        let (reader, writer) = stream.into_split();
        let mut chan = Channel::new(transport, writer);
        let mut frames = spawn_reader(reader);
        let mut pending = VecDeque::new();
        let remote_static = chan
            .remote_static()
            .ok_or_else(|| lan_err("no remote key"))?;
        let mesh = &engine.mesh;
        let cfg = engine.config();
        let me = cfg.device().public.to_vec();

        let mut hello = json!({
            "v": 1,
            "blobs": files::BLOBS_VERSION,
            "device": b64_encode(&me),
            "have": vv_json(&mesh.store.version_vector()),
            "roster": mesh.roster(),
        });
        // A library shared without a server: the members go first, so a
        // device that joined lately is known before the check below.
        if let Some(members) = super::collab::lan_state(engine) {
            hello["members"] = serde_json::to_value(members).unwrap_or_default();
        }
        chan.send(&message(HELLO, hello.to_string().as_bytes()))
            .await?;
        let first = tokio::time::timeout(
            Duration::from_secs(15),
            wire::next_message(&mut chan, &mut frames, &mut pending),
        )
        .await
        .map_err(|_| lan_err("no hello"))??;
        if first.first() != Some(&HELLO) {
            return Err(lan_err("unexpected first message"));
        }
        let hello: Value =
            serde_json::from_slice(&first[1..]).map_err(|_| lan_err("unreadable hello"))?;
        if let Some(roster) = hello
            .get("roster")
            .and_then(|r| serde_json::from_value::<Roster>(r.clone()).ok())
            && mesh.merge_roster(engine, &roster)?
        {
            mesh.stop();
            return Err(lan_err("this device was removed"));
        }
        if let Some(members) = hello
            .get("members")
            .and_then(|m| serde_json::from_value::<LanMembers>(m.clone()).ok())
        {
            let own = mesh
                .active_members(engine)
                .values()
                .any(|m| m.box_pk == remote_static);
            super::collab::lan_merge(engine, &members, own);
        }
        let peer = mesh
            .device_by_box(engine, &remote_static)
            .ok_or_else(|| lan_err("not a device of this library"))?;
        if hello["device"].as_str().and_then(b64_decode).as_deref() != Some(peer.as_slice()) {
            return Err(lan_err("the device key does not match"));
        }
        let (close_tx, mut close_rx) = watch::channel(false);
        let initiator_pk = if initiator { me.clone() } else { peer.clone() };
        let Some(id) = self.register(&peer, &me, initiator_pk, close_tx) else {
            return Ok(peer);
        };
        mesh.saw(&peer);
        engine.notify_status_change();
        trace::event(
            "lan_connected",
            format_args!("peer={} initiator={initiator}", trace::short(&peer)),
        );
        let started = std::time::Instant::now();
        let result = self
            .run_session(
                engine,
                &mut chan,
                &mut frames,
                pending,
                &peer,
                &me,
                &hello,
                &mut close_rx,
            )
            .await;
        self.unregister(&peer, id);
        // Gone from the LAN: unless the server still carries its presence.
        if !engine.collab.server_live.load(Ordering::SeqCst)
            && engine
                .collab
                .remote
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .forget(&peer)
            && let Some(lib) = engine.lib_arc()
        {
            lib.notify(crate::library::ChangeKind::Presence, None);
        }
        mesh.saw(&peer);
        engine.notify_status_change();
        trace::event(
            "lan_closed",
            format_args!(
                "peer={} after_ms={} end={:?}",
                trace::short(&peer),
                started.elapsed().as_millis(),
                result.as_ref().err()
            ),
        );
        result.map(|_| peer)
    }

    #[allow(clippy::too_many_arguments)]
    async fn run_session(
        &self,
        engine: &Arc<Engine>,
        chan: &mut Channel,
        frames: &mut tokio::sync::mpsc::Receiver<Vec<u8>>,
        mut pending: VecDeque<Vec<u8>>,
        peer: &[u8],
        me: &[u8],
        hello: &Value,
        close: &mut watch::Receiver<bool>,
    ) -> Result<()> {
        let mesh = &engine.mesh;
        let mut have = parse_vv(&hello["have"]);
        if let Some(n) = have.get(me) {
            self.delivered.fetch_max(*n, Ordering::SeqCst);
        }
        let mut changed = mesh.changed.subscribe();
        let mut roster_changed = mesh.roster_changed.subscribe();
        let mut members_changed = engine.collab.members_changed.subscribe();
        // A change made after the hello went out would be missed otherwise.
        let body = serde_json::to_vec(&mesh.roster()).unwrap_or_default();
        chan.send(&message(ROSTER, &body)).await?;
        let mut stop = self.stop.subscribe();
        let mut presence = engine.collab.lan_out.subscribe();
        self.send_missing(engine, chan, &mut have, peer).await?;
        chan.send(&[CAUGHT_UP]).await?;
        let mut pull = files::Pull::new(hello);
        let mut blobs_changed = mesh.blobs.changed.subscribe();
        let result = async {
            self.blob_next(engine, chan, &mut pull).await?;
            let mut ping = tokio::time::interval(PING_EVERY);
            ping.tick().await;
            let mut last_heard = std::time::Instant::now();
            loop {
                while let Some(m) = pending.pop_front() {
                    last_heard = std::time::Instant::now();
                    self.handle(engine, chan, &mut have, &mut pull, peer, me, m)
                        .await?;
                }
                tokio::select! {
                    frame = frames.recv() => {
                        let Some(frame) = frame else { return Ok(()) };
                        pending.extend(chan.open_frame(&frame)?);
                    }
                    _ = changed.changed() => {
                        self.send_missing(engine, chan, &mut have, peer).await?;
                        self.blob_next(engine, chan, &mut pull).await?;
                    }
                    _ = blobs_changed.changed() => {
                        self.blob_next(engine, chan, &mut pull).await?;
                    }
                    _ = roster_changed.changed() => {
                        let body = serde_json::to_vec(&mesh.roster()).unwrap_or_default();
                        chan.send(&message(ROSTER, &body)).await?;
                    }
                    _ = members_changed.changed() => {
                        if let Some(members) = super::collab::lan_state(engine) {
                            chan.send(&message(MEMBERS, &members.to_bytes())).await?;
                        }
                    }
                    plain = presence.recv() => {
                        match plain {
                            Ok(plain) => chan.send(&message(PRESENCE, &plain)).await?,
                            Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => {}
                            Err(_) => {}
                        }
                    }
                    _ = ping.tick() => {
                        if last_heard.elapsed() > SILENCE {
                            return Err(lan_err("the other device went quiet"));
                        }
                        chan.send(&[PING]).await?;
                        self.blob_next(engine, chan, &mut pull).await?;
                    }
                    _ = close.changed() => return Ok(()),
                    _ = stop.changed() => return Ok(()),
                }
            }
        }
        .await;
        Lan::blob_release(engine, &mut pull);
        result
    }

    #[allow(clippy::too_many_arguments)]
    async fn handle(
        &self,
        engine: &Arc<Engine>,
        chan: &mut Channel,
        have: &mut HashMap<Vec<u8>, u64>,
        pull: &mut files::Pull,
        peer: &[u8],
        me: &[u8],
        m: Vec<u8>,
    ) -> Result<()> {
        let Some((&kind, body)) = m.split_first() else {
            return Ok(());
        };
        match kind {
            ENVELOPES => {
                let envs = parse_envelopes(body);
                let mut senders = HashSet::new();
                for env in &envs {
                    let slot = have.entry(env.sender_device.clone()).or_insert(0);
                    *slot = (*slot).max(env.client_msg_id);
                    senders.insert(env.sender_device.clone());
                }
                super::mesh::ingest(engine, envs, "lan").await?;
                engine.mark_live();
                let vv = engine.mesh.store.version_vector();
                let ack: BTreeMap<Vec<u8>, u64> = vv
                    .into_iter()
                    .filter(|(s, _)| senders.contains(s))
                    .collect();
                let body = json!({ "have": vv_json(&ack) }).to_string();
                chan.send(&message(ACK, body.as_bytes())).await?;
            }
            ACK => {
                if let Ok(v) = serde_json::from_slice::<Value>(body) {
                    for (s, n) in parse_vv(&v["have"]) {
                        if s == me {
                            // The other device has this device's changes:
                            // that is a sync too.
                            self.delivered.fetch_max(n, Ordering::SeqCst);
                            engine.mark_synced();
                        }
                        let slot = have.entry(s).or_insert(0);
                        *slot = (*slot).max(n);
                    }
                }
            }
            CAUGHT_UP => {
                engine.mark_live();
                engine.mark_synced();
            }
            ROSTER => {
                if let Ok(roster) = serde_json::from_slice::<Roster>(body)
                    && engine.mesh.merge_roster(engine, &roster)?
                {
                    engine.mesh.stop();
                    return Err(lan_err("this device was removed"));
                }
            }
            PING => {}
            MEMBERS => {
                if let Some(members) = LanMembers::from_bytes(body) {
                    let own = engine.mesh.active_members(engine).contains_key(peer);
                    super::collab::lan_merge(engine, &members, own);
                }
            }
            PRESENCE => {
                if super::collab::receive_presence(engine, peer, body)
                    && let Some(lib) = engine.lib_arc()
                {
                    lib.notify(crate::library::ChangeKind::Presence, None);
                }
            }
            files::BLOB_WANT | files::BLOB_PART | files::BLOB_NONE => {
                self.blob_message(engine, chan, pull, kind, body).await?;
            }
            // Unknown messages are from a newer version: ignored.
            _ => {}
        }
        Ok(())
    }

    /// Sends the envelopes the other device does not have yet.
    async fn send_missing(
        &self,
        engine: &Engine,
        chan: &mut Channel,
        have: &mut HashMap<Vec<u8>, u64>,
        peer: &[u8],
    ) -> Result<()> {
        let store = &engine.mesh.store;
        for (sender, newest) in store.version_vector() {
            if sender == peer {
                continue;
            }
            let mut from = have.get(&sender).copied().unwrap_or(0);
            while newest > from {
                let batch = store.after(&sender, from, 256)?;
                let Some((last, _)) = batch.last() else { break };
                let last = *last;
                let mut body = Vec::new();
                for (_, data) in &batch {
                    body.extend_from_slice(&(data.len() as u32).to_be_bytes());
                    body.extend_from_slice(data);
                    if body.len() > BATCH_BYTES {
                        break;
                    }
                }
                // What did not fit goes in the next round.
                let sent_through = {
                    let mut n = 0;
                    let mut size = 0;
                    for (msg, data) in &batch {
                        size += 4 + data.len();
                        n = *msg;
                        if size > BATCH_BYTES {
                            break;
                        }
                    }
                    n.min(last)
                };
                chan.send(&message(ENVELOPES, &body)).await?;
                let count = batch.iter().filter(|(m, _)| *m <= sent_through).count();
                trace::event(
                    "send",
                    format_args!(
                        "via=lan peer={} msgs={}..{} n={count}",
                        trace::short(peer),
                        trace::msg_id(&sender, batch[0].0),
                        sent_through
                    ),
                );
                from = sent_through;
            }
            have.insert(sender, from);
        }
        Ok(())
    }
}

fn message(kind: u8, body: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(1 + body.len());
    out.push(kind);
    out.extend_from_slice(body);
    out
}

fn vv_json(vv: &BTreeMap<Vec<u8>, u64>) -> Value {
    Value::Object(vv.iter().map(|(k, v)| (b64_encode(k), json!(v))).collect())
}

fn parse_vv(v: &Value) -> HashMap<Vec<u8>, u64> {
    v.as_object()
        .map(|o| {
            o.iter()
                .filter_map(|(k, v)| Some((b64_decode(k)?, v.as_u64()?)))
                .collect()
        })
        .unwrap_or_default()
}

pub(crate) fn parse_envelopes(mut body: &[u8]) -> Vec<pb::Envelope> {
    let mut out = Vec::new();
    while body.len() >= 4 {
        let len = u32::from_be_bytes([body[0], body[1], body[2], body[3]]) as usize;
        let Some(bytes) = body.get(4..4 + len) else {
            break;
        };
        if let Ok(env) = pb::Envelope::decode(bytes) {
            out.push(env);
        }
        body = &body[4 + len..];
    }
    out
}

impl crate::library::Library {
    /// The app's LAN discovery, if it set one.
    pub(crate) fn lan_adapter(&self) -> Option<Arc<dyn LanAdapter>> {
        self.sync
            .lan_adapter
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    /// Sets (or clears) what does LAN discovery for this library.
    pub fn set_lan_adapter(&self, adapter: Option<Arc<dyn LanAdapter>>) {
        let old = std::mem::replace(
            &mut *self
                .sync
                .lan_adapter
                .lock()
                .unwrap_or_else(|e| e.into_inner()),
            adapter,
        );
        if let Some(old) = old {
            old.stop_advertising();
            old.stop_browsing();
        }
        if let Some(engine) = self.sync_engine()
            && let Some(lan) = engine.mesh.lan()
        {
            lan.adapter_changed();
        }
    }

    /// The adapter found a `_inkstead._tcp` service.
    pub fn lan_service_found(
        &self,
        service_name: &str,
        host: &str,
        port: u16,
        txt: &HashMap<String, String>,
    ) {
        if let Some(engine) = self.sync_engine()
            && let Some(lan) = engine.mesh.lan()
        {
            lan.service_found(service_name, host, port, txt);
        }
    }

    /// The adapter lost a service.
    pub fn lan_service_lost(&self, service_name: &str) {
        if let Some(engine) = self.sync_engine()
            && let Some(lan) = engine.mesh.lan()
        {
            lan.service_lost(service_name);
        }
    }

    /// Turns LAN sync on or off on this device (on by default).
    pub fn set_lan_enabled(&self, enabled: bool) -> Result<()> {
        self.cache.set(
            super::mesh::LAN_ENABLED_KEY,
            if enabled { b"1" } else { b"0" },
        )?;
        if let Some(engine) = self.sync_engine() {
            if enabled {
                super::mesh::start_lan(&engine);
            } else {
                super::mesh::stop_lan(&engine);
            }
            engine.notify_status_change();
        }
        Ok(())
    }

    /// LAN sync is on for this device.
    pub fn lan_enabled(&self) -> bool {
        self.cache.get(super::mesh::LAN_ENABLED_KEY).as_deref() != Some(b"0")
    }

    /// The library's other devices and whether each is connected over the
    /// local network now.
    pub fn lan_peers(&self) -> Vec<super::transport::LanPeer> {
        match self.sync_engine() {
            Some(engine) => engine.mesh.lan_peers(&engine),
            None => Vec::new(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tags_change_every_hour() {
        let key = [3u8; 32];
        assert_eq!(hour_tag(&key, 100), hour_tag(&key, 100));
        assert_ne!(hour_tag(&key, 100), hour_tag(&key, 101));
        assert_ne!(hour_tag(&key, 100), hour_tag(&[4u8; 32], 100));
        assert_eq!(b64_decode(&hour_tag(&key, 1)).unwrap().len(), 8);
        let env = pb::Envelope {
            client_msg_id: 9,
            ..Default::default()
        };
        let bytes = env.encode_to_vec();
        let mut body = (bytes.len() as u32).to_be_bytes().to_vec();
        body.extend_from_slice(&bytes);
        body.extend_from_slice(&body.clone());
        assert_eq!(parse_envelopes(&body).len(), 2);
    }

    #[test]
    fn lan_offers_only_use_loopback_as_a_sole_address() {
        let addresses = local_addresses(5000);
        assert!(!addresses.is_empty());
        if addresses != ["127.0.0.1:5000"] {
            for address in addresses {
                let addr = address.parse::<SocketAddr>().unwrap();
                assert_eq!(addr.port(), 5000);
                assert!(!addr.ip().is_loopback());
            }
        }
    }
}
