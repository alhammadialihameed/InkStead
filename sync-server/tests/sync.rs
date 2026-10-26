// SPDX-License-Identifier: AGPL-3.0-or-later

//! Two (or more) fake devices syncing through the real server.

mod common;

use std::time::{Duration, Instant};

use common::*;
use inkstead_sync_proto::v1::{self as pb, ErrorCode, Kind, client_msg, server_msg};
use serde_json::json;

const DOC: [u8; 16] = [7; 16];

#[tokio::test]
async fn live_message_reaches_the_other_device_quickly() {
    let mut s = setup().await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    let (_, through, info) = a.catch_up(&s.space, 0).await;
    assert_eq!(
        (through, info.key_epoch, info.role),
        (0, 1, pb::Role::Owner as i32)
    );
    b.catch_up(&s.space, 0).await;

    let mut worst = Duration::ZERO;
    for i in 0..20u8 {
        let env = envelope(&mut s.a, &s.space, &DOC, 1, Kind::Update, &[i; 300]);
        let id = env.client_msg_id;
        let sent = Instant::now();
        a.push(env.clone()).await;
        let got = b.entries().await;
        worst = worst.max(sent.elapsed());
        assert_eq!(got.len(), 1);
        assert_eq!(got[0].seq, u64::from(i) + 1);
        assert_eq!(got[0].ciphertext, env.ciphertext);
        assert_eq!(got[0].signature, env.signature);
        assert_eq!(a.ack(id).await, u64::from(i) + 1);
    }
    assert!(
        worst < Duration::from_millis(500),
        "slowest forward took {worst:?}"
    );
    // The sender doesn't get its own messages back.
    a.expect_silence(200).await;
}

#[tokio::test]
async fn offline_device_resumes_from_last_seq() {
    let mut s = setup().await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    a.catch_up(&s.space, 0).await;
    for i in 0..5u8 {
        let env = envelope(&mut s.a, &s.space, &DOC, 1, Kind::Update, &[i]);
        let id = env.client_msg_id;
        a.push(env).await;
        a.ack(id).await;
    }
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    let (envs, through, info) = b.catch_up(&s.space, 2).await;
    assert_eq!(
        envs.iter().map(|e| e.seq).collect::<Vec<_>>(),
        vec![3, 4, 5]
    );
    assert_eq!((through, info.head_seq), (5, 5));

    // Messages stored while b is subscribed arrive live, after the catch-up.
    let env = envelope(&mut s.a, &s.space, &DOC, 1, Kind::Update, b"six");
    a.push(env).await;
    assert_eq!(b.entries().await[0].seq, 6);
}

#[tokio::test]
async fn resent_message_is_acked_with_its_original_seq() {
    let mut s = setup().await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    let env = envelope(&mut s.a, &s.space, &DOC, 1, Kind::Update, b"once");
    a.push(env.clone()).await;
    assert_eq!(a.ack(env.client_msg_id).await, 1);
    a.push(env.clone()).await;
    assert_eq!(a.ack(env.client_msg_id).await, 1);
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    let (envs, through, _) = b.catch_up(&s.space, 0).await;
    assert_eq!((envs.len(), through), (1, 1));
}

#[tokio::test]
async fn bundles_are_acked_in_order() {
    let mut s = setup().await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    let envs: Vec<_> = (0..50u8)
        .map(|i| envelope(&mut s.a, &s.space, &[i; 16], 1, Kind::Update, &[i; 1000]))
        .collect();
    a.send(client_msg::M::Bundle(pb::PushBundle { envs })).await;
    for id in 1..=50 {
        assert_eq!(a.ack(id).await, id);
    }
}

