// SPDX-License-Identifier: GPL-3.0-or-later

//! Real-time collaboration (SYN-24, SYN-25, SYN-26): other people in a
//! library, invites and join requests, roles, sharing a folder or a note,
//! and presence. The design is in `docs/collaboration.md`.
//!
//! A shared library is a library whose space has more than one person. Its
//! edits travel like those of one person's devices; what this module adds
//! is who those people are (checked from the signed membership log and
//! their signed device lists, never taken from the server), how they get
//! in, and what they see of each other right now.

use std::collections::{BTreeMap, HashMap};
use std::path::Path;
use std::sync::atomic::{AtomicBool, AtomicI32, Ordering};
use std::sync::{Arc, Mutex, Weak};
use std::time::{Duration, Instant};

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::membership_entry_signing_bytes;
use inkstead_sync_proto::v1::{MemberAction, MembershipEntry, Role};
use reqwest::Method;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tokio::sync::Notify;

use super::asking::bound_id;
use super::config::{Shared, SyncConfig};
use super::crypto::{BoxKey, decrypt, encrypt, random, seal};
use super::engine::Engine;
use super::http::{Api, parse_device_list};
use super::memberlog::{self, LanMembers};
use super::presence::{self, CursorRange, PagePoint, Peer};
use super::roster::Roster;
use super::{finish_join, register_person, runtime, upload_recovery};
use crate::cache::Cache;
use crate::error::{Error, Result};
use crate::library::{ChangeKind, Library, OpenOptions};
use crate::util::{b64_decode, b64_encode, now_ms};

/// Verified members, in the cache, so a library knows its people offline.
const MEMBERS_KEY: &str = "collab_members";
/// Until when an invite of this library may still bring a request.
const INVITES_UNTIL_KEY: &str = "collab_invites_until";
/// Synced setting per person: `{"name", "color"}`.
const PERSON_SETTING: &str = "collab.person.";
/// Synced setting per invite: `{"k": secret, "role", "exp"}`.
const INVITE_SETTING: &str = "collab.invite.";
/// How often the background task looks for join requests and changes.
const POLL_EVERY: Duration = Duration::from_secs(10);
/// Members are read again after this long, or at once when someone
/// unknown shows up.
const MEMBERS_FRESH: Duration = Duration::from_secs(120);
const REQUEST_AD: &[u8] = b"inkstead-join-v1";
const ANSWER_AD: &[u8] = b"inkstead-join-answer-v1";
const LINK_SCHEME: &str = "inkstead";
const LINK_HOST: &str = "join";
const HOSTED_LINK: &str = "https://inkstead.app/i/";

/// Person colors (ARGB), picked by the first byte of the person id.
const PALETTE: [u32; 12] = [
    0xffe5_484d,
    0xfff7_6b15,
    0xffb2_7b00,
    0xff30_a46c,
    0xff12_a594,
    0xff00_90ff,
    0xff3e_63dd,
    0xff8e_4ec6,
    0xffd6_409f,
    0xff97_8365,
    0xff46_a758,
    0xff6e_56cf,
];

/// What a member may do (SYN-25).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum MemberRole {
    Owner,
    Admin,
    Editor,
    Reader,
}

impl MemberRole {
    fn from_pb(role: i32) -> Option<MemberRole> {
        match Role::try_from(role).ok()? {
            Role::Owner => Some(MemberRole::Owner),
            Role::Admin => Some(MemberRole::Admin),
            Role::Editor => Some(MemberRole::Editor),
            Role::Reader => Some(MemberRole::Reader),
            Role::Unspecified => None,
        }
    }

    fn to_pb(self) -> Role {
        match self {
            MemberRole::Owner => Role::Owner,
            MemberRole::Admin => Role::Admin,
            MemberRole::Editor => Role::Editor,
            MemberRole::Reader => Role::Reader,
        }
    }

    pub fn as_str(self) -> &'static str {
        match self {
            MemberRole::Owner => "owner",
            MemberRole::Admin => "admin",
            MemberRole::Editor => "editor",
            MemberRole::Reader => "reader",
        }
    }

    fn from_name(name: &str) -> Option<MemberRole> {
        match name {
            "owner" => Some(MemberRole::Owner),
            "admin" => Some(MemberRole::Admin),
            "editor" => Some(MemberRole::Editor),
            "reader" => Some(MemberRole::Reader),
            _ => None,
        }
    }

    pub fn can_write(self) -> bool {
        self != MemberRole::Reader
    }

    pub fn can_manage(self) -> bool {
        matches!(self, MemberRole::Owner | MemberRole::Admin)
    }
}

/// A person in a library.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Member {
    /// The person id, base64url.
    pub person_id: String,
    pub name: String,
    /// ARGB.
    pub color: u32,
    pub role: MemberRole,
    pub this_person: bool,
    /// One of their devices is connected to the server.
    pub online: bool,
}

/// An open invite.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Invite {
    pub id: String,
    /// The link to send; empty when this device doesn't know the secret
    /// (an invite made before it joined).
    pub link: String,
    pub role: MemberRole,
    pub expires_ms: i64,
    pub max_uses: u32,
    pub uses: u32,
    pub confirm: bool,
}

/// Someone who opened an invite and waits for a yes (SYN-25).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct JoinRequest {
    pub id: String,
    pub name: String,
    pub platform: String,
    pub role: MemberRole,
    /// 6 digits; the other person's screen shows the same.
    pub confirm_code: String,
    pub created_ms: i64,
}

/// What an invite link says before joining.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct InviteLink {
    /// Empty for an invite over the local network.
    pub server_url: String,
    /// From the link, for the screen only (not checked).
    pub library_name: String,
    /// The library has no server: joining needs the inviting device on
    /// the same network (`docs/collaboration.md` 3.3).
    pub over_lan: bool,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize, PartialEq)]
struct KnownDevice {
    device: String,
    #[serde(rename = "box")]
    box_pk: String,
    revoked: bool,
    #[serde(default)]
    online: bool,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize, PartialEq)]
struct KnownMember {
    person: String,
    role: i32,
    devices: Vec<KnownDevice>,
}

/// The members as this device checked them.
#[derive(Clone, Debug, Default, Serialize, Deserialize, PartialEq)]
struct Members {
    list: Vec<KnownMember>,
    /// For the next membership entry.
    next_idx: u64,
    head_hash: String,
}

impl Members {
    fn role_of(&self, person: &[u8]) -> Option<MemberRole> {
        let id = b64_encode(person);
        self.list
            .iter()
            .find(|m| m.person == id)
            .and_then(|m| MemberRole::from_pb(m.role))
    }

    fn by_device(&self, device: &[u8]) -> Option<(&KnownMember, &KnownDevice)> {
        let id = b64_encode(device);
        self.list.iter().find_map(|m| {
            m.devices
                .iter()
                .find(|d| d.device == id && !d.revoked)
                .map(|d| (m, d))
        })
    }
}

/// A join request this device opened, waiting for the user.
#[derive(Clone, Debug)]
struct Pending {
    request_id: Vec<u8>,
    invite_id: Vec<u8>,
    person: Vec<u8>,
    device: Vec<u8>,
    box_pk: Vec<u8>,
    name: String,
    platform: String,
    role: MemberRole,
    confirm_code: String,
    created_ms: i64,
    invite_key: [u8; 32],
}

impl Pending {
    /// The id the app answers with. It covers the keys that would be let in
    /// and what the person sees: another request, or the same one with
    /// another role, has another id. The joining device picks `request_id`
    /// and the server names the role, so `request_id` alone isn't enough.
    fn answer_id(&self) -> String {
        bound_id(&[
            &self.request_id,
            &self.invite_id,
            &self.person,
            &self.device,
            &self.box_pk,
            self.name.as_bytes(),
            self.platform.as_bytes(),
            self.role.as_str().as_bytes(),
            self.confirm_code.as_bytes(),
        ])
    }
}

#[derive(Serialize, Deserialize)]
struct RequestWire {
    v: u32,
    person: String,
    device: String,
    #[serde(rename = "box")]
    box_pk: String,
    name: String,
    platform: String,
}

#[derive(Serialize, Deserialize, Default)]
struct AnswerWire {
    v: u32,
    accept: bool,
    #[serde(default)]
    space: String,
    #[serde(default)]
    library: String,
    #[serde(default)]
    name: String,
    #[serde(default)]
    owner: String,
}

#[derive(Serialize, Deserialize)]
struct InviteSecret {
    k: String,
    role: String,
    exp: i64,
    /// An invite of a library without a server, answered over the LAN.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    lan: bool,
    /// LAN invites count their uses here: no server does.
    #[serde(default, skip_serializing_if = "is_zero")]
    max: u32,
    #[serde(default, skip_serializing_if = "is_zero")]
    used: u32,
}

fn is_zero(n: &u32) -> bool {
    *n == 0
}

impl InviteSecret {
    fn open_on_lan(&self) -> bool {
        self.lan && self.exp > now_ms() && self.used < self.max.max(1)
    }

    fn secret(&self) -> Option<[u8; 32]> {
        b64_decode(&self.k).and_then(|k| <[u8; 32]>::try_from(k).ok())
    }
}

/// A yes or no for a join request that came over the LAN, and where the
/// outcome goes.
type LanAnswer = (bool, tokio::sync::oneshot::Sender<Result<()>>);

/// The collaboration state of one library's engine.
pub(crate) struct Collab {
    pub(crate) local: Mutex<presence::Local>,
    /// Something to send in the presence channel.
    pub(crate) wake: Notify,
    pub(crate) remote: Mutex<presence::Remote>,
    members: Mutex<Option<Members>>,
    refreshed: Mutex<Option<Instant>>,
    /// Wakes the background task (someone unknown showed up, a role
    /// changed).
    pub(crate) poke: Notify,
    stale: AtomicBool,
    requests: Mutex<Vec<Pending>>,
    /// One membership change at a time from this device.
    writing: tokio::sync::Mutex<()>,
    /// This person's role as the server last reported it (`SpaceInfo`).
    space_role: AtomicI32,
    /// Requests this device answered; the server may list one once more.
    answered: Mutex<std::collections::HashSet<Vec<u8>>>,
    /// True while the server connection is live and sends the presence;
    /// otherwise the LAN does (`docs/collaboration.md` 5).
    pub(crate) server_live: AtomicBool,
    /// Wakes the LAN's presence task, like `wake` does the server's.
    pub(crate) lan_wake: Notify,
    /// Every presence plaintext made, for the LAN sessions.
    pub(crate) lan_out: tokio::sync::broadcast::Sender<Vec<u8>>,
    /// The person this device follows ("Follow", `docs/collaboration.md`
    /// 6.5).
    pub(crate) following: Mutex<Option<Vec<u8>>>,
    /// The members as the devices keep them, in a library shared without a
    /// server (`docs/collaboration.md` 3.3).
    lan: Mutex<Option<LanMembers>>,
    /// Bumped when those changed: the LAN sessions pass them on.
    pub(crate) members_changed: tokio::sync::watch::Sender<u64>,
    /// Join requests over the LAN waiting for the user, by request id.
    /// By request id: the [`Pending::answer_id`] and where its answer goes.
    #[allow(clippy::type_complexity)]
    lan_answers: Mutex<HashMap<Vec<u8>, (String, tokio::sync::oneshot::Sender<LanAnswer>)>>,
}

impl Collab {
    pub(crate) fn new(cache: &Cache) -> Collab {
        let members = cache
            .get(MEMBERS_KEY)
            .and_then(|b| serde_json::from_slice::<Members>(&b).ok());
        Collab {
            local: Mutex::new(presence::Local::default()),
            wake: Notify::new(),
            remote: Mutex::new(presence::Remote::default()),
            members: Mutex::new(members),
            refreshed: Mutex::new(None),
            poke: Notify::new(),
            stale: AtomicBool::new(true),
            requests: Mutex::new(Vec::new()),
            writing: tokio::sync::Mutex::new(()),
            space_role: AtomicI32::new(0),
            answered: Mutex::new(Default::default()),
            server_live: AtomicBool::new(false),
            lan_wake: Notify::new(),
            lan_out: tokio::sync::broadcast::channel(64).0,
            following: Mutex::new(None),
            lan: Mutex::new(None),
            members_changed: tokio::sync::watch::channel(0).0,
            lan_answers: Mutex::new(HashMap::new()),
        }
    }

