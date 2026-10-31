// SPDX-License-Identifier: AGPL-3.0-or-later

//! A fake client for the integration tests: keys, HTTP calls and a sync
//! WebSocket, written against docs/sync-protocol.md.

#![allow(dead_code)]

use std::time::Duration;

use base64::Engine as _;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use ed25519_dalek::{Signer as _, SigningKey};
use futures_util::{SinkExt as _, StreamExt as _};
use inkstead_sync::Server;
use inkstead_sync::config::{Config, Registration};
use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::signing::{
    auth_signing_bytes, device_entry_signing_bytes, envelope_signing_bytes,
    membership_entry_signing_bytes,
};
use inkstead_sync_proto::v1::{self as pb, ClientMsg, ServerMsg, client_msg, server_msg};
use serde_json::{Value, json};
use tokio::net::TcpStream;
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::{MaybeTlsStream, WebSocketStream};

pub fn b64(bytes: &[u8]) -> String {
    URL_SAFE_NO_PAD.encode(bytes)
}

pub fn unb64(text: &str) -> Vec<u8> {
    URL_SAFE_NO_PAD.decode(text).expect("base64url")
}

pub fn random<const N: usize>() -> [u8; N] {
    let mut buf = [0u8; N];
    getrandom::fill(&mut buf).unwrap();
    buf
}

pub struct TestServer {
    pub server: Option<Server>,
    pub dir: tempfile::TempDir,
    pub url: String,
}

pub fn config(dir: &std::path::Path, registration: Registration) -> Config {
    Config {
        data_dir: dir.to_path_buf(),
        registration,
        admin_token: Some("admin-secret".into()),
        maintenance_interval_secs: 3600,
        ..Config::default()
    }
}

impl TestServer {
    pub async fn start() -> TestServer {
        let dir = tempfile::tempdir().unwrap();
        TestServer::start_with(config(dir.path(), Registration::Open), dir).await
    }

    pub async fn start_with(cfg: Config, dir: tempfile::TempDir) -> TestServer {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let server = Server::start(cfg, listener).await.unwrap();
        let url = format!("http://{}", server.addr);
        TestServer {
            server: Some(server),
            dir,
            url,
        }
    }

    pub fn state(&self) -> &inkstead_sync::state::AppState {
        &self.server.as_ref().unwrap().state
    }

    /// Stops and starts the server on the same data folder.
    pub async fn restart(&mut self) {
        let server = self.server.take().unwrap();
        let cfg = server.state.cfg.clone();
        server.stop().await;
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let server = Server::start(cfg, listener).await.unwrap();
        self.url = format!("http://{}", server.addr);
        self.server = Some(server);
    }

    pub fn http(&self) -> Http {
        Http {
            base: format!("{}/v1", self.url),
            client: reqwest::Client::new(),
        }
    }

    pub fn ws_url(&self) -> String {
        format!("{}/v1/sync", self.url.replace("http://", "ws://"))
    }
}

#[derive(Clone)]
pub struct Http {
    pub base: String,
    pub client: reqwest::Client,
}

impl Http {
    pub async fn post(&self, path: &str, token: Option<&str>, body: Value) -> (u16, Value) {
        let mut req = self.client.post(format!("{}{path}", self.base)).json(&body);
        if let Some(t) = token {
            req = req.bearer_auth(t);
        }
        let res = req.send().await.unwrap();
        let status = res.status().as_u16();
        (status, res.json().await.unwrap_or(Value::Null))
    }

    pub async fn put(&self, path: &str, token: Option<&str>, body: Value) -> (u16, Value) {
        let mut req = self.client.put(format!("{}{path}", self.base)).json(&body);
        if let Some(t) = token {
            req = req.bearer_auth(t);
        }
        let res = req.send().await.unwrap();
        let status = res.status().as_u16();
        (status, res.json().await.unwrap_or(Value::Null))
    }

    pub async fn get(&self, path: &str, token: Option<&str>) -> (u16, Value) {
        let mut req = self.client.get(format!("{}{path}", self.base));
        if let Some(t) = token {
            req = req.bearer_auth(t);
        }
        let res = req.send().await.unwrap();
        let status = res.status().as_u16();
        (status, res.json().await.unwrap_or(Value::Null))
    }
}

/// A person: an identity key and its device list.
pub struct Person {
    pub identity: SigningKey,
    pub entries: Vec<Vec<u8>>,
}

pub struct Device {
    pub key: SigningKey,
    pub box_pk: [u8; 32],
    pub token: String,
    pub next_msg: u64,
}

impl Device {
    pub fn new() -> Device {
        Device {
            key: SigningKey::from_bytes(&random::<32>()),
            box_pk: random(),
            token: String::new(),
            next_msg: 1,
        }
    }