#[tokio::test]
async fn awareness_is_forwarded_but_never_stored() {
    let s = setup().await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    a.catch_up(&s.space, 0).await;
    b.catch_up(&s.space, 0).await;
    a.send(client_msg::M::Aw(pb::Awareness {
        space_id: s.space.clone(),
        sender_device: vec![],
        data: b"cursor".to_vec(),
    }))
    .await;
    let aw = b
        .wait_for(|m| match m {
            server_msg::M::Aw(aw) => Some(aw.clone()),
            _ => None,
        })
        .await;
    assert_eq!(aw.data, b"cursor");
    assert_eq!(aw.sender_device, s.a.pk());
    drop(b);
    let mut b2 = Conn::connect(&s.server, &s.b).await.unwrap();
    let (envs, _, info) = b2.catch_up(&s.space, 0).await;
    assert!(envs.is_empty());
    assert_eq!(info.head_seq, 0);
}

#[tokio::test]
async fn bad_signature_and_wrong_sender_are_refused() {
    let mut s = setup().await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    let mut env = envelope(&mut s.a, &s.space, &DOC, 1, Kind::Update, b"x");
    env.ciphertext = b"tampered".to_vec();
    a.push(env.clone()).await;
    assert_eq!(
        a.error_for(env.client_msg_id).await,
        ErrorCode::BadSignature
    );
    // A message signed by b but sent on a's connection.
    let env = envelope(&mut s.b, &s.space, &DOC, 1, Kind::Update, b"x");
    a.push(env.clone()).await;
    assert_eq!(a.error_for(env.client_msg_id).await, ErrorCode::BadMessage);
    // Snapshot kind can't be pushed.
    let env = envelope(&mut s.a, &s.space, &DOC, 1, Kind::Snapshot, b"x");
    a.push(env.clone()).await;
    assert_eq!(a.error_for(env.client_msg_id).await, ErrorCode::BadMessage);
}

#[tokio::test]
async fn key_rotation_announces_the_epoch_and_refuses_old_epochs() {
    let mut s = setup().await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    a.catch_up(&s.space, 0).await;
    b.catch_up(&s.space, 0).await;
    let boxes = json!({"epoch": 2, "keyboxes": [
        {"device": b64(&s.a.pk()), "sealed": b64(&[1; 80])},
        {"device": b64(&s.b.pk()), "sealed": b64(&[2; 80])}]});
    let (status, body) = s
        .http
        .put(
            &format!("/spaces/{}/keyboxes", b64(&s.space)),
            Some(&s.a.token),
            boxes,
        )
        .await;
    assert_eq!(status, 204, "{body}");
    let epoch = b
        .wait_for(|m| match m {
            server_msg::M::Space(info) => Some(info.key_epoch),
            _ => None,
        })
        .await;
    assert_eq!(epoch, 2);
    let (status, body) = s
        .http
        .get(
            &format!("/spaces/{}/keyboxes/{}", b64(&s.space), b64(&s.b.pk())),
            Some(&s.b.token),
        )
        .await;
    assert_eq!(status, 200);
    assert_eq!(body["keyboxes"].as_array().unwrap().len(), 2);
    let old = envelope(&mut s.b, &s.space, &DOC, 1, Kind::Update, b"old");
    b.push(old.clone()).await;
    assert_eq!(b.error_for(old.client_msg_id).await, ErrorCode::StaleEpoch);
    let new = envelope(&mut s.b, &s.space, &DOC, 2, Kind::Update, b"new");
    b.push(new.clone()).await;
    assert_eq!(b.ack(new.client_msg_id).await, 1);
}