    /// The device of a member (any role) whose box key is `box_pk`: another
    /// person's device that may connect over the LAN.
    pub(crate) fn device_by_box(&self, box_pk: &[u8]) -> Option<Vec<u8>> {
        let id = b64_encode(box_pk);
        let members = self.members.lock().unwrap_or_else(|e| e.into_inner());
        members.as_ref()?.list.iter().find_map(|m| {
            m.devices
                .iter()
                .find(|d| d.box_pk == id && !d.revoked)
                .and_then(|d| b64_decode(&d.device))
        })
    }

    pub(crate) fn set_space_role(&self, role: i32) {
        self.space_role.store(role, Ordering::SeqCst);
    }

    /// True when the server says this person may only read.
    pub(crate) fn is_reader(&self) -> bool {
        self.space_role.load(Ordering::SeqCst) == Role::Reader as i32
    }

    /// True when the server reported a non-owner role for this shared library
    /// (SYN-27: only owners may move a shared space to another server).
    pub(crate) fn is_non_owner(&self) -> bool {
        let role = self.space_role.load(Ordering::SeqCst);
        role != 0 && role != Role::Owner as i32
    }

    fn members(&self) -> Option<Members> {
        self.members
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    /// The person of an active device of a member.
    pub(crate) fn person_of(&self, device: &[u8]) -> Option<Vec<u8>> {
        let members = self.members.lock().unwrap_or_else(|e| e.into_inner());
        let (m, _) = members.as_ref()?.by_device(device)?;
        b64_decode(&m.person)
    }

    /// The person of any device a member has had, removed ones too (who
    /// wrote something earlier).
    pub(crate) fn person_of_any(&self, device: &[u8]) -> Option<Vec<u8>> {
        let id = b64_encode(device);
        let members = self.members.lock().unwrap_or_else(|e| e.into_inner());
        members
            .as_ref()?
            .list
            .iter()
            .find(|m| m.devices.iter().any(|d| d.device == id))
            .and_then(|m| b64_decode(&m.person))
    }

    /// True when `device` is an active device of a member who may write.
    pub(crate) fn may_write(&self, device: &[u8]) -> bool {
        let members = self.members.lock().unwrap_or_else(|e| e.into_inner());
        members
            .as_ref()
            .and_then(|m| m.by_device(device))
            .and_then(|(m, _)| MemberRole::from_pb(m.role))
            .is_some_and(MemberRole::can_write)
    }

    /// Every active device of every member, with its box key: who gets a
    /// new library key. `None` while the members are unknown.
    pub(crate) fn key_holders(&self) -> Option<Vec<(Vec<u8>, Vec<u8>)>> {
        let members = self.members()?;
        Some(
            members
                .list
                .iter()
                .flat_map(|m| m.devices.iter())
                .filter(|d| !d.revoked)
                .filter_map(|d| Some((b64_decode(&d.device)?, b64_decode(&d.box_pk)?)))
                .collect(),
        )
    }

    /// Asks the background task to read the members again soon.
    pub(crate) fn mark_stale(&self) {
        self.stale.store(true, Ordering::SeqCst);
        self.poke.notify_one();
    }

    fn other_people(&self, me: &[u8]) -> usize {
        let me = b64_encode(me);
        self.members()
            .map(|m| m.list.iter().filter(|p| p.person != me).count())
            .unwrap_or(0)
    }
}

fn color_of(person: &[u8]) -> u32 {
    PALETTE[person.first().copied().unwrap_or(0) as usize % PALETTE.len()]
}

fn invite_id_of(secret: &[u8; 32]) -> [u8; 16] {
    let full = blake3::derive_key("inkstead invite id v1", secret);
    let mut id = [0u8; 16];
    id.copy_from_slice(&full[..16]);
    id
}

fn invite_key_of(secret: &[u8; 32]) -> [u8; 32] {
    blake3::derive_key("inkstead invite key v1", secret)
}

fn join_confirm_code(secret_key: &[u8; 32], request_id: &[u8], person: &[u8]) -> String {
    let mut h = blake3::Hasher::new();
    h.update(secret_key);
    h.update(request_id);
    h.update(person);
    let hash = h.finalize();
    let n = u32::from_be_bytes(hash.as_bytes()[..4].try_into().unwrap_or_default());
    format!("{:06}", n % 1_000_000)
}

fn ad(prefix: &[u8], invite_id: &[u8], request_id: &[u8]) -> Vec<u8> {
    let mut out = prefix.to_vec();
    out.extend_from_slice(invite_id);
    out.extend_from_slice(request_id);
    out
}

/// The link for an invite (`docs/collaboration.md` 3.1).
fn invite_link(server_url: &str, secret: &[u8; 32], library_name: &str) -> String {
    link_with(server_url, secret, library_name, &[])
}

/// The link for an invite over the LAN: `s=lan` and this device's
/// addresses (`docs/collaboration.md` 3.3).
fn lan_invite_link(engine: &Engine, secret: &[u8; 32]) -> Result<String> {
    let lan = engine.mesh.lan().ok_or_else(|| {
        Error::InvalidArgument(
            "Sync over this network is off or paused; turn it on to invite people without a server."
                .into(),
        )
    })?;
    let addresses = super::lan::local_addresses(lan.port);
    Ok(link_with(
        LAN_SERVER,
        secret,
        &engine.config().shared.library_name,
        &addresses,
    ))
}

fn link_with(
    server_url: &str,
    secret: &[u8; 32],
    library_name: &str,
    addresses: &[String],
) -> String {
    let mut url = reqwest::Url::parse(&format!("{LINK_SCHEME}://{LINK_HOST}"))
        .unwrap_or_else(|_| unreachable!("a fixed URL parses"));
    url.query_pairs_mut()
        .append_pair("v", "1")
        .append_pair("s", server_url)
        .append_pair("k", &b64_encode(secret))
        .append_pair("n", library_name);
    if !addresses.is_empty() {
        url.query_pairs_mut().append_pair("a", &addresses.join(","));
    }
    url.to_string()
}

/// `s` of a link to a library without a server.
const LAN_SERVER: &str = "lan";

struct ParsedLink {
    /// `lan` for an invite over the LAN.
    server_url: String,
    secret: [u8; 32],
    name: String,
    /// Where the inviting device listens (LAN invites only).
    addresses: Vec<String>,
}

fn parse_link(link: &str) -> Option<ParsedLink> {
    let link = link.trim();
    let url = reqwest::Url::parse(link).ok()?;
    let pairs: Vec<(String, String)> = if url.scheme() == LINK_SCHEME {
        if url.host_str() != Some(LINK_HOST) {
            return None;
        }
        url.query_pairs()
            .map(|(k, v)| (k.into_owned(), v.into_owned()))
            .collect()
    } else if link.starts_with(HOSTED_LINK) {
        // `https://inkstead.app/i/#<query>`: the part after `#`.
        url::form_urlencoded_parse(url.fragment()?)
    } else {
        return None;
    };
    let get = |key: &str| pairs.iter().find(|(k, _)| k == key).map(|(_, v)| v.clone());
    if get("v").as_deref() != Some("1") {
        return None;
    }
    let secret: [u8; 32] = b64_decode(&get("k")?)?.try_into().ok()?;
    let s = get("s")?;
    let server_url = if s == LAN_SERVER {
        s
    } else {
        super::http::normalize_server_url(&s).ok()?
    };
    let addresses = get("a")
        .map(|a| {
            a.split(',')
                .map(str::trim)
                .filter(|a| !a.is_empty())
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    Some(ParsedLink {
        server_url,
        secret,
        name: get("n").unwrap_or_default(),
        addresses,
    })
}

mod url {
    /// `a=b&c=d`, percent-decoded.
    pub(super) fn form_urlencoded_parse(text: &str) -> Vec<(String, String)> {
        let Ok(url) = reqwest::Url::parse(&format!("inkstead://x/?{text}")) else {
            return Vec::new();
        };
        url.query_pairs()
            .map(|(k, v)| (k.into_owned(), v.into_owned()))
            .collect()
    }
}

/// A library folder found by [`libraries_in`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LibraryFolder {
    pub path: String,
    pub id: String,
    pub name: String,
}

/// The libraries directly inside `dir` (where an app keeps the libraries
/// shared with it), by name.
pub fn libraries_in(dir: &Path) -> Vec<LibraryFolder> {
    let mut out: Vec<LibraryFolder> = std::fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|entry| {
            let path = entry.path();
            let bytes = std::fs::read(
                path.join(crate::library::INKSTEAD_DIR)
                    .join(crate::library::LIBRARY_FILE),
            )
            .ok()?;
            let info: crate::library::LibraryInfo = serde_json::from_slice(&bytes).ok()?;
            Some(LibraryFolder {
                path: path.to_string_lossy().into_owned(),
                id: info.id,
                name: info.name,
            })
        })
        .collect();
    out.sort_by_key(|l| l.name.to_lowercase());
    out
}

/// What an invite link names, or `None` for anything that is not one.
pub fn parse_invite_link(link: &str) -> Option<InviteLink> {
    parse_link(link).map(|l| {
        let over_lan = l.server_url == LAN_SERVER;
        InviteLink {
            server_url: if over_lan {
                String::new()
            } else {
                l.server_url
            },
            library_name: l.name,
            over_lan,
        }
    })
}

/// Roles by person, the next index and the head hash of a membership log.
pub(crate) type Replayed = (BTreeMap<Vec<u8>, i32>, u64, Vec<u8>);

/// Replays the membership log (`docs/collaboration.md` 4): every entry
/// signed by someone who could make it at that point. Returns the roles,
/// the next index and the head hash.
pub(crate) fn replay_membership(v: &Value) -> Result<Replayed> {
    let bad = |what: &str| Error::Sync(format!("the membership log {what}"));
    let mut roles: BTreeMap<Vec<u8>, i32> = BTreeMap::new();
    let mut prev: Vec<u8> = Vec::new();
    let entries = v["entries"].as_array().cloned().unwrap_or_default();
    for (i, item) in entries.iter().enumerate() {
        let bytes = item["entry"]
            .as_str()
            .and_then(b64_decode)
            .ok_or_else(|| bad("can't be read"))?;
        let sig = item["sig"]
            .as_str()
            .and_then(b64_decode)
            .ok_or_else(|| bad("can't be read"))?;
        let e = MembershipEntry::decode(bytes.as_slice()).map_err(|_| bad("can't be read"))?;
        if e.idx != i as u64 || e.prev_hash != prev {
            return Err(bad("is not a valid chain"));
        }
        if !super::crypto::verify(&e.signer, &membership_entry_signing_bytes(&bytes), &sig) {
            return Err(bad("has a bad signature"));
        }
        let action = MemberAction::try_from(e.action).unwrap_or(MemberAction::Unspecified);
        let role = Role::try_from(e.role).unwrap_or(Role::Unspecified);
        if i == 0 {
            if action != MemberAction::Add || role != Role::Owner || e.signer != e.person_id {
                return Err(bad("does not start with its owner"));
            }
        } else {
            let signer = roles.get(&e.signer).copied();
            let target = roles.get(&e.person_id).copied();
            let owner = Role::Owner as i32;
            let allowed = match signer {
                Some(r) if r == owner => true,
                Some(r) if r == Role::Admin as i32 => target != Some(owner) && role != Role::Owner,
                _ => false,
            };
            if !allowed {
                return Err(bad("has an entry its signer could not make"));
            }
        }
        match action {
            MemberAction::Add | MemberAction::SetRole => {
                if role == Role::Unspecified {
                    return Err(bad("has an entry without a role"));
                }
                roles.insert(e.person_id.clone(), role as i32);
            }
            MemberAction::Remove => {
                roles.remove(&e.person_id);
            }
            MemberAction::Unspecified => return Err(bad("has an unknown entry")),
        }
        prev = blake3::hash(&bytes).as_bytes().to_vec();
    }
    if entries.is_empty() {
        return Err(bad("is empty"));
    }
    Ok((roles, entries.len() as u64, prev))
}

/// Reads the membership log and every member's device list from the
/// server and keeps what checks out.
pub(crate) async fn refresh_members(engine: &Engine) -> Result<()> {
    let cfg = engine.config();
    let token = engine.api.device_token(&cfg.device()).await?;
    let sid = b64_encode(&cfg.shared.space_id);
    let log = engine
        .api
        .json(
            Method::GET,
            &format!("/v1/spaces/{sid}/membership"),
            Some(&token),
            None,
        )
        .await?;
    let (roles, next_idx, head) = replay_membership(&log)?;
    let listed = engine
        .api
        .json(
            Method::GET,
            &format!("/v1/spaces/{sid}/members"),
            Some(&token),
            None,
        )
        .await?;
    let mut list = Vec::new();
    for (person, role) in &roles {
        let pid = b64_encode(person);
        let Some(item) = listed["members"]
            .as_array()
            .into_iter()
            .flatten()
            .find(|m| m["person_id"].as_str() == Some(&pid))
        else {
            continue;
        };
        // A list that doesn't check out leaves the person without devices.
        let devices = parse_device_list(person, item).unwrap_or_default();
        let online: Vec<String> = item["devices"]
            .as_array()
            .into_iter()
            .flatten()
            .filter(|d| d["online"].as_bool() == Some(true))
            .filter_map(|d| d["device_pk"].as_str().map(str::to_owned))
            .collect();
        list.push(KnownMember {
            person: pid,
            role: *role,
            devices: devices
                .devices
                .iter()
                .map(|d| {
                    let device = b64_encode(&d.device_pk);
                    KnownDevice {
                        online: online.contains(&device),
                        device,
                        box_pk: b64_encode(&d.box_pk),
                        revoked: d.revoked,
                    }
                })
                .collect(),
        });
    }
    let members = Members {
        list,
        next_idx,
        head_hash: b64_encode(&head),
    };
    let collab = &engine.collab;
    let changed = {
        let mut slot = collab.members.lock().unwrap_or_else(|e| e.into_inner());
        let changed = slot.as_ref() != Some(&members);
        *slot = Some(members.clone());
        changed
    };
    *collab.refreshed.lock().unwrap_or_else(|e| e.into_inner()) = Some(Instant::now());
    collab.stale.store(false, Ordering::SeqCst);
    if changed {
        let _ = engine.cache.set(
            MEMBERS_KEY,
            &serde_json::to_vec(&members).unwrap_or_default(),
        );
        if let Some(lib) = engine.lib_arc() {
            lib.notify(ChangeKind::Members, None);
        }
    }
    Ok(())
}

/// Appends one signed entry to the membership log. Reads the log again
/// and retries once when someone else changed it in the meantime.
async fn append_membership(
    engine: &Engine,
    action: MemberAction,
    person: &[u8],
    role: Role,
) -> Result<()> {
    for attempt in 0..2 {
        if attempt > 0 || engine.collab.members().is_none() {
            refresh_members(engine).await?;
        }
        let members = engine
            .collab
            .members()
            .ok_or_else(|| Error::Sync("the members could not be read".into()))?;
        let cfg = engine.config();
        let identity = cfg.shared.identity();
        let entry = MembershipEntry {
            idx: members.next_idx,
            prev_hash: b64_decode(&members.head_hash).unwrap_or_default(),
            action: action as i32,
            person_id: person.to_vec(),
            role: role as i32,
            at_ms: now_ms(),
            signer: identity.public.to_vec(),
        };
        let bytes = entry.encode_to_vec();
        let token = engine.api.device_token(&cfg.device()).await?;
        let result = engine
            .api
            .json(
                Method::POST,
                &format!("/v1/spaces/{}/membership", b64_encode(&cfg.shared.space_id)),
                Some(&token),
                Some(json!({
                    "entry": b64_encode(&bytes),
                    "sig": b64_encode(&identity.sign(&membership_entry_signing_bytes(&bytes))),
                })),
            )
            .await;
        match result {
            Ok(_) => return refresh_members(engine).await,
            Err(Error::Sync(m)) if attempt == 0 && m.contains("changed in the meantime") => {}
            Err(e) => return Err(e),
        }
    }
    Err(Error::Sync(
        "The members changed in the meantime; try again.".into(),
    ))
}

/// A new library key (epoch + 1) for every active device of every member
/// (SYN-08, `docs/collaboration.md` 9).
pub(crate) async fn rotate_key(engine: &Engine) -> Result<()> {
    let cfg = engine.config();
    let token = engine.api.device_token(&cfg.device()).await?;
    let holders = match engine.collab.key_holders() {
        Some(h) if !h.is_empty() => h,
        _ => engine
            .refresh_devices()
            .await?
            .active()
            .map(|d| (d.device_pk.clone(), d.box_pk.clone()))
            .collect(),
    };
    let epoch = cfg.shared.current_epoch() + 1;
    let key: [u8; 32] = random();
    let mut boxes = Vec::new();
    for (device, box_pk) in &holders {
        boxes.push(
            json!({ "device": b64_encode(device), "sealed": b64_encode(&seal(&key, box_pk)?) }),
        );
    }
    engine
        .api
        .json(
            Method::PUT,
            &format!("/v1/spaces/{}/keyboxes", b64_encode(&cfg.shared.space_id)),
            Some(&token),
            Some(json!({ "epoch": epoch, "keyboxes": boxes })),
        )
        .await?;
    engine.update_config(|c| c.shared.set_key(epoch, &key))?;
    upload_recovery(&engine.api, &token, &engine.config().shared).await?;
    engine.sync_now();
    Ok(())
}

fn my_role(engine: &Engine) -> Option<MemberRole> {
    let me = engine.config().shared.person_id();
    engine.collab.members().and_then(|m| m.role_of(&me))
}

/// Looks for new join requests (an admin's device) and opens them.
async fn poll_requests(engine: &Engine) -> Result<()> {
    let Some(lib) = engine.lib_arc() else {
        return Ok(());
    };
    let cfg = engine.config();
    let token = engine.api.device_token(&cfg.device()).await?;
    let v = engine
        .api
        .json(
            Method::GET,
            &format!("/v1/spaces/{}/requests", b64_encode(&cfg.shared.space_id)),
            Some(&token),
            None,
        )
        .await?;
    let mut found = Vec::new();
    let answered = engine
        .collab
        .answered
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .clone();
    for r in v["requests"].as_array().into_iter().flatten() {
        let (Some(request_id), Some(invite_id), Some(person), Some(sealed)) = (
            r["request_id"].as_str().and_then(b64_decode),
            r["invite_id"].as_str().and_then(b64_decode),
            r["person_id"].as_str().and_then(b64_decode),
            r["sealed"].as_str().and_then(b64_decode),
        ) else {
            continue;
        };
        if answered.contains(&request_id) {
            continue;
        }
        let Some(secret) = lib
            .setting(&format!("{INVITE_SETTING}{}", b64_encode(&invite_id)))
            .ok()
            .flatten()
            .and_then(|s| serde_json::from_str::<InviteSecret>(&s).ok())
            .and_then(|s| b64_decode(&s.k))
            .and_then(|k| <[u8; 32]>::try_from(k).ok())
        else {
            continue;
        };
        let key = invite_key_of(&secret);
        let Ok(plain) = decrypt(&key, &sealed, &ad(REQUEST_AD, &invite_id, &request_id)) else {
            continue;
        };
        let Ok(wire) = serde_json::from_slice::<RequestWire>(&plain) else {
            continue;
        };
        // The request names the person the server saw asking.
        if b64_decode(&wire.person).as_deref() != Some(person.as_slice()) {
            continue;
        }
        let (Some(device), Some(box_pk)) = (b64_decode(&wire.device), b64_decode(&wire.box_pk))
        else {
            continue;
        };
        let role = r["role"]
            .as_str()
            .and_then(MemberRole::from_name)
            .unwrap_or(MemberRole::Reader);
        found.push((
            r["confirm"].as_bool().unwrap_or(true),
            Pending {
                confirm_code: join_confirm_code(&secret, &request_id, &person),
                request_id,
                invite_id,
                person,
                device,
                box_pk,
                name: wire.name.chars().take(80).collect(),
                platform: wire.platform.chars().take(32).collect(),
                role,
                created_ms: r["created_ms"].as_i64().unwrap_or(0),
                invite_key: key,
            },
        ));
    }
    let mut waiting = Vec::new();
    for (confirm, pending) in found {
        if confirm {
            waiting.push(pending);
        } else if let Err(e) = accept_pending(engine, &pending).await {
            super::trace::event("join_accept_failed", format_args!("error={e}"));
        }
    }
    let changed = {
        let mut slot = engine
            .collab
            .requests
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        let ids = |l: &[Pending]| l.iter().map(|p| p.request_id.clone()).collect::<Vec<_>>();
        let changed = ids(&slot) != ids(&waiting);
        *slot = waiting;
        changed
    };
    if changed {
        lib.notify(ChangeKind::Members, None);
    }
    Ok(())
}

/// Lets a requester in: membership, keys, the answer.
async fn accept_pending(engine: &Engine, p: &Pending) -> Result<()> {
    let _guard = engine.collab.writing.lock().await;
    if engine
        .collab
        .answered
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .contains(&p.request_id)
    {
        return Ok(());
    }
    refresh_members(engine).await?;
    let known = engine
        .collab
        .members()
        .and_then(|m| m.role_of(&p.person))
        .is_some();
    if !known {
        append_membership(engine, MemberAction::Add, &p.person, p.role.to_pb()).await?;
    }
    let members = engine
        .collab
        .members()
        .ok_or_else(|| Error::Sync("the members could not be read".into()))?;
    let device_ok = members.by_device(&p.device).is_some_and(|(m, d)| {
        m.person == b64_encode(&p.person) && b64_decode(&d.box_pk).as_deref() == Some(&p.box_pk)
    });
    if !device_ok {
        return Err(Error::Sync(
            "The device that asked is not in that person's device list.".into(),
        ));
    }
    let cfg = engine.config();
    let token = engine.api.device_token(&cfg.device()).await?;
    for epoch in cfg.shared.keys.keys() {
        if let Some(key) = cfg.shared.key(*epoch) {
            engine
                .api
                .put_keybox(
                    &token,
                    &cfg.shared.space_id,
                    &p.device,
                    *epoch,
                    &seal(&key, &p.box_pk)?,
                )
                .await?;
        }
    }
    // Their name and color, so everyone sees who joined (a reader can't
    // write it themselves).
    if let Some(lib) = engine.lib_arc() {
        let pid = b64_encode(&p.person);
        let value = json!({"name": p.name, "color": color_of(&p.person)}).to_string();
        let _ = lib.set_setting(&format!("{PERSON_SETTING}{pid}"), &value);
    }
    let answer = AnswerWire {
        v: 1,
        accept: true,
        space: b64_encode(&cfg.shared.space_id),
        library: cfg.shared.library_id.clone(),
        name: cfg.shared.library_name.clone(),
        owner: members
            .list
            .iter()
            .find(|m| m.role == Role::Owner as i32)
            .map(|m| m.person.clone())
            .unwrap_or_default(),
    };
    send_answer(engine, &token, p, &answer).await?;
    remove_pending(engine, &p.request_id);
    Ok(())
}

impl Collab {
    fn mark_answered(&self, request_id: &[u8]) {
        self.answered
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .insert(request_id.to_vec());
    }
}

async fn send_answer(engine: &Engine, token: &str, p: &Pending, answer: &AnswerWire) -> Result<()> {
    let sealed = encrypt(
        &p.invite_key,
        &serde_json::to_vec(answer).unwrap_or_default(),
        &ad(ANSWER_AD, &p.invite_id, &p.request_id),
    )?;
    engine
        .api
        .json(
            Method::POST,
            &format!(
                "/v1/spaces/{}/requests/{}",
                b64_encode(&engine.config().shared.space_id),
                b64_encode(&p.request_id)
            ),
            Some(token),
            Some(json!({"accept": answer.accept, "sealed": b64_encode(&sealed)})),
        )
        .await?;
    Ok(())
}

fn remove_pending(engine: &Engine, request_id: &[u8]) {
    engine.collab.mark_answered(request_id);
    engine
        .collab
        .requests
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .retain(|r| r.request_id != request_id);
    if let Some(lib) = engine.lib_arc() {
        lib.notify(ChangeKind::Members, None);
    }
}

/// The background work of a library with a server: members kept fresh,
/// join requests looked for while an invite is open, people who left
/// dropped from presence.
pub(crate) fn start(engine: &Arc<Engine>) {
    let weak: Weak<Engine> = Arc::downgrade(engine);
    runtime().spawn(async move {
        loop {
            let poke = match weak.upgrade() {
                Some(e) => {
                    let collab_wait = async {
                        tokio::select! {
                            _ = tokio::time::sleep(POLL_EVERY) => {}
                            _ = e.collab.poke.notified() => {}
                        }
                    };
                    collab_wait.await;
                    e
                }
                None => return,
            };
            let engine = poke;
            if engine.is_stopped() {
                return;
            }
            if engine
                .collab
                .remote
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .sweep()
                && let Some(lib) = engine.lib_arc()
            {
                lib.notify(ChangeKind::Presence, None);
            }
            if !engine.has_server() || engine.server_state() != super::SyncState::Online {
                continue;
            }
            let fresh = engine
                .collab
                .refreshed
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .is_some_and(|t| t.elapsed() < MEMBERS_FRESH);
            if (!fresh || engine.collab.stale.load(Ordering::SeqCst))
                && let Err(e) = refresh_members(&engine).await
            {
                super::trace::event("members_failed", format_args!("error={e}"));
            }
            let open = engine.cache.get_i64(INVITES_UNTIL_KEY).unwrap_or(0) > now_ms();
            if open
                && my_role(&engine).is_some_and(MemberRole::can_manage)
                && let Err(e) = poll_requests(&engine).await
            {
                super::trace::event("requests_failed", format_args!("error={e}"));
            }
        }
    });
}

// A library shared without a server (`docs/collaboration.md` 3.3): the
// devices keep the members, and join requests come over the LAN.

/// Loads the members a library without a server keeps, when it has any.
pub(crate) fn load_lan(engine: &Engine) {
    if engine.has_server() {
        return;
    }
    let Some(stored) = engine
        .mesh
        .store
        .get(memberlog::STORE_KEY)
        .and_then(|b| LanMembers::from_bytes(&b))
    else {
        return;
    };
    *engine.collab.lan.lock().unwrap_or_else(|e| e.into_inner()) = Some(stored);
    let _ = lan_update(engine, |_| Ok(()));
    let loaded = engine
        .collab
        .lan
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .clone();
    if let Some(m) = loaded {
        apply_lan(engine, &m);
    }
}

/// Changes the members kept on this device, then stores them, works out
/// who may connect and write, and tells the LAN sessions. This person's
/// own device list goes in each time.
fn lan_update<R>(engine: &Engine, f: impl FnOnce(&mut LanMembers) -> Result<R>) -> Result<R> {
    let me = engine.config().shared.person_id();
    let roster = engine.mesh.roster();
    let (out, state) = {
        let mut slot = engine.collab.lan.lock().unwrap_or_else(|e| e.into_inner());
        let before = slot.clone();
        let mut m = before.clone().unwrap_or_default();
        let out = f(&mut m)?;
        if m.entries.is_empty() {
            return Ok(out);
        }
        m.set_own_roster(&me, &roster);
        let changed = before.as_ref() != Some(&m);
        *slot = Some(m.clone());
        (out, changed.then_some(m))
    };
    if let Some(m) = state {
        apply_lan(engine, &m);
    }
    Ok(out)
}

fn apply_lan(engine: &Engine, m: &LanMembers) {
    let _ = engine.mesh.store.set(memberlog::STORE_KEY, &m.to_bytes());
    if let Some((known, next_idx, head)) = m.known() {
        let members = Members {
            list: known
                .into_iter()
                .map(|k| KnownMember {
                    person: b64_encode(&k.person),
                    role: k.role,
                    devices: k
                        .devices
                        .iter()
                        .map(|d| KnownDevice {
                            device: b64_encode(&d.device_pk),
                            box_pk: b64_encode(&d.box_pk),
                            revoked: d.removed,
                            online: false,
                        })
                        .collect(),
                })
                .collect(),
            next_idx,
            head_hash: b64_encode(&head),
        };
        let changed = {
            let mut slot = engine
                .collab
                .members
                .lock()
                .unwrap_or_else(|e| e.into_inner());
            let changed = slot.as_ref() != Some(&members);
            *slot = Some(members.clone());
            changed
        };
        if changed {
            let _ = engine.cache.set(
                MEMBERS_KEY,
                &serde_json::to_vec(&members).unwrap_or_default(),
            );
            if let Some(lib) = engine.lib_arc() {
                lib.notify(ChangeKind::Members, None);
            }
        }
    }
    // A new library key an owner or admin sealed for this device.
    let cfg = engine.config();
    let found: Vec<(u32, [u8; 32])> = m
        .keys_for(&cfg.device().public, &cfg.boxes())
        .into_iter()
        .filter(|(epoch, _)| cfg.shared.key(*epoch).is_none())
        .collect();
    if !found.is_empty() {
        let _ = engine.update_config(|c| {
            for (epoch, key) in &found {
                c.shared.set_key(*epoch, key);
            }
        });
        engine.mesh.wake_links();
    }
    // Sessions with devices that are no longer in the library end.
    if let Some(lan) = engine.mesh.lan() {
        let own = engine.mesh.active_members(engine);
        for device in lan.connected_devices() {
            if !own.contains_key(&device) && engine.collab.person_of(&device).is_none() {
                lan.drop_peer(&device);
            }
        }
    }
    if m.removed(&cfg.shared.person_id()) {
        engine.set_state_message(
            super::SyncState::Error,
            Some(
                "You were removed from this shared library. Your copy stays on this device.".into(),
            ),
        );
    }
    engine.collab.members_changed.send_modify(|v| *v += 1);
}

/// The members to pass on to a LAN peer, when this library keeps any.
pub(crate) fn lan_state(engine: &Engine) -> Option<LanMembers> {
    if engine.has_server() {
        return None;
    }
    lan_update(engine, |_| Ok(())).ok()?;
    engine
        .collab
        .lan
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .clone()
}

/// Takes in the members a LAN peer knows. A device that keeps no members
/// yet takes them only from a device of its own person: its first entry
/// is what pins the library's owner.
pub(crate) fn lan_merge(engine: &Engine, other: &LanMembers, from_own_device: bool) {
    if engine.has_server() || other.entries.is_empty() {
        return;
    }
    let has_log = engine
        .collab
        .lan
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .as_ref()
        .is_some_and(|m| !m.entries.is_empty());
    if !has_log && !from_own_device {
        return;
    }
    let identity = engine.config().shared.identity();
    let _ = lan_update(engine, |m| {
        // A device of a member that made an invite before it met its own
        // other devices founded a log of its own; theirs is the real one.
        if from_own_device
            && m.entries == [memberlog::genesis(&identity)]
            && other.entries.first() != m.entries.first()
        {
            m.entries.clear();
        }
        m.merge(other, Some(&identity), now_ms());
        Ok(())
    });
}

/// This device's own device list changed (a device added or removed).
pub(crate) fn lan_roster_changed(engine: &Engine) {
    if !engine.has_server() {
        let _ = lan_update(engine, |_| Ok(()));
    }
}

fn stored_invite(lib: &Library, invite_id: &str) -> Option<InviteSecret> {
    lib.setting(&format!("{INVITE_SETTING}{invite_id}"))
        .ok()
        .flatten()
        .and_then(|s| serde_json::from_str::<InviteSecret>(&s).ok())
}

/// An open invite, as the device answering a join connection sees it.
pub(crate) struct LanInvite {
    pub secret: [u8; 32],
    pub role: MemberRole,
}

/// The invite `invite_id` when it is open, over the LAN, and this person
/// may let people in.
pub(crate) fn open_lan_invite(engine: &Engine, invite_id: &[u8]) -> Option<LanInvite> {
    if engine.has_server() || !my_role(engine).is_some_and(MemberRole::can_manage) {
        return None;
    }
    let lib = engine.lib_arc()?;
    let stored = stored_invite(&lib, &b64_encode(invite_id)).filter(InviteSecret::open_on_lan)?;
    let secret = stored.secret()?;
    if invite_id_of(&secret) != invite_id {
        return None;
    }
    Some(LanInvite {
        secret,
        role: MemberRole::from_name(&stored.role).unwrap_or(MemberRole::Reader),
    })
}

/// A join request that came over the LAN and waits for the user.
pub(crate) struct LanWaiting {
    pub request_id: Vec<u8>,
    pub library_name: String,
    pending: Pending,
    roster: Roster,
}

/// Checks a join request that came over the LAN and lists it for the
/// user ([`Library::join_requests`]).
pub(crate) fn lan_request(
    engine: &Engine,
    invite_id: &[u8; 16],
    invite: &LanInvite,
    v: &Value,
) -> Result<(LanWaiting, tokio::sync::oneshot::Receiver<LanAnswer>)> {
    let bad = || Error::Sync("the join request can't be read".into());
    let get = |key: &str, len: usize| {
        v[key]
            .as_str()
            .and_then(b64_decode)
            .filter(|b| b.len() == len)
            .ok_or_else(bad)
    };
    if v["v"].as_u64() != Some(1) {
        return Err(bad());
    }
    let (request_id, person, device, box_pk) = (
        get("request", 16)?,
        get("person", 32)?,
        get("device", 32)?,
        get("box", 32)?,
    );
    let roster: Roster = serde_json::from_value(v["roster"].clone()).map_err(|_| bad())?;
    // The device that asks is in the person's own signed list.
    let listed = roster
        .members(&person)
        .iter()
        .any(|d| d.device_pk == device && d.box_pk == box_pk && !d.removed);
    if !listed {
        return Err(bad());
    }
    let text = |key: &str, max: usize| -> String {
        v[key]
            .as_str()
            .unwrap_or_default()
            .trim()
            .chars()
            .take(max)
            .collect()
    };
    let pending = Pending {
        confirm_code: join_confirm_code(&invite.secret, &request_id, &person),
        request_id: request_id.clone(),
        invite_id: invite_id.to_vec(),
        person,
        device,
        box_pk,
        name: text("name", 80),
        platform: text("platform", 32),
        role: invite.role,
        created_ms: now_ms(),
        invite_key: invite_key_of(&invite.secret),
    };
    let (tx, rx) = tokio::sync::oneshot::channel();
    {
        let mut requests = engine
            .collab
            .requests
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        if requests.iter().any(|p| p.request_id == request_id) {
            return Err(Error::Sync("this request is already waiting".into()));
        }
        requests.push(pending.clone());
    }
    engine
        .collab
        .lan_answers
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .insert(request_id.clone(), (pending.answer_id(), tx));
    if let Some(lib) = engine.lib_arc() {
        lib.notify(ChangeKind::Members, None);
    }
    Ok((
        LanWaiting {
            request_id,
            library_name: engine.config().shared.library_name,
            pending,
            roster,
        },
        rx,
    ))
}

/// Lets the person of a LAN join request in: the `ADD` entry, their device
/// list, their name, and the answer with the library keys sealed for their
/// device and the members.
pub(crate) fn accept_lan(engine: &Engine, w: &LanWaiting) -> Result<Value> {
    let lib = engine
        .lib_arc()
        .ok_or_else(|| Error::Sync("the library is closed".into()))?;
    let p = &w.pending;
    let invite_id = b64_encode(&p.invite_id);
    let mut stored = stored_invite(&lib, &invite_id)
        .filter(InviteSecret::open_on_lan)
        .ok_or_else(|| Error::Sync("This invite was closed or used up meanwhile.".into()))?;
    let cfg = engine.config();
    let identity = cfg.shared.identity();
    lan_update(engine, |m| {
        let known = m.replay().is_ok_and(|r| r.roles.contains_key(&p.person));
        if !known {
            m.append(
                &identity,
                MemberAction::Add,
                &p.person,
                p.role.to_pb(),
                now_ms(),
            )?;
        }
        m.add_roster(&p.person, &w.roster);
        Ok(())
    })?;
    // Their name and color, so everyone sees who joined (a reader can't
    // write it themselves).
    let pid = b64_encode(&p.person);
    let _ = lib.set_setting(
        &format!("{PERSON_SETTING}{pid}"),
        &json!({"name": p.name, "color": color_of(&p.person)}).to_string(),
    );
    stored.used += 1;
    lib.set_setting(
        &format!("{INVITE_SETTING}{invite_id}"),
        &serde_json::to_string(&stored).unwrap_or_default(),
    )?;
    let mut keys = Vec::new();
    for epoch in cfg.shared.keys.keys() {
        if let Some(key) = cfg.shared.key(*epoch) {
            keys.push(json!({"epoch": epoch, "sealed": b64_encode(&seal(&key, &p.box_pk)?)}));
        }
    }
    let members = lan_state(engine).unwrap_or_default();
    let owner = members
        .known()
        .and_then(|(list, _, _)| {
            list.into_iter()
                .find(|k| k.role == Role::Owner as i32)
                .map(|k| b64_encode(&k.person))
        })
        .unwrap_or_default();
    Ok(json!({
        "v": 1,
        "accept": true,
        "space": b64_encode(&cfg.shared.space_id),
        "library": cfg.shared.library_id,
        "name": cfg.shared.library_name,
        "owner": owner,
        "keys": keys,
        "members": members,
    }))
}

/// A LAN join request is answered or gone.
pub(crate) fn drop_lan_request(engine: &Engine, request_id: &[u8]) {
    engine
        .collab
        .lan_answers
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .remove(request_id);
    remove_pending(engine, request_id);
}

/// Removes someone without a server: the `REMOVE` entry and a new library
/// key sealed for every device of everyone who stays.
fn remove_on_lan(engine: &Engine, person: &[u8]) -> Result<()> {
    let cfg = engine.config();
    let identity = cfg.shared.identity();
    let epoch = cfg.shared.current_epoch() + 1;
    let key: [u8; 32] = random();
    let me = cfg.device().public;
    lan_update(engine, |m| {
        m.append(
            &identity,
            MemberAction::Remove,
            person,
            Role::Unspecified,
            now_ms(),
        )?;
        let (known, _, _) = m
            .known()
            .ok_or_else(|| Error::Sync("the members can't be read".into()))?;
        for k in known {
            for d in k.devices.iter().filter(|d| !d.removed && d.device_pk != me) {
                m.add_keybox(&identity, epoch, &d.device_pk, &seal(&key, &d.box_pk)?);
            }
        }
        Ok(())
    })?;
    engine.update_config(|c| c.shared.set_key(epoch, &key))?;
    engine.mesh.wake_links();
    engine.notify_status_change();
    Ok(())
}

fn block<T>(f: impl std::future::Future<Output = Result<T>>) -> Result<T> {
    runtime().block_on(f)
}

impl Library {
    fn collab_engine(&self) -> Result<Arc<Engine>> {
        let engine = self
            .sync_engine()
            .ok_or_else(|| Error::InvalidArgument("sync is off for this library".into()))?;
        if !engine.has_server() && !super::mesh::lan_enabled(&engine) {
            return Err(Error::InvalidArgument(
                "Sharing needs sync with a server, or sync over this network (cloud folders only connect your own devices)."
                    .into(),
            ));
        }
        Ok(engine)
    }