    pub fn pk(&self) -> Vec<u8> {
        self.key.verifying_key().to_bytes().to_vec()
    }
}

impl Person {
    pub fn new() -> Person {
        Person {
            identity: SigningKey::from_bytes(&random::<32>()),
            entries: Vec::new(),
        }
    }

    pub fn id(&self) -> Vec<u8> {
        self.identity.verifying_key().to_bytes().to_vec()
    }

    /// The next device list entry, signed.
    pub fn device_entry(&mut self, action: pb::DeviceAction, device: &Device) -> Value {
        let prev_hash = self
            .entries
            .last()
            .map(|e| blake3::hash(e).as_bytes().to_vec())
            .unwrap_or_default();
        let entry = pb::DeviceListEntry {
            idx: self.entries.len() as u64,
            prev_hash,
            action: action as i32,
            device_pk: device.pk(),
            box_pk: if action == pb::DeviceAction::Add {
                device.box_pk.to_vec()
            } else {
                vec![]
            },
            at_ms: 1,
            sealed_meta: b"opaque".to_vec(),
        }
        .encode_to_vec();
        let sig = self
            .identity
            .sign(&device_entry_signing_bytes(&entry))
            .to_bytes();
        self.entries.push(entry.clone());
        json!({"entry": b64(&entry), "sig": b64(&sig)})
    }

    pub fn membership_entry(
        &self,
        existing: &[Vec<u8>],
        action: pb::MemberAction,
        person: &[u8],
        role: pb::Role,
    ) -> (Vec<u8>, Value) {
        let entry = pb::MembershipEntry {
            idx: existing.len() as u64,
            prev_hash: existing
                .last()
                .map(|e| blake3::hash(e).as_bytes().to_vec())
                .unwrap_or_default(),
            action: action as i32,
            person_id: person.to_vec(),
            role: role as i32,
            at_ms: 1,
            signer: self.id(),
        }
        .encode_to_vec();
        let sig = self
            .identity
            .sign(&membership_entry_signing_bytes(&entry))
            .to_bytes();
        (
            entry.clone(),
            json!({"entry": b64(&entry), "sig": b64(&sig)}),
        )
    }
}

pub async fn challenge(http: &Http, pk: &[u8]) -> Vec<u8> {
    let (status, body) = http
        .post("/auth/challenge", None, json!({"public_key": b64(pk)}))
        .await;
    assert_eq!(status, 200, "{body}");
    unb64(body["challenge"].as_str().unwrap())
}

/// Registers a person with its first device and returns the device token.
pub async fn register(
    http: &Http,
    person: &mut Person,
    device: &mut Device,
    invite: Option<&str>,
) -> (u16, Value) {
    register_with(http, person, device, invite, None).await
}

/// [`register`] with a space invite id instead of, or besides, a server
/// invite.
pub async fn register_with(
    http: &Http,
    person: &mut Person,
    device: &mut Device,
    invite: Option<&str>,
    space_invite: Option<&[u8]>,
) -> (u16, Value) {
    let entry = person.device_entry(pb::DeviceAction::Add, device);
    let ch = challenge(http, &device.pk()).await;
    let url = "http://test";
    let sig = device
        .key
        .sign(&auth_signing_bytes(&ch, &device.pk(), 5, url))
        .to_bytes();
    let (status, body) = http
        .post(
            "/persons",
            None,
            json!({
                "identity_pk": b64(&person.id()),
                "invite": invite,
                "space_invite": space_invite.map(b64),
                "device_entry": entry,
                "challenge": b64(&ch),
                "time_ms": 5,
                "server_url": url,
                "device_sig": b64(&sig),
            }),
        )
        .await;
    if status == 201 || status == 200 {
        device.token = body["token"].as_str().unwrap().to_string();
    } else {
        person.entries.pop();
    }
    (status, body)
}

/// Gets an HTTP token for a key (device or identity).
pub async fn token(http: &Http, key: &SigningKey) -> (u16, Value) {
    let pk = key.verifying_key().to_bytes().to_vec();
    let ch = challenge(http, &pk).await;
    let sig = key
        .sign(&auth_signing_bytes(&ch, &pk, 5, "http://test"))
        .to_bytes();
    http.post(
        "/auth/token",
        None,
        json!({"public_key": b64(&pk), "challenge": b64(&ch), "time_ms": 5, "server_url": "http://test",
               "signature": b64(&sig)}),
    )
    .await
}