#[tokio::test]
async fn revoked_device_is_cut_off_at_once() {
    let mut s = setup().await;
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    b.catch_up(&s.space, 0).await;
    let entry = s.person.device_entry(pb::DeviceAction::Remove, &s.b);
    let started = Instant::now();
    let (status, body) = s
        .http
        .put(
            &format!("/persons/{}/devices", b64(&s.person.id())),
            Some(&s.a.token),
            json!({"entries": [entry]}),
        )
        .await;
    assert_eq!(status, 200, "{body}");
    let revoked = b
        .wait_for(|m| match m {
            server_msg::M::Revoked(r) => Some(r.revoked_at_ms),
            _ => None,
        })
        .await;
    assert!(revoked > 0);
    assert_eq!(b.close_code().await, Some(4003));
    assert!(started.elapsed() < Duration::from_secs(2));
    // No new login, no HTTP.
    match Conn::connect(&s.server, &s.b).await {
        Err((
            Some(pb::ServerMsg {
                m: Some(server_msg::M::Revoked(_)),
            }),
            _,
        )) => {}
        Err(other) => panic!("expected Revoked, got {other:?}"),
        Ok(_) => panic!("a revoked device connected"),
    }
    let (status, _) = s
        .http
        .get(&format!("/spaces/{}", b64(&s.space)), Some(&s.b.token))
        .await;
    assert_eq!(status, 401);
    let (status, _) = token(&s.http, &s.b.key).await;
    assert_eq!(status, 401);
    // The device list shows it revoked.
    let (_, list) = s
        .http
        .get(
            &format!("/persons/{}/devices", b64(&s.person.id())),
            Some(&s.a.token),
        )
        .await;
    let devices = list["devices"].as_array().unwrap();
    assert!(
        devices
            .iter()
            .any(|d| d["device_pk"] == b64(&s.b.pk()) && !d["revoked_at_ms"].is_null())
    );
    // The last device can't be removed.
    let entry = s.person.device_entry(pb::DeviceAction::Remove, &s.a);
    let (status, _) = s
        .http
        .put(
            &format!("/persons/{}/devices", b64(&s.person.id())),
            Some(&s.a.token),
            json!({"entries": [entry]}),
        )
        .await;
    assert_eq!(status, 409);
}

#[tokio::test]
async fn device_list_needs_a_valid_chain_and_signature() {
    let mut s = setup().await;
    let mut c = Device::new();
    // Signed by someone else's identity.
    let mut stranger = Person::new();
    stranger.entries = s.person.entries.clone();
    let entry = stranger.device_entry(pb::DeviceAction::Add, &c);
    let (status, _) = s
        .http
        .put(
            &format!("/persons/{}/devices", b64(&s.person.id())),
            Some(&s.a.token),
            json!({"entries": [entry]}),
        )
        .await;
    assert_eq!(status, 400);
    // Wrong index.
    let mut skipping = Person {
        identity: s.person.identity.clone(),
        entries: s.person.entries.clone(),
    };
    skipping.entries.push(vec![1, 2, 3]);
    let entry = skipping.device_entry(pb::DeviceAction::Add, &c);
    let (status, _) = s
        .http
        .put(
            &format!("/persons/{}/devices", b64(&s.person.id())),
            Some(&s.a.token),
            json!({"entries": [entry]}),
        )
        .await;
    assert_eq!(status, 409);
    // Right one, then connect.
    add_device(&s.http, &mut s.person, &s.a, &mut c).await;
    Conn::connect(&s.server, &c).await.unwrap();
}

#[tokio::test]
async fn readers_cannot_write() {
    let mut s = setup().await;
    // A second person joins the space as a reader.
    let mut reader = Person::new();
    let mut r = Device::new();
    register(&s.http, &mut reader, &mut r, None).await;
    let (status, body) = s
        .http
        .get(
            &format!("/spaces/{}/membership", b64(&s.space)),
            Some(&s.a.token),
        )
        .await;
    assert_eq!(status, 200);
    let existing: Vec<Vec<u8>> = body["entries"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| unb64(e["entry"].as_str().unwrap()))
        .collect();
    let (_, entry) = s.person.membership_entry(
        &existing,
        pb::MemberAction::Add,
        &reader.id(),
        pb::Role::Reader,
    );
    let (status, body) = s
        .http
        .post(
            &format!("/spaces/{}/membership", b64(&s.space)),
            Some(&s.a.token),
            entry,
        )
        .await;
    assert_eq!(status, 201, "{body}");

    let mut conn = Conn::connect(&s.server, &r).await.unwrap();
    let (_, _, info) = conn.catch_up(&s.space, 0).await;
    assert_eq!(info.role, pb::Role::Reader as i32);
    let env = envelope(&mut r, &s.space, &DOC, 1, Kind::Update, b"nope");
    conn.push(env.clone()).await;
    assert_eq!(
        conn.error_for(env.client_msg_id).await,
        ErrorCode::Forbidden
    );
    // The reader still receives what others write.
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    a.push(envelope(&mut s.a, &s.space, &DOC, 1, Kind::Update, b"hi"))
        .await;
    assert_eq!(conn.entries().await[0].ciphertext, b"hi");
    // A stranger can't subscribe.
    let mut other = Person::new();
    let mut o = Device::new();
    register(&s.http, &mut other, &mut o, None).await;
    let mut oc = Conn::connect(&s.server, &o).await.unwrap();
    oc.subscribe(&s.space, 0).await;
    let code = oc
        .wait_for(|m| match m {
            server_msg::M::Err(e) => Some(e.code()),
            _ => None,
        })
        .await;
    assert_eq!(code, ErrorCode::Forbidden);
}