    /// Waits until the library is registered on the server and live.
    fn collab_ready(&self) -> Result<Arc<Engine>> {
        let engine = self.collab_engine()?;
        if !engine.has_server() {
            return Ok(engine);
        }
        if !engine.config().registered || engine.server_state() != super::SyncState::Online {
            let live = runtime().block_on(engine.wait_live(Duration::from_secs(30)));
            if !live || !engine.config().registered {
                return Err(Error::Sync(
                    "The sync server can't be reached right now; sharing needs it.".into(),
                ));
            }
        }
        Ok(engine)
    }

    /// True when other people are in this library, or an invite is open.
    pub fn is_shared(&self) -> bool {
        let Some(engine) = self.sync_engine() else {
            return false;
        };
        let me = engine.config().shared.person_id();
        engine.collab.other_people(&me) > 0
            || engine.cache.get_i64(INVITES_UNTIL_KEY).unwrap_or(0) > now_ms()
    }

    /// [`Library::person_look`] for a base64url person id.
    pub(crate) fn person_look_b64(&self, person: &str) -> (String, u32) {
        self.person_look(&b64_decode(person).unwrap_or_default())
    }

    /// The name and color others see for a person.
    fn person_look(&self, person: &[u8]) -> (String, u32) {
        let pid = b64_encode(person);
        let stored = self
            .setting(&format!("{PERSON_SETTING}{pid}"))
            .ok()
            .flatten()
            .and_then(|s| serde_json::from_str::<Value>(&s).ok());
        let name = stored
            .as_ref()
            .and_then(|v| v["name"].as_str())
            .filter(|n| !n.trim().is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| "Someone".to_owned());
        let color = stored
            .as_ref()
            .and_then(|v| v["color"].as_u64())
            .map(|c| c as u32)
            .unwrap_or_else(|| color_of(person));
        (name, color)
    }