/// Adds a device to the person's list using `by`'s token.
pub async fn add_device(http: &Http, person: &mut Person, by: &Device, device: &mut Device) {
    let entry = person.device_entry(pb::DeviceAction::Add, device);
    let (status, body) = http
        .put(
            &format!("/persons/{}/devices", b64(&person.id())),
            Some(&by.token),
            json!({"entries": [entry]}),
        )
        .await;
    assert_eq!(status, 200, "{body}");
    let (status, body) = token(http, &device.key).await;
    assert_eq!(status, 200, "{body}");
    device.token = body["token"].as_str().unwrap().to_string();
}

/// Creates a space owned by `person` and stores epoch-1 keyboxes for `devices`.
pub async fn create_space(
    http: &Http,
    person: &Person,
    by: &Device,
    devices: &[&Device],
) -> Vec<u8> {
    let space = random::<16>().to_vec();
    let (_, entry) =
        person.membership_entry(&[], pb::MemberAction::Add, &person.id(), pb::Role::Owner);
    let (status, body) = http
        .post(
            "/spaces",
            Some(&by.token),
            json!({"space_id": b64(&space), "kind": "library", "membership": entry}),
        )
        .await;
    assert_eq!(status, 201, "{body}");
    let boxes: Vec<Value> = devices
        .iter()
        .map(|d| json!({"device": b64(&d.pk()), "sealed": b64(&random::<80>())}))
        .collect();
    let (status, body) = http
        .put(
            &format!("/spaces/{}/keyboxes", b64(&space)),
            Some(&by.token),
            json!({"epoch": 1, "keyboxes": boxes}),
        )
        .await;
    assert_eq!(status, 204, "{body}");
    space
}

pub fn envelope(
    device: &mut Device,
    space: &[u8],
    doc: &[u8; 16],
    epoch: u32,
    kind: pb::Kind,
    payload: &[u8],
) -> pb::Envelope {
    let id = device.next_msg;
    device.next_msg += 1;
    envelope_with_id(device, space, doc, epoch, kind, payload, id)
}

pub fn envelope_with_id(
    device: &Device,
    space: &[u8],
    doc: &[u8; 16],
    epoch: u32,
    kind: pb::Kind,
    payload: &[u8],
    client_msg_id: u64,
) -> pb::Envelope {
    let mut env = pb::Envelope {
        seq: 0,
        space_id: space.to_vec(),
        doc_tag: doc.to_vec(),
        sender_device: device.pk(),
        client_msg_id,
        key_epoch: epoch,
        kind: kind as i32,
        nonce: random::<24>().to_vec(),
        ciphertext: payload.to_vec(),
        signature: vec![],
    };
    env.signature = device
        .key
        .sign(&envelope_signing_bytes(&env))
        .to_bytes()
        .to_vec();
    env
}

pub struct Conn {
    pub ws: WebSocketStream<MaybeTlsStream<TcpStream>>,
    pub welcome: Option<pb::Welcome>,
}

impl Conn {
    /// Connects and authenticates. Returns the first non-Welcome message on
    /// failure as `Err`.
    pub async fn connect(
        server: &TestServer,
        device: &Device,
    ) -> Result<Conn, (Option<ServerMsg>, Option<u16>)> {
        let (ws, _) = tokio_tungstenite::connect_async(server.ws_url())
            .await
            .unwrap();
        let mut conn = Conn { ws, welcome: None };
        conn.send(client_msg::M::Hello(pb::Hello {
            protocol_versions: vec![1],
            client: "test/1".into(),
        }))
        .await;
        let challenge = match conn.recv().await {
            Some(ServerMsg {
                m: Some(server_msg::M::Ch(ch)),
            }) => ch,
            other => return Err((other, None)),
        };
        let sig = device
            .key
            .sign(&auth_signing_bytes(
                &challenge.nonce,
                &device.pk(),
                1,
                &server.url,
            ))
            .to_bytes();
        conn.send(client_msg::M::Auth(pb::Auth {
            device_pk: device.pk(),
            time_ms: 1,
            server_url: server.url.clone(),
            signature: sig.to_vec(),
        }))
        .await;
        match conn.recv().await {
            Some(ServerMsg {
                m: Some(server_msg::M::Welcome(w)),
            }) => {
                conn.welcome = Some(w);
                Ok(conn)
            }
            other => {
                let code = conn.close_code().await;
                Err((other, code))
            }
        }
    }

    pub async fn send(&mut self, m: client_msg::M) {
        let bytes = ClientMsg { m: Some(m) }.encode_to_vec();
        self.ws.send(Message::Binary(bytes.into())).await.unwrap();
    }

    /// Next server message, or `None` when the connection closed.
    pub async fn recv(&mut self) -> Option<ServerMsg> {
        loop {
            match tokio::time::timeout(Duration::from_secs(5), self.ws.next()).await {
                Ok(Some(Ok(Message::Binary(b)))) => {
                    return Some(ServerMsg::decode(b.as_ref()).unwrap());
                }
                Ok(Some(Ok(Message::Ping(_) | Message::Pong(_)))) => continue,
                Ok(Some(Ok(Message::Close(_)))) | Ok(None) | Ok(Some(Err(_))) => return None,
                Ok(Some(Ok(other))) => panic!("unexpected frame {other:?}"),
                Err(_) => panic!("timed out waiting for a server message"),
            }
        }
    }