#[tokio::test]
async fn snapshots_replace_compacted_messages() {
    let mut s = setup().await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    let other_doc = [9u8; 16];
    for i in 0..3u8 {
        a.push(envelope(&mut s.a, &s.space, &DOC, 1, Kind::Update, &[i]))
            .await;
    }
    a.push(envelope(
        &mut s.a,
        &s.space,
        &other_doc,
        1,
        Kind::Update,
        b"other",
    ))
    .await;
    a.ack(4).await;
    let snap = envelope(&mut s.a, &s.space, &DOC, 1, Kind::Snapshot, b"state of doc");
    a.send(client_msg::M::Snap(pb::SnapshotPut {
        upto_seq: 3,
        env: Some(snap.clone()),
    }))
    .await;
    assert_eq!(a.ack(snap.client_msg_id).await, 3);
    // An older snapshot is refused.
    let stale = envelope(&mut s.a, &s.space, &DOC, 1, Kind::Snapshot, b"older");
    a.send(client_msg::M::Snap(pb::SnapshotPut {
        upto_seq: 2,
        env: Some(stale.clone()),
    }))
    .await;
    assert_eq!(
        a.error_for(stale.client_msg_id).await,
        ErrorCode::SnapshotStale
    );

    // Nothing is compacted before the retention period.
    let now = inkstead_sync::util::now_ms();
    inkstead_sync::jobs::run_maintenance(s.server.state(), now).await;
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    let (envs, _, _) = b.catch_up(&s.space, 0).await;
    assert_eq!(envs.len(), 4);
    drop(b);

    inkstead_sync::jobs::run_maintenance(s.server.state(), now + 31 * 24 * 3_600_000).await;
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    let (envs, through, _) = b.catch_up(&s.space, 0).await;
    assert_eq!(through, 4);
    assert_eq!(envs.len(), 2, "{envs:?}");
    assert_eq!(
        (envs[0].kind(), envs[0].seq, envs[0].ciphertext.as_slice()),
        (Kind::Snapshot, 3, &b"state of doc"[..])
    );
    assert_eq!(
        (envs[1].seq, envs[1].doc_tag.as_slice()),
        (4, &other_doc[..])
    );
    // A device that already had seq 3 doesn't get the snapshot.
    drop(b);
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    let (envs, _, _) = b.catch_up(&s.space, 3).await;
    assert_eq!(envs.iter().map(|e| e.seq).collect::<Vec<_>>(), vec![4]);
}

#[tokio::test]
async fn nothing_acked_is_lost_across_a_restart() {
    let mut s = setup().await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    for i in 0..10u8 {
        a.push(envelope(&mut s.a, &s.space, &DOC, 1, Kind::Update, &[i]))
            .await;
    }
    a.ack(10).await;
    let code = {
        let restart = s.server.restart();
        let (code, ()) = tokio::join!(a.close_code(), restart);
        code
    };
    assert_eq!(code, Some(1012));
    let mut b = Conn::connect(&s.server, &s.b).await.unwrap();
    let (envs, through, _) = b.catch_up(&s.space, 0).await;
    assert_eq!((envs.len(), through), (10, 10));
    // Tokens don't survive a restart; devices authenticate again.
    let (status, _) = s
        .server
        .http()
        .get(&format!("/spaces/{}", b64(&s.space)), Some(&s.a.token))
        .await;
    assert_eq!(status, 401);
}