    /// The name this person goes by in this library.
    pub fn display_name(&self) -> String {
        let Some(engine) = self.sync_engine() else {
            return String::new();
        };
        let cfg = engine.config();
        let (name, _) = self.person_look(&cfg.shared.person_id());
        if name == "Someone" {
            cfg.device_name
        } else {
            name
        }
    }

    /// Sets the name (and keeps the color) others see for this person.
    pub fn set_display_name(&self, name: &str) -> Result<()> {
        let engine = self
            .sync_engine()
            .ok_or_else(|| Error::InvalidArgument("sync is off for this library".into()))?;
        let name = name.trim();
        if name.is_empty() || name.chars().count() > 80 {
            return Err(Error::InvalidArgument(
                "a name is 1 to 80 characters".into(),
            ));
        }
        let me = engine.config().shared.person_id();
        let (_, color) = self.person_look(&me);
        self.set_setting(
            &format!("{PERSON_SETTING}{}", b64_encode(&me)),
            &json!({"name": name, "color": color}).to_string(),
        )
    }

    /// The people in this library, this person first.
    pub fn members(&self) -> Vec<Member> {
        let Some(engine) = self.sync_engine() else {
            return Vec::new();
        };
        let cfg = engine.config();
        let me = b64_encode(&cfg.shared.person_id());
        let Some(members) = engine.collab.members() else {
            return vec![Member {
                person_id: me,
                name: self.display_name(),
                color: color_of(&cfg.shared.person_id()),
                role: MemberRole::Owner,
                this_person: true,
                online: true,
            }];
        };
        let connected = engine.mesh.lan_connected();
        let mut out: Vec<Member> = members
            .list
            .iter()
            .filter_map(|m| {
                let person = b64_decode(&m.person)?;
                let (name, color) = if m.person == me {
                    (self.display_name(), self.person_look(&person).1)
                } else {
                    self.person_look(&person)
                };
                Some(Member {
                    this_person: m.person == me,
                    online: m.person == me
                        || m.devices.iter().any(|d| {
                            !d.revoked
                                && (d.online
                                    || b64_decode(&d.device)
                                        .is_some_and(|k| connected.contains(&k)))
                        }),
                    role: MemberRole::from_pb(m.role)?,
                    person_id: m.person.clone(),
                    name,
                    color,
                })
            })
            .collect();
        out.sort_by_key(|m| (!m.this_person, m.role as u8, m.name.to_lowercase()));
        out
    }