    /// Waits for a message that `pick` accepts, skipping others.
    pub async fn wait_for<T>(&mut self, mut pick: impl FnMut(&server_msg::M) -> Option<T>) -> T {
        loop {
            let msg = self.recv().await.expect("connection closed while waiting");
            if let Some(m) = &msg.m
                && let Some(value) = pick(m)
            {
                return value;
            }
        }
    }

    /// Asserts no message arrives within `ms`.
    pub async fn expect_silence(&mut self, ms: u64) {
        if let Ok(Some(Ok(Message::Binary(b)))) =
            tokio::time::timeout(Duration::from_millis(ms), self.ws.next()).await
        {
            panic!(
                "unexpected message {:?}",
                ServerMsg::decode(b.as_ref()).unwrap()
            );
        }
    }

    /// Reads until the close frame and returns its code.
    pub async fn close_code(&mut self) -> Option<u16> {
        loop {
            match tokio::time::timeout(Duration::from_secs(5), self.ws.next()).await {
                Ok(Some(Ok(Message::Close(frame)))) => return frame.map(|f| u16::from(f.code)),
                Ok(Some(Ok(_))) => continue,
                _ => return None,
            }
        }
    }

    pub async fn subscribe(&mut self, space: &[u8], since: u64) {
        self.send(client_msg::M::Sub(pb::Subscribe {
            space_id: space.to_vec(),
            since_seq: since,
        }))
        .await;
    }

    /// Subscribes and collects the catch-up until `SpaceInfo { live }`.
    pub async fn catch_up(
        &mut self,
        space: &[u8],
        since: u64,
    ) -> (Vec<pb::Envelope>, u64, pb::SpaceInfo) {
        self.subscribe(space, since).await;
        let mut envs = Vec::new();
        let mut through = since;
        loop {
            match self.recv().await.expect("closed during catch-up").m {
                Some(server_msg::M::Entries(e)) if e.space_id == space => {
                    through = e.through_seq;
                    envs.extend(e.entries);
                }
                Some(server_msg::M::Space(info)) if info.space_id == space && info.live => {
                    return (envs, through, info);
                }
                Some(server_msg::M::Err(e)) => panic!("error during catch-up: {e:?}"),
                _ => {}
            }
        }
    }

    pub async fn push(&mut self, env: pb::Envelope) {
        self.send(client_msg::M::Push(pb::Push { env: Some(env) }))
            .await;
    }

    /// Waits for the ack of `client_msg_id` and returns its seq.
    pub async fn ack(&mut self, client_msg_id: u64) -> u64 {
        self.wait_for(|m| match m {
            server_msg::M::Ack(a) if a.client_msg_id == client_msg_id => Some(a.seq),
            server_msg::M::Err(e) if e.client_msg_id == client_msg_id => {
                panic!("push refused: {e:?}")
            }
            _ => None,
        })
        .await
    }

    /// Waits for an error about `client_msg_id`.
    pub async fn error_for(&mut self, client_msg_id: u64) -> pb::ErrorCode {
        self.wait_for(|m| match m {
            server_msg::M::Err(e) if e.client_msg_id == client_msg_id => Some(e.code()),
            server_msg::M::Ack(a) if a.client_msg_id == client_msg_id => {
                panic!("expected an error, got {a:?}")
            }
            _ => None,
        })
        .await
    }

    /// Waits for live entries and returns the envelopes.
    pub async fn entries(&mut self) -> Vec<pb::Envelope> {
        self.wait_for(|m| match m {
            server_msg::M::Entries(e) => Some(e.entries.clone()),
            _ => None,
        })
        .await
    }
}

/// One person with two registered devices and a space with keyboxes for both.
pub struct Setup {
    pub server: TestServer,
    pub http: Http,
    pub person: Person,
    pub a: Device,
    pub b: Device,
    pub space: Vec<u8>,
}

pub async fn setup() -> Setup {
    let server = TestServer::start().await;
    let http = server.http();
    let mut person = Person::new();
    let mut a = Device::new();
    let (status, body) = register(&http, &mut person, &mut a, None).await;
    assert_eq!(status, 201, "{body}");
    let mut b = Device::new();
    add_device(&http, &mut person, &a, &mut b).await;
    let space = create_space(&http, &person, &a, &[&a, &b]).await;
    Setup {
        server,
        http,
        person,
        a,
        b,
        space,
    }
}