#[tokio::test]
async fn long_polling_pushes_and_waits_for_new_messages() {
    use inkstead_sync_proto::Message as _;
    let mut s = setup().await;
    let http = reqwest::Client::new();
    let url = format!("{}/v1/sync/poll", s.server.url);
    let poll = |msgs: Vec<client_msg::M>, wait_ms: u32, token: String| {
        let http = http.clone();
        let url = url.clone();
        async move {
            let body = pb::PollRequest {
                msgs: msgs
                    .into_iter()
                    .map(|m| pb::ClientMsg { m: Some(m) })
                    .collect(),
                wait_ms,
            }
            .encode_to_vec();
            let res = http
                .post(url)
                .bearer_auth(token)
                .body(body)
                .send()
                .await
                .unwrap();
            assert_eq!(res.status(), 200);
            pb::PollResponse::decode(res.bytes().await.unwrap().as_ref())
                .unwrap()
                .msgs
        }
    };
    // b pushes through polling.
    let env = envelope(&mut s.b, &s.space, &DOC, 1, Kind::Update, b"polled");
    let replies = poll(
        vec![client_msg::M::Push(pb::Push { env: Some(env) })],
        0,
        s.b.token.clone(),
    )
    .await;
    assert!(matches!(
        replies[0].m,
        Some(server_msg::M::Ack(pb::Ack { seq: 1, .. }))
    ));
    // b waits; a pushes over the WebSocket meanwhile.
    let sub = client_msg::M::Sub(pb::Subscribe {
        space_id: s.space.clone(),
        since_seq: 1,
    });
    let waiting = tokio::spawn(poll(vec![sub], 10_000, s.b.token.clone()));
    tokio::time::sleep(Duration::from_millis(200)).await;
    let mut a = Conn::connect(&s.server, &s.a).await.unwrap();
    let started = Instant::now();
    a.push(envelope(
        &mut s.a,
        &s.space,
        &DOC,
        1,
        Kind::Update,
        b"from ws",
    ))
    .await;
    let replies = waiting.await.unwrap();
    assert!(started.elapsed() < Duration::from_secs(2));
    let entries: Vec<_> = replies
        .iter()
        .filter_map(|m| match &m.m {
            Some(server_msg::M::Entries(e)) => Some(e.clone()),
            _ => None,
        })
        .collect();
    assert_eq!(entries[0].entries[0].ciphertext, b"from ws");
    assert_eq!(entries[0].through_seq, 2);
}

#[tokio::test]
async fn handshake_rejects_unknown_devices_and_versions() {
    let s = setup().await;
    let stranger = Device::new();
    match Conn::connect(&s.server, &stranger).await {
        Err((
            Some(pb::ServerMsg {
                m: Some(server_msg::M::Err(e)),
            }),
            code,
        )) => {
            assert_eq!(e.code(), ErrorCode::AuthFailed);
            assert_eq!(code, Some(4001));
        }
        _ => panic!("an unknown device connected"),
    }
    let (ws, _) = tokio_tungstenite::connect_async(s.server.ws_url())
        .await
        .unwrap();
    let mut conn = Conn { ws, welcome: None };
    conn.send(client_msg::M::Hello(pb::Hello {
        protocol_versions: vec![99],
        client: String::new(),
    }))
    .await;
    match conn.recv().await {
        Some(pb::ServerMsg {
            m: Some(server_msg::M::Err(e)),
        }) => assert_eq!(e.code(), ErrorCode::UnsupportedVersion),
        other => panic!("expected an error, got {other:?}"),
    }
}