    /// This person's role, when known.
    pub fn my_role(&self) -> Option<MemberRole> {
        let engine = self.sync_engine()?;
        my_role(&engine)
            .or_else(|| (engine.collab.members().is_none()).then_some(MemberRole::Owner))
    }

    /// Reads the members from the server now.
    pub fn refresh_members(&self) -> Result<()> {
        let engine = self.collab_ready()?;
        if !engine.has_server() {
            return lan_update(&engine, |_| Ok(()));
        }
        block(refresh_members(&engine))
    }

    /// Makes an invite and returns it with its link (SYN-25). `valid_hours`
    /// is 1 to 2160; `max_uses` 1 to 1000. Blocks on the network.
    pub fn create_invite(
        &self,
        role: MemberRole,
        confirm: bool,
        valid_hours: u32,
        max_uses: u32,
    ) -> Result<Invite> {
        if role == MemberRole::Owner {
            return Err(Error::InvalidArgument("nobody is invited as owner".into()));
        }
        let engine = self.collab_ready()?;
        if !engine.has_server() {
            return self.create_lan_invite(&engine, role, valid_hours, max_uses);
        }
        let cfg = engine.config();
        let secret: [u8; 32] = random();
        let invite_id = invite_id_of(&secret);
        let expires_ms = now_ms() + i64::from(valid_hours.clamp(1, 2160)) * 3_600_000;
        let max_uses = max_uses.clamp(1, 1000);
        block(async {
            let token = engine.api.device_token(&cfg.device()).await?;
            engine
                .api
                .json(
                    Method::POST,
                    &format!("/v1/spaces/{}/invites", b64_encode(&cfg.shared.space_id)),
                    Some(&token),
                    Some(json!({
                        "invite_id": b64_encode(&invite_id),
                        "role": role.as_str(),
                        "expires_ms": expires_ms,
                        "max_uses": max_uses,
                        "confirm": confirm,
                    })),
                )
                .await?;
            refresh_members(&engine).await
        })?;
        self.set_setting(
            &format!("{INVITE_SETTING}{}", b64_encode(&invite_id)),
            &serde_json::to_string(&InviteSecret {
                k: b64_encode(&secret),
                role: role.as_str().to_owned(),
                exp: expires_ms,
                lan: false,
                max: 0,
                used: 0,
            })
            .unwrap_or_default(),
        )?;
        let until = engine.cache.get_i64(INVITES_UNTIL_KEY).unwrap_or(0);
        engine
            .cache
            .set_i64(INVITES_UNTIL_KEY, until.max(expires_ms))?;
        // This person shows by name to whoever joins.
        let me = cfg.shared.person_id();
        if self
            .setting(&format!("{PERSON_SETTING}{}", b64_encode(&me)))
            .ok()
            .flatten()
            .is_none()
        {
            let _ = self.set_display_name(&cfg.device_name);
        }
        engine.collab.poke.notify_one();
        self.notify(ChangeKind::Members, None);
        Ok(Invite {
            id: b64_encode(&invite_id),
            link: invite_link(&cfg.shared.server_url, &secret, &cfg.shared.library_name),
            role,
            expires_ms,
            max_uses,
            uses: 0,
            confirm,
        })
    }

    /// The open invites. Blocks on the network.
    pub fn invites(&self) -> Result<Vec<Invite>> {
        let engine = self.collab_ready()?;
        if !engine.has_server() {
            return self.lan_invites(&engine);
        }
        let cfg = engine.config();
        let v = block(async {
            let token = engine.api.device_token(&cfg.device()).await?;
            engine
                .api
                .json(
                    Method::GET,
                    &format!("/v1/spaces/{}/invites", b64_encode(&cfg.shared.space_id)),
                    Some(&token),
                    None,
                )
                .await
        })?;
        let mut out = Vec::new();
        let mut until = 0;
        for i in v["invites"].as_array().into_iter().flatten() {
            let Some(id) = i["invite_id"].as_str() else {
                continue;
            };
            let link = self
                .setting(&format!("{INVITE_SETTING}{id}"))
                .ok()
                .flatten()
                .and_then(|s| serde_json::from_str::<InviteSecret>(&s).ok())
                .and_then(|s| b64_decode(&s.k))
                .and_then(|k| <[u8; 32]>::try_from(k).ok())
                .map(|k| invite_link(&cfg.shared.server_url, &k, &cfg.shared.library_name))
                .unwrap_or_default();
            let expires_ms = i["expires_ms"].as_i64().unwrap_or(0);
            until = until.max(expires_ms);
            out.push(Invite {
                id: id.to_owned(),
                link,
                role: i["role"]
                    .as_str()
                    .and_then(MemberRole::from_name)
                    .unwrap_or(MemberRole::Reader),
                expires_ms,
                max_uses: i["max_uses"].as_u64().unwrap_or(1) as u32,
                uses: i["uses"].as_u64().unwrap_or(0) as u32,
                confirm: i["confirm"].as_bool().unwrap_or(true),
            });
        }
        engine.cache.set_i64(INVITES_UNTIL_KEY, until)?;
        Ok(out)
    }

    /// Closes an invite; requests through it that wait are dropped.
    pub fn revoke_invite(&self, id: &str) -> Result<()> {
        let engine = self.collab_ready()?;
        let cfg = engine.config();
        if !engine.has_server() {
            self.set_setting(&format!("{INVITE_SETTING}{id}"), "")?;
            self.notify(ChangeKind::Members, None);
            return Ok(());
        }
        block(async {
            let token = engine.api.device_token(&cfg.device()).await?;
            engine
                .api
                .json(
                    Method::DELETE,
                    &format!(
                        "/v1/spaces/{}/invites/{id}",
                        b64_encode(&cfg.shared.space_id)
                    ),
                    Some(&token),
                    None,
                )
                .await
        })?;
        self.set_setting(&format!("{INVITE_SETTING}{id}"), "")?;
        self.notify(ChangeKind::Members, None);
        Ok(())
    }

    /// Join requests waiting for this person's yes.
    pub fn join_requests(&self) -> Vec<JoinRequest> {
        let Some(engine) = self.sync_engine() else {
            return Vec::new();
        };
        engine
            .collab
            .requests
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .map(|p| JoinRequest {
                id: p.answer_id(),
                name: p.name.clone(),
                platform: p.platform.clone(),
                role: p.role,
                confirm_code: p.confirm_code.clone(),
                created_ms: p.created_ms,
            })
            .collect()
    }

    /// Looks for join requests now instead of within 10 seconds.
    pub fn check_join_requests(&self) -> Result<()> {
        let engine = self.collab_ready()?;
        if !engine.has_server() {
            // Requests over the LAN show as they arrive.
            return Ok(());
        }
        block(async {
            refresh_members(&engine).await?;
            poll_requests(&engine).await
        })
    }

    /// Lets the person of join request `id` in, or not. When that request
    /// is gone, or anything of it changed since it was read, this changes
    /// nothing and returns an error. Blocks on the network.
    pub fn answer_join_request(&self, id: &str, accept: bool) -> Result<()> {
        let engine = self.collab_ready()?;
        let pending = engine
            .collab
            .requests
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .find(|p| p.answer_id() == id)
            .cloned()
            .ok_or_else(|| Error::InvalidArgument("that request is no longer waiting".into()))?;
        if !engine.has_server() {
            return answer_on_lan(&engine, &pending, accept);
        }
        block(async {
            if accept {
                accept_pending(&engine, &pending).await
            } else {
                let token = engine.api.device_token(&engine.config().device()).await?;
                send_answer(
                    &engine,
                    &token,
                    &pending,
                    &AnswerWire {
                        v: 1,
                        ..Default::default()
                    },
                )
                .await?;
                remove_pending(&engine, &pending.request_id);
                Ok(())
            }
        })
    }

    /// Changes someone's role (owners and admins).
    pub fn set_member_role(&self, person_id: &str, role: MemberRole) -> Result<()> {
        let engine = self.collab_ready()?;
        let person = person_arg(person_id)?;
        if !engine.has_server() {
            let identity = engine.config().shared.identity();
            return lan_update(&engine, |m| {
                m.append(
                    &identity,
                    MemberAction::SetRole,
                    &person,
                    role.to_pb(),
                    now_ms(),
                )
            });
        }
        block(async {
            let _guard = engine.collab.writing.lock().await;
            append_membership(&engine, MemberAction::SetRole, &person, role.to_pb()).await
        })
    }

    /// Removes someone and gives the others a new library key, so the
    /// removed person can't read new changes (SYN-24, SYN-25).
    pub fn remove_member(&self, person_id: &str) -> Result<()> {
        let engine = self.collab_ready()?;
        let person = person_arg(person_id)?;
        if person == engine.config().shared.person_id() {
            return Err(Error::InvalidArgument(
                "you can't remove yourself; another admin can".into(),
            ));
        }
        if !engine.has_server() {
            return remove_on_lan(&engine, &person);
        }
        block(async {
            let _guard = engine.collab.writing.lock().await;
            append_membership(&engine, MemberAction::Remove, &person, Role::Unspecified).await?;
            rotate_key(&engine).await
        })
    }

    /// Shares a folder or a note: makes a new library from it in
    /// `target_dir` (empty or new), syncing on the same server, moves the
    /// item to this library's trash and puts a mount of the shared copy in
    /// its place (`docs/collaboration.md` 2).
    /// `person_name` is the name others see. Blocks on the network.
    pub fn share_item(
        &self,
        path: &str,
        target_dir: &Path,
        person_name: &str,
    ) -> Result<Arc<Library>> {
        let engine = self.collab_ready()?;
        let rel = crate::paths::normalize(path)?;
        if rel.is_empty() {
            return Err(Error::InvalidArgument(
                "to share the whole library, make an invite".into(),
            ));
        }
        let item = self.item(&rel)?;
        self.check_shareable(&rel)?;
        if item.kind == crate::tree::ItemKind::Notebook {
            let book = self.notebook_at(&rel)?;
            book.lock().unwrap_or_else(|e| e.into_inner()).save()?;
        }
        let app_data = self
            .app_data_dir()
            .ok_or_else(|| Error::InvalidArgument("sharing needs the app data folder".into()))?
            .to_owned();
        if target_dir.exists()
            && std::fs::read_dir(target_dir)
                .map(|mut d| d.next().is_some())
                .unwrap_or(false)
        {
            return Err(Error::InvalidArgument(
                "choose an empty folder for the shared library".into(),
            ));
        }
        // A copy of the item, in a folder named like the item.
        let stage = app_data.join("share-tmp").join(b64_encode(&random::<8>()));
        let top_name = target_dir
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_else(|| "Shared".into());
        let source = self.root().join(&rel);
        let leaf = source
            .file_name()
            .ok_or_else(|| Error::InvalidArgument("that item has no name".into()))?;
        // A folder comes in as itself; a note or notebook in a folder of
        // its own.
        let (top, copied, inside) = if item.kind == crate::tree::ItemKind::Folder {
            let top = stage.join(leaf);
            let copied = copy_item(&source, &top);
            (top, copied, leaf.to_string_lossy().into_owned())
        } else {
            let top = stage.join(&top_name);
            let copied = copy_item(&source, &top.join(leaf));
            let inside = format!("{top_name}/{}", leaf.to_string_lossy());
            (top, copied, inside)
        };
        let shared = copied.and_then(|()| {
            let new = Library::open_shared(
                target_dir,
                OpenOptions {
                    device_id: None,
                    app_data_dir: Some(app_data.clone()),
                    ..Default::default()
                },
            )?;
            new.import_folder(&top, "")?;
            let cfg = engine.config();
            new.enable_sync(&cfg.shared.server_url, &cfg.device_name, &cfg.platform)?;
            Ok(new)
        });
        let _ = std::fs::remove_dir_all(&stage);
        let new = shared?;
        if let Some(new_engine) = new.sync_engine()
            && new_engine.has_server()
        {
            runtime().block_on(new_engine.wait_live(Duration::from_secs(30)));
        }
        new.set_display_name(person_name)?;
        self.trash_item(&rel)?;
        // The shared copy takes the original's place in this library.
        let name = item.name.clone();
        self.add_mount(&item.parent, &new, &inside, Some(&name))?;
        Ok(new)
    }

    pub(crate) fn presence(&self, f: impl FnOnce(&mut presence::Local)) {
        if let Some(engine) = self.sync_engine() {
            f(&mut engine
                .collab
                .local
                .lock()
                .unwrap_or_else(|e| e.into_inner()));
            engine.collab.wake.notify_one();
            engine.collab.lan_wake.notify_one();
        }
    }

    /// The note or notebook (and page) open on screen; `None` when none is.
    pub fn presence_view(&self, item: Option<&str>, page: Option<&str>) {
        let item = item.and_then(|p| crate::paths::normalize(p).ok());
        // Going somewhere else than the person followed ends following.
        if let Some(target) = self.follow_target()
            && !super::follow::stays_with(&target, item.as_deref(), page)
        {
            self.unfollow();
        }
        self.presence(|l| l.view(item, page.map(str::to_owned)));
    }

    /// The part of the notebook page on screen, in page coordinates, so
    /// people who follow see the same part.
    pub fn presence_viewport(&self, viewport: Option<super::presence::PageRect>) {
        self.presence(|l| l.viewport(viewport));
    }

    /// The first visible place of the Markdown note on screen (UTF-16).
    pub fn presence_scroll(&self, top: Option<u32>) {
        self.presence(|l| l.scroll(top));
    }

    /// The Markdown cursor and selection in UTF-16 units, or `None`.
    pub fn presence_cursor(&self, cursor: Option<CursorRange>) {
        self.presence(|l| l.cursor(cursor));
    }

    /// Where the pen or finger is on the page, and the tool.
    pub fn presence_pointer(&self, point: Option<PagePoint>, tool: Option<&str>) {
        self.presence(|l| l.pointer(point, tool.map(str::to_owned)));
    }

    /// A stroke starts (ARGB color, width in page units).
    pub fn presence_stroke_begin(&self, color: u32, width: f32) {
        // Writing oneself ends following.
        self.unfollow();
        self.presence(|l| l.stroke_begin(color, width));
    }

    /// More points of the stroke: x, y, pressure, ... in page coordinates.
    /// Every sample may be passed; the core sends them in batches.
    pub fn presence_stroke_points(&self, points: &[f32]) {
        self.presence(|l| l.stroke_points(points));
    }

    pub fn presence_stroke_end(&self) {
        self.presence(|l| l.stroke_end());
    }

    /// Nothing is open any more (the app went to the background or closed
    /// the library).
    pub fn presence_leave(&self) {
        self.presence(|l| l.leave());
    }

    /// "Show my presence" (SYN-26). Off sends a goodbye and then nothing.
    pub fn set_presence_visible(&self, visible: bool) {
        self.presence(|l| {
            l.hidden = !visible;
            l.leave();
        });
    }

    /// The other people here right now, with what they have open.
    pub fn peers(&self) -> Vec<Peer> {
        let Some(engine) = self.sync_engine() else {
            return Vec::new();
        };
        let me = engine.config().shared.person_id();
        engine
            .collab
            .remote
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .peers(&me, |p| self.person_look(p))
    }
}

impl Library {
    /// An invite of a library without a server: the secret goes into the
    /// synced settings, the link names this device's addresses, and this
    /// device answers whoever opens it on the same network. An admin always
    /// confirms (`docs/collaboration.md` 3.3).
    fn create_lan_invite(
        &self,
        engine: &Engine,
        role: MemberRole,
        valid_hours: u32,
        max_uses: u32,
    ) -> Result<Invite> {
        let cfg = engine.config();
        let identity = cfg.shared.identity();
        lan_update(engine, |m| {
            m.found(&identity);
            Ok(())
        })?;
        if !my_role(engine).is_some_and(MemberRole::can_manage) {
            return Err(Error::InvalidArgument(
                "only owners and admins invite people".into(),
            ));
        }
        let secret: [u8; 32] = random();
        let link = lan_invite_link(engine, &secret)?;
        let invite_id = invite_id_of(&secret);
        let expires_ms = now_ms() + i64::from(valid_hours.clamp(1, 2160)) * 3_600_000;
        let max_uses = max_uses.clamp(1, 1000);
        self.set_setting(
            &format!("{INVITE_SETTING}{}", b64_encode(&invite_id)),
            &serde_json::to_string(&InviteSecret {
                k: b64_encode(&secret),
                role: role.as_str().to_owned(),
                exp: expires_ms,
                lan: true,
                max: max_uses,
                used: 0,
            })
            .unwrap_or_default(),
        )?;
        let until = engine.cache.get_i64(INVITES_UNTIL_KEY).unwrap_or(0);
        engine
            .cache
            .set_i64(INVITES_UNTIL_KEY, until.max(expires_ms))?;
        let me = cfg.shared.person_id();
        if self
            .setting(&format!("{PERSON_SETTING}{}", b64_encode(&me)))
            .ok()
            .flatten()
            .is_none()
        {
            let _ = self.set_display_name(&cfg.device_name);
        }
        self.notify(ChangeKind::Members, None);
        Ok(Invite {
            id: b64_encode(&invite_id),
            link,
            role,
            expires_ms,
            max_uses,
            uses: 0,
            confirm: true,
        })
    }

    /// The open LAN invites, from the synced settings; the links name this
    /// device's addresses as they are now.
    fn lan_invites(&self, engine: &Engine) -> Result<Vec<Invite>> {
        let mut out = Vec::new();
        let mut until = 0;
        for (key, value) in self.settings()?.values_with_prefix(INVITE_SETTING) {
            let Ok(stored) = serde_json::from_str::<InviteSecret>(&value) else {
                continue;
            };
            if !stored.open_on_lan() {
                continue;
            }
            let link = stored
                .secret()
                .and_then(|k| lan_invite_link(engine, &k).ok())
                .unwrap_or_default();
            until = until.max(stored.exp);
            out.push(Invite {
                id: key[INVITE_SETTING.len()..].to_owned(),
                link,
                role: MemberRole::from_name(&stored.role).unwrap_or(MemberRole::Reader),
                expires_ms: stored.exp,
                max_uses: stored.max.max(1),
                uses: stored.used,
                confirm: true,
            });
        }
        out.sort_by_key(|i| i.expires_ms);
        engine.cache.set_i64(INVITES_UNTIL_KEY, until)?;
        Ok(out)
    }
}

/// Gives the user's yes or no to the connection that waits for it, and
/// waits for the outcome.
fn answer_on_lan(engine: &Engine, pending: &Pending, accept: bool) -> Result<()> {
    let request_id = &pending.request_id;
    let waiting = {
        let mut answers = engine
            .collab
            .lan_answers
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        // Another device may have come with the same request id meanwhile.
        match answers.get(request_id) {
            Some((id, _)) if *id != pending.answer_id() => {
                return Err(Error::InvalidArgument(
                    "that request is no longer waiting".into(),
                ));
            }
            _ => answers.remove(request_id).map(|(_, tx)| tx),
        }
    };
    let Some(waiting) = waiting else {
        remove_pending(engine, request_id);
        return Err(Error::Sync(
            "The person who asked is no longer connected.".into(),
        ));
    };
    let (tx, rx) = tokio::sync::oneshot::channel();
    if waiting.send((accept, tx)).is_err() {
        remove_pending(engine, request_id);
        return Err(Error::Sync(
            "The person who asked is no longer connected.".into(),
        ));
    }
    runtime().block_on(async {
        match tokio::time::timeout(Duration::from_secs(30), rx).await {
            Ok(Ok(result)) => result,
            _ => Err(Error::Sync(
                "The person who asked is no longer connected.".into(),
            )),
        }
    })
}

fn person_arg(id: &str) -> Result<Vec<u8>> {
    b64_decode(id)
        .filter(|b| b.len() == 32)
        .ok_or_else(|| Error::InvalidArgument(format!("{id:?} is not a person id")))
}

fn copy_item(from: &Path, to: &Path) -> Result<()> {
    let io = |path: &Path| {
        let path = path.to_owned();
        move |source| Error::Io { path, source }
    };
    if from.is_dir() {
        std::fs::create_dir_all(to).map_err(io(to))?;
        for entry in std::fs::read_dir(from).map_err(io(from))? {
            let entry = entry.map_err(io(from))?;
            copy_item(&entry.path(), &to.join(entry.file_name()))?;
        }
        Ok(())
    } else {
        if let Some(parent) = to.parent() {
            std::fs::create_dir_all(parent).map_err(io(parent))?;
        }
        std::fs::copy(from, to).map_err(io(from))?;
        Ok(())
    }
}

/// Joining someone else's library through an invite link (SYN-25): show
/// [`InviteJoin::confirm_code`], then call [`InviteJoin::wait`] until the
/// other person said yes.
pub struct InviteJoin {
    confirm_code: String,
    library_name: String,
    role: MemberRole,
    state: Mutex<Option<JoinState>>,
    /// A join over the LAN instead (`docs/collaboration.md` 3.3).
    lan: Mutex<Option<LanJoinState>>,
    cancelled: AtomicBool,
}

struct LanJoinState {
    join: super::lan::invite::LanInviteJoin,
    cfg: SyncConfig,
    roster: Roster,
    person_name: String,
    target_dir: String,
    app_data_dir: String,
}

struct JoinState {
    api: Api,
    invite_id: [u8; 16],
    request_id: [u8; 16],
    invite_key: [u8; 32],
    cfg: SyncConfig,
    person_name: String,
    target_dir: String,
    app_data_dir: String,
}

/// Opens an invite link: makes a new person for that library on its
/// server, with this device, and asks to join. Blocks on the network.
pub fn start_invite_join(
    link: &str,
    target_dir: &str,
    app_data_dir: &str,
    person_name: &str,
    device_name: &str,
    platform: &str,
) -> Result<InviteJoin> {
    let parsed = parse_link(link)
        .ok_or_else(|| Error::InvalidArgument("that is not an Inkstead invite link".into()))?;
    super::platform_ok(platform)?;
    let person_name = person_name.trim();
    if person_name.is_empty() {
        return Err(Error::InvalidArgument(
            "say who you are: a name is needed".into(),
        ));
    }
    if parsed.server_url == LAN_SERVER {
        return start_lan_invite_join(
            parsed,
            target_dir,
            app_data_dir,
            person_name,
            device_name,
            platform,
        );
    }
    let api = Api::new(&parsed.server_url)?;
    let invite_id = invite_id_of(&parsed.secret);
    let invite_key = invite_key_of(&parsed.secret);
    let shared = Shared {
        server_url: api.base.clone(),
        identity_seed: random::<32>().to_vec(),
        space_id: Vec::new(),
        library_id: String::new(),
        library_name: parsed.name.clone(),
        keys: Default::default(),
        recovery_secret: random::<28>().to_vec(),
    };
    let cfg = SyncConfig {
        shared,
        device_seed: random::<32>().to_vec(),
        box_seed: random::<32>().to_vec(),
        device_name: device_name.trim().to_owned(),
        platform: platform.to_owned(),
        registered: false,
        invite: None,
        created_ms: now_ms(),
    };
    let request_id: [u8; 16] = random();
    let role = runtime().block_on(async {
        let info = api
            .json(
                Method::GET,
                &format!("/v1/invites/{}", b64_encode(&invite_id)),
                None,
                None,
            )
            .await
            .map_err(|_| {
                Error::Sync("This invite is unknown, expired or used up. Ask for a new one.".into())
            })?;
        let role = info["role"]
            .as_str()
            .and_then(MemberRole::from_name)
            .unwrap_or(MemberRole::Reader);
        let token = register_person(&api, &cfg, Some(&invite_id)).await?;
        let wire = RequestWire {
            v: 1,
            person: b64_encode(&cfg.shared.person_id()),
            device: b64_encode(&cfg.device().public),
            box_pk: b64_encode(&cfg.boxes().public),
            name: person_name.to_owned(),
            platform: platform.to_owned(),
        };
        let sealed = encrypt(
            &invite_key,
            &serde_json::to_vec(&wire).unwrap_or_default(),
            &ad(REQUEST_AD, &invite_id, &request_id),
        )?;
        api.json(
            Method::POST,
            &format!("/v1/invites/{}/requests", b64_encode(&invite_id)),
            Some(&token),
            Some(json!({"request_id": b64_encode(&request_id), "sealed": b64_encode(&sealed)})),
        )
        .await?;
        Ok::<_, Error>(role)
    })?;
    let confirm_code = join_confirm_code(&parsed.secret, &request_id, &cfg.shared.person_id());
    Ok(InviteJoin {
        confirm_code,
        library_name: parsed.name,
        role,
        state: Mutex::new(Some(JoinState {
            api,
            invite_id,
            request_id,
            invite_key,
            cfg,
            person_name: person_name.to_owned(),
            target_dir: target_dir.to_owned(),
            app_data_dir: app_data_dir.to_owned(),
        })),
        lan: Mutex::new(None),
        cancelled: AtomicBool::new(false),
    })
}

/// [`start_invite_join`] for a library without a server: connects to the
/// inviting device and sends the request over the LAN.
fn start_lan_invite_join(
    parsed: ParsedLink,
    target_dir: &str,
    app_data_dir: &str,
    person_name: &str,
    device_name: &str,
    platform: &str,
) -> Result<InviteJoin> {
    let invite_id = invite_id_of(&parsed.secret);
    let shared = Shared {
        server_url: String::new(),
        identity_seed: random::<32>().to_vec(),
        space_id: Vec::new(),
        library_id: String::new(),
        library_name: parsed.name.clone(),
        keys: Default::default(),
        recovery_secret: random::<28>().to_vec(),
    };
    let created_ms = now_ms();
    let cfg = SyncConfig {
        shared,
        device_seed: random::<32>().to_vec(),
        box_seed: random::<32>().to_vec(),
        device_name: device_name.trim().to_owned(),
        platform: platform.to_owned(),
        registered: true,
        invite: None,
        created_ms,
    };
    // This person's device list, signed by the new identity: who the
    // others let connect.
    let identity = cfg.shared.identity();
    let device = cfg.device().public;
    let boxes = cfg.boxes().public;
    let mut roster = Roster::new();
    roster.add_entry(
        &identity,
        inkstead_sync_proto::v1::DeviceAction::Add,
        &device,
        &boxes,
        super::engine::seal_meta(
            &super::crypto::person_meta_key(&cfg.shared.identity_seed()),
            &cfg.device_name,
            platform,
        )?,
        created_ms,
    );
    let request_id: [u8; 16] = random();
    let request = json!({
        "v": 1,
        "request": b64_encode(&request_id),
        "person": b64_encode(&identity.public),
        "device": b64_encode(&device),
        "box": b64_encode(&boxes),
        "name": person_name,
        "platform": platform,
        "roster": roster,
    });
    let (join, first) = runtime().block_on(super::lan::invite::start(
        &parsed.addresses,
        &invite_id,
        &parsed.secret,
        &request,
    ))?;
    let library_name = first["name"]
        .as_str()
        .filter(|n| !n.trim().is_empty())
        .map(str::to_owned)
        .unwrap_or(parsed.name);
    Ok(InviteJoin {
        confirm_code: join_confirm_code(&parsed.secret, &request_id, &identity.public),
        library_name,
        role: first["role"]
            .as_str()
            .and_then(MemberRole::from_name)
            .unwrap_or(MemberRole::Reader),
        state: Mutex::new(None),
        lan: Mutex::new(Some(LanJoinState {
            join,
            cfg,
            roster,
            person_name: person_name.to_owned(),
            target_dir: target_dir.to_owned(),
            app_data_dir: app_data_dir.to_owned(),
        })),
        cancelled: AtomicBool::new(false),
    })
}

impl InviteJoin {
    /// The 6 digits the inviting person sees too.
    pub fn confirm_code(&self) -> String {
        self.confirm_code.clone()
    }

    /// The library's name as the link gave it.
    pub fn library_name(&self) -> String {
        self.library_name.clone()
    }

    pub fn role(&self) -> MemberRole {
        self.role
    }

    /// Waits up to `timeout_ms` for the answer. `Ok(None)`: still waiting,
    /// call again. `Ok(Some)`: the library, opened in `target_dir` and
    /// syncing. An error when the request was declined or cancelled.
    /// Blocks: call it off the main thread.
    pub fn wait(&self, timeout_ms: u64) -> Result<Option<Arc<Library>>> {
        let deadline = Instant::now() + Duration::from_millis(timeout_ms);
        if self.lan.lock().unwrap_or_else(|e| e.into_inner()).is_some() {
            return self.wait_lan(deadline);
        }
        loop {
            if self.cancelled.load(Ordering::SeqCst) {
                return Err(Error::Sync("Joining was cancelled.".into()));
            }
            let answer = {
                let guard = self.state.lock().unwrap_or_else(|e| e.into_inner());
                let state = guard
                    .as_ref()
                    .ok_or_else(|| Error::InvalidArgument("this join is finished".into()))?;
                runtime().block_on(fetch_answer(state))?
            };
            match answer {
                Some(answer) if answer.accept => return self.finish(answer).map(Some),
                Some(_) => {
                    self.state.lock().unwrap_or_else(|e| e.into_inner()).take();
                    return Err(Error::Sync("The invite was declined.".into()));
                }
                None => {}
            }
            let left = deadline.saturating_duration_since(Instant::now());
            if left.is_zero() {
                return Ok(None);
            }
            std::thread::sleep(left.min(Duration::from_millis(1000)));
        }
    }

    fn finish(&self, answer: AnswerWire) -> Result<Arc<Library>> {
        let state = self
            .state
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take()
            .ok_or_else(|| Error::InvalidArgument("this join is finished".into()))?;
        let mut cfg = state.cfg.clone();
        cfg.shared.space_id = b64_decode(&answer.space)
            .filter(|s| s.len() == 16)
            .ok_or_else(|| Error::Sync("the answer names no library".into()))?;
        if !crate::ids::is_library_id(&answer.library) {
            return Err(Error::Sync("the answer names no library".into()));
        }
        cfg.shared.library_id = answer.library.clone();
        if !answer.name.trim().is_empty() {
            cfg.shared.library_name = answer.name.clone();
        }
        let opener = BoxKey::from_seed(&cfg.box_seed.as_slice().try_into().unwrap_or([0; 32]));
        runtime().block_on(async {
            let token = state.api.device_token(&cfg.device()).await?;
            let boxes = state
                .api
                .keyboxes(&token, &cfg.shared.space_id, &cfg.device().public)
                .await?;
            for (epoch, sealed) in boxes {
                if let Ok(key) = opener.open(&sealed)
                    && let Ok(key) = <[u8; 32]>::try_from(key.as_slice())
                {
                    cfg.shared.set_key(epoch, &key);
                }
            }
            if cfg.shared.keys.is_empty() {
                return Err(Error::Sync(
                    "no library key was left for this device".into(),
                ));
            }
            upload_recovery(&state.api, &token, &cfg.shared).await
        })?;
        cfg.registered = true;
        let lib = finish_join(&state.target_dir, &state.app_data_dir, cfg)?;
        if lib.my_role().is_none_or(MemberRole::can_write) {
            let _ = lib.set_display_name(&state.person_name);
        }
        Ok(lib)
    }

    /// Gives up; a `wait` that runs ends soon after.
    pub fn cancel(&self) {
        self.cancelled.store(true, Ordering::SeqCst);
        // Over the LAN, closing the connection tells the inviting device.
        if let Ok(mut lan) = self.lan.try_lock() {
            lan.take();
        }
    }

    fn wait_lan(&self, deadline: Instant) -> Result<Option<Arc<Library>>> {
        loop {
            let answer = {
                let mut guard = self.lan.lock().unwrap_or_else(|e| e.into_inner());
                if self.cancelled.load(Ordering::SeqCst) {
                    guard.take();
                    return Err(Error::Sync("Joining was cancelled.".into()));
                }
                let state = guard
                    .as_mut()
                    .ok_or_else(|| Error::InvalidArgument("this join is finished".into()))?;
                let left = deadline.saturating_duration_since(Instant::now());
                let slice = left.min(Duration::from_millis(500));
                match runtime()
                    .block_on(async { tokio::time::timeout(slice, state.join.next()).await })
                {
                    Ok(Ok(answer)) => Some(answer),
                    Ok(Err(e)) => {
                        guard.take();
                        return Err(e);
                    }
                    Err(_) => None,
                }
            };
            if let Some(answer) = answer {
                let state = self
                    .lan
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .take()
                    .ok_or_else(|| Error::InvalidArgument("this join is finished".into()))?;
                if answer["accept"].as_bool() != Some(true) {
                    return Err(Error::Sync("The invite was declined.".into()));
                }
                return finish_lan_join(state, &answer).map(Some);
            }
            if Instant::now() >= deadline {
                return Ok(None);
            }
        }
    }
}

/// Takes the keys and the members from a yes over the LAN and opens the
/// library, which then syncs with the inviting device directly.
fn finish_lan_join(state: LanJoinState, answer: &Value) -> Result<Arc<Library>> {
    let bad = || Error::Sync("the answer can't be read".into());
    let mut cfg = state.cfg;
    cfg.shared.space_id = answer["space"]
        .as_str()
        .and_then(b64_decode)
        .filter(|s| s.len() == 16)
        .ok_or_else(bad)?;
    cfg.shared.library_id = answer["library"]
        .as_str()
        .filter(|l| crate::ids::is_library_id(l))
        .ok_or_else(bad)?
        .to_owned();
    if let Some(name) = answer["name"].as_str().filter(|n| !n.trim().is_empty()) {
        cfg.shared.library_name = name.to_owned();
    }
    let opener = cfg.boxes();
    for k in answer["keys"].as_array().into_iter().flatten() {
        let (Some(epoch), Some(sealed)) = (
            k["epoch"].as_u64().and_then(|e| u32::try_from(e).ok()),
            k["sealed"].as_str().and_then(b64_decode),
        ) else {
            continue;
        };
        if let Ok(key) = opener.open(&sealed)
            && let Ok(key) = <[u8; 32]>::try_from(key.as_slice())
        {
            cfg.shared.set_key(epoch, &key);
        }
    }
    if cfg.shared.keys.is_empty() {
        return Err(Error::Sync(
            "no library key was left for this device".into(),
        ));
    }
    let mut members: LanMembers =
        serde_json::from_value(answer["members"].clone()).map_err(|_| bad())?;
    let me = cfg.shared.person_id();
    if !members.replay()?.roles.contains_key(&me) {
        return Err(Error::Sync(
            "The answer does not list you as a member.".into(),
        ));
    }
    members.set_own_roster(&me, &state.roster);
    write_lan_join_data(
        &state.app_data_dir,
        &state.target_dir,
        &cfg.shared.library_id,
        &[
            // The inviting device is tried first, before discovery finds it.
            (
                super::lan::HINTS_KEY,
                json!([state.join.address]).to_string().into_bytes(),
            ),
            (memberlog::STORE_KEY, members.to_bytes()),
            (super::mesh::ROSTER_KEY, state.roster.to_bytes()),
        ],
    )?;
    let lib = finish_join(&state.target_dir, &state.app_data_dir, cfg)?;
    if lib.my_role().is_none_or(MemberRole::can_write) {
        let _ = lib.set_display_name(&state.person_name);
    }
    Ok(lib)
}

/// Writes what a LAN join brings (the inviting device's address, the members, this device's roster)
/// into the app data of the joined library, claimed for `target_dir` first: an id another library
/// folder here already has is refused before anything of its data is written (#543).
fn write_lan_join_data(
    app_data_dir: &str,
    target_dir: &str,
    library_id: &str,
    entries: &[(&str, Vec<u8>)],
) -> Result<()> {
    let data_dir = crate::library::claim_library_data(
        Path::new(app_data_dir),
        library_id,
        Path::new(target_dir),
    )?;
    let store = super::store::Store::open(&data_dir)?;
    for (key, value) in entries {
        store.set(key, value)?;
    }
    Ok(())
}

async fn fetch_answer(state: &JoinState) -> Result<Option<AnswerWire>> {
    let token = state.api.device_token(&state.cfg.device()).await?;
    let v = state
        .api
        .json(
            Method::GET,
            &format!(
                "/v1/invites/{}/requests/{}",
                b64_encode(&state.invite_id),
                b64_encode(&state.request_id)
            ),
            Some(&token),
            None,
        )
        .await?;
    match v["state"].as_str() {
        Some("waiting") | None => Ok(None),
        Some(_) => {
            let sealed = v["sealed"]
                .as_str()
                .and_then(b64_decode)
                .ok_or_else(|| Error::Sync("the answer can't be read".into()))?;
            let plain = decrypt(
                &state.invite_key,
                &sealed,
                &ad(ANSWER_AD, &state.invite_id, &state.request_id),
            )?;
            let answer: AnswerWire = serde_json::from_slice(&plain)
                .map_err(|_| Error::Sync("the answer can't be read".into()))?;
            Ok(Some(answer))
        }
    }
}

/// Opens an awareness message from `device`: presence of another person
/// goes into the peers. True when the peers changed.
pub(crate) fn receive_presence(engine: &Engine, device: &[u8], plain: &[u8]) -> bool {
    let Some(wire) = presence::decode(plain) else {
        return false;
    };
    let cfg = engine.config();
    let person = match engine.collab.person_of(device) {
        Some(p) => p,
        None if engine.mesh.active_members(engine).contains_key(device) => cfg.shared.person_id(),
        None => {
            // Someone new: the members are read again, and their next
            // message shows.
            engine.collab.mark_stale();
            return false;
        }
    };
    if b64_decode(&wire.p).as_deref() != Some(person.as_slice()) {
        return false;
    }
    engine
        .collab
        .remote
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .apply(device, person, wire)
}

/// The next presence plaintext of this device, or `None` when there is
/// nothing to say.
pub(crate) fn next_presence(engine: &Engine) -> Option<Vec<u8>> {
    let lib = engine.lib_arc()?;
    let person = b64_encode(&engine.config().shared.person_id());
    let mut local = engine
        .collab
        .local
        .lock()
        .unwrap_or_else(|e| e.into_inner());
    if local.idle() {
        return None;
    }
    let private = local
        .item()
        .is_some_and(|item| lib.presence_is_private(item));
    let plain = presence::encode(&local.next(&person, private));
    // The same message goes to the LAN peers; nobody listening is fine.
    let _ = engine.collab.lan_out.send(plain.clone());
    Some(plain)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The server names the role, and the joining device picks the request
    /// id: an answer for what the person saw is for nothing else.
    #[test]
    fn a_join_request_that_changed_has_another_id() {
        let shown = Pending {
            request_id: vec![1; 16],
            invite_id: vec![2; 16],
            person: vec![3; 32],
            device: vec![4; 32],
            box_pk: vec![5; 32],
            name: "Sara".into(),
            platform: "android".into(),
            role: MemberRole::Reader,
            confirm_code: "123456".into(),
            created_ms: 1,
            invite_key: [6; 32],
        };
        let changed = |change: fn(&mut Pending)| {
            let mut other = shown.clone();
            change(&mut other);
            other.answer_id() != shown.answer_id()
        };
        assert!(changed(|p| p.request_id = vec![9; 16]));
        assert!(changed(|p| p.invite_id = vec![9; 16]));
        assert!(changed(|p| p.person = vec![9; 32]));
        assert!(changed(|p| p.device = vec![9; 32]));
        assert!(changed(|p| p.box_pk = vec![9; 32]));
        assert!(changed(|p| p.name = "Noor".into()));
        assert!(changed(|p| p.platform = "ios".into()));
        assert!(changed(|p| p.role = MemberRole::Admin));
        assert!(changed(|p| p.confirm_code = "654321".into()));
        // Read again without a change, it is the same request.
        assert!(!changed(|p| p.created_ms = 2));
    }

    /// A LAN invite for a library id this device already has in another folder writes nothing into
    /// that library's data: the members, roster and hints stay its own (#543).
    #[test]
    fn a_lan_join_into_an_id_in_use_here_writes_nothing_there() {
        let dir = tempfile::tempdir().unwrap();
        let app_data = dir.path().join("app");
        let mine = crate::Library::open_with(
            dir.path().join("Mine"),
            crate::OpenOptions {
                app_data_dir: Some(app_data.clone()),
                ..Default::default()
            },
        )
        .unwrap();
        let id = mine.id().to_owned();
        drop(mine);
        let joined = write_lan_join_data(
            app_data.to_str().unwrap(),
            dir.path().join("Joined").to_str().unwrap(),
            &id,
            &[(memberlog::STORE_KEY, b"theirs".to_vec())],
        );
        assert!(joined.is_err(), "the join is refused");
        let data = crate::ids::library_data_dir(&app_data, &id).unwrap();
        let store = crate::sync::store::Store::open(&data).unwrap();
        assert_eq!(
            store.get(memberlog::STORE_KEY),
            None,
            "Mine's members are untouched"
        );
    }

    #[test]
    fn links_round_trip() {
        let secret = [7u8; 32];
        let link = invite_link("https://sync.example.com", &secret, "Biology & more");
        let parsed = parse_link(&link).unwrap();
        assert_eq!(parsed.server_url, "https://sync.example.com");
        assert_eq!(parsed.secret, secret);
        assert_eq!(parsed.name, "Biology & more");
        let hosted = format!(
            "https://inkstead.app/i/#{}",
            link.split_once('?').unwrap().1
        );
        assert_eq!(parse_link(&hosted).unwrap().secret, secret);
        assert!(parse_link("inkstead://pair?v=1").is_none());
        assert!(parse_invite_link("https://example.com/").is_none());
    }

    #[test]
    fn confirm_codes_depend_on_the_request() {
        let a = join_confirm_code(&[1; 32], &[2; 16], &[3; 32]);
        let b = join_confirm_code(&[1; 32], &[4; 16], &[3; 32]);
        assert_eq!(a.len(), 6);
        assert_ne!(a, b);
    }
}
