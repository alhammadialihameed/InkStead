// SPDX-License-Identifier: AGPL-3.0-or-later

//! Registration, blobs, recovery bundles, pairing and the small endpoints.

mod common;

use common::*;
use futures_util::{SinkExt as _, StreamExt as _};
use inkstead_sync::config::Registration;
use serde_json::json;
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::tungstenite::client::IntoClientRequest as _;

#[tokio::test]
async fn invite_registration() {
    let dir = tempfile::tempdir().unwrap();
    let server = TestServer::start_with(config(dir.path(), Registration::Invite), dir).await;
    let http = server.http();
    let mut person = Person::new();
    let mut device = Device::new();
    let (status, _) = register(&http, &mut person, &mut device, None).await;
    assert_eq!(status, 403);
    let (status, _) = register(&http, &mut person, &mut device, Some("made-up")).await;
    assert_eq!(status, 403);

    let (status, _) = http
        .post("/admin/invites", Some("wrong"), json!({"name": "Ali"}))
        .await;
    assert_eq!(status, 401);
    let (status, invite) = http
        .post(
            "/admin/invites",
            Some("admin-secret"),
            json!({"name": "Ali"}),
        )
        .await;
    assert_eq!(status, 200);
    let token = invite["token"].as_str().unwrap();
    assert!(
        invite["link"]
            .as_str()
            .unwrap()
            .starts_with("inkstead://server?u=http%3A%2F%2Flocalhost")
    );
    let (status, body) = register(&http, &mut person, &mut device, Some(token)).await;
    assert_eq!(status, 201, "{body}");
    // Used invites don't work twice.
    let mut other = Person::new();
    let mut other_device = Device::new();
    let (status, _) = register(&http, &mut other, &mut other_device, Some(token)).await;
    assert_eq!(status, 403);
    let (status, usage) = http.get("/admin/usage", Some("admin-secret")).await;
    assert_eq!(status, 200);
    assert_eq!(usage["persons"], 1);
}

#[tokio::test]
async fn registration_is_idempotent_and_identity_tokens_work() {
    let server = TestServer::start().await;
    let http = server.http();
    let mut person = Person::new();
    let mut device = Device::new();
    let (status, _) = register(&http, &mut person, &mut device, None).await;
    assert_eq!(status, 201);
    // The same request again (a retry after a lost answer).
    person.entries.clear();
    let (status, _) = register(&http, &mut person, &mut device, None).await;
    assert_eq!(status, 200);
    // The identity key gets a token that can read the device list.
    let (status, body) = token(&http, &person.identity).await;
    assert_eq!(status, 200);
    assert_eq!(body["kind"], "identity");
    let identity_token = body["token"].as_str().unwrap();
    let (status, list) = http
        .get(
            &format!("/persons/{}/devices", b64(&person.id())),
            Some(identity_token),
        )
        .await;
    assert_eq!(status, 200);
    assert_eq!(list["entries"].as_array().unwrap().len(), 1);
    // ...but can't create spaces.
    let (_, entry) = person.membership_entry(
        &[],
        inkstead_sync_proto::v1::MemberAction::Add,
        &person.id(),
        inkstead_sync_proto::v1::Role::Owner,
    );
    let (status, _) = http
        .post(
            "/spaces",
            Some(identity_token),
            json!({"space_id": b64(&[1; 16]), "kind": "library", "membership": entry}),
        )
        .await;
    assert_eq!(status, 403);
}

#[tokio::test]
async fn blobs_upload_resume_range_and_cleanup() {
    let s = setup().await;
    let client = reqwest::Client::new();
    let blob_id = random::<32>();
    let url = format!(
        "{}/v1/spaces/{}/blobs/{}",
        s.server.url,
        b64(&s.space),
        b64(&blob_id)
    );
    let data: Vec<u8> = (0..300_000u32).map(|i| (i % 251) as u8).collect();

    // First part only.
    let res = client
        .put(&url)
        .bearer_auth(&s.a.token)
        .header("Upload-Length", data.len())
        .body(data[..100_000].to_vec())
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 202);
    assert_eq!(res.headers()["upload-offset"], "100000");
    // Not downloadable yet.
    let res = client
        .get(&url)
        .bearer_auth(&s.b.token)
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 404);
    // Wrong offset.
    let res = client
        .patch(&url)
        .bearer_auth(&s.a.token)
        .header("Upload-Offset", 5)
        .body(vec![0u8; 10])
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 409);
    assert_eq!(res.headers()["upload-offset"], "100000");
    // HEAD says where to go on.
    let res = client
        .head(&url)
        .bearer_auth(&s.a.token)
        .send()
        .await
        .unwrap();
    assert_eq!(res.headers()["upload-complete"], "?0");
    let res = client
        .patch(&url)
        .bearer_auth(&s.a.token)
        .header("Upload-Offset", 100_000)
        .body(data[100_000..].to_vec())
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 204);
    assert_eq!(res.headers()["upload-complete"], "?1");

    let res = client
        .get(&url)
        .bearer_auth(&s.b.token)
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 200);
    assert_eq!(res.bytes().await.unwrap().as_ref(), data.as_slice());
    let res = client
        .get(&url)
        .bearer_auth(&s.b.token)
        .header("Range", "bytes=1000-1999")
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 206);
    assert_eq!(res.headers()["content-range"], "bytes 1000-1999/300000");
    assert_eq!(res.bytes().await.unwrap().as_ref(), &data[1000..2000]);
    let res = client
        .get(&url)
        .bearer_auth(&s.b.token)
        .header("Range", "bytes=400000-")
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 416);
    // Uploading the same blob again is a no-op.
    let res = client
        .put(&url)
        .bearer_auth(&s.b.token)
        .header("Upload-Length", data.len())
        .body(vec![])
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 200);
    let (_, space) = s
        .http
        .get(&format!("/spaces/{}", b64(&s.space)), Some(&s.a.token))
        .await;
    assert_eq!(space["bytes_used"], 300_000);

    // Cleanup: a live mark keeps it, then 8 days without one removes it.
    let state = s.server.state();
    let now = inkstead_sync::util::now_ms();
    let (status, _) = s
        .http
        .post(
            &format!("/spaces/{}/blobs/live", b64(&s.space)),
            Some(&s.a.token),
            json!({"blob_ids": [b64(&blob_id)]}),
        )
        .await;
    assert_eq!(status, 204);
    inkstead_sync::jobs::run_maintenance(state, now + 3 * 24 * 3_600_000).await;
    let res = client
        .head(&url)
        .bearer_auth(&s.a.token)
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 200);
    inkstead_sync::jobs::run_maintenance(state, now + 8 * 24 * 3_600_000).await;
    let res = client
        .head(&url)
        .bearer_auth(&s.a.token)
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 404);
    let (_, space) = s
        .http
        .get(&format!("/spaces/{}", b64(&s.space)), Some(&s.a.token))
        .await;
    assert_eq!(space["bytes_used"], 0);
}

#[tokio::test]
async fn recovery_bundles() {
    let s = setup().await;
    let client = reqwest::Client::new();
    let rid = random::<32>();
    let url = format!("{}/v1/recovery/{}", s.server.url, b64(&rid));
    let res = client.put(&url).body(vec![1, 2, 3]).send().await.unwrap();
    assert_eq!(res.status(), 401);
    let res = client
        .put(&url)
        .bearer_auth(&s.a.token)
        .body(vec![1, 2, 3])
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 204);
    let res = client.get(&url).send().await.unwrap();
    assert_eq!(res.bytes().await.unwrap().as_ref(), &[1, 2, 3]);
    // Another person can't overwrite it.
    let mut other = Person::new();
    let mut device = Device::new();
    register(&s.http, &mut other, &mut device, None).await;
    let res = client
        .put(&url)
        .bearer_auth(&device.token)
        .body(vec![9])
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 403);
    // Lookups are limited to 10 per hour per id.
    for _ in 0..9 {
        client.get(&url).send().await.unwrap();
    }
    let res = client.get(&url).send().await.unwrap();
    assert_eq!(res.status(), 429);
    assert!(res.headers().contains_key("retry-after"));
    let res = client
        .delete(&url)
        .bearer_auth(&s.b.token)
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 204);
}

async fn pair_socket(
    s: &Setup,
    pair_id: &[u8],
    role: &str,
    token: Option<&str>,
) -> Result<
    tokio_tungstenite::WebSocketStream<tokio_tungstenite::MaybeTlsStream<tokio::net::TcpStream>>,
    u16,
> {
    let url = format!(
        "{}/v1/pair/{}?role={role}",
        s.server.url.replace("http://", "ws://"),
        b64(pair_id)
    );
    let mut request = url.into_client_request().unwrap();
    if let Some(t) = token {
        request
            .headers_mut()
            .insert("authorization", format!("Bearer {t}").parse().unwrap());
    }
    match tokio_tungstenite::connect_async(request).await {
        Ok((ws, _)) => Ok(ws),
        Err(tokio_tungstenite::tungstenite::Error::Http(res)) => Err(res.status().as_u16()),
        Err(err) => panic!("{err}"),
    }
}

async fn next_frame(
    ws: &mut tokio_tungstenite::WebSocketStream<
        tokio_tungstenite::MaybeTlsStream<tokio::net::TcpStream>,
    >,
) -> Message {
    tokio::time::timeout(std::time::Duration::from_secs(5), ws.next())
        .await
        .expect("timed out")
        .expect("closed")
        .expect("error")
}

#[tokio::test]
async fn pairing_rendezvous_relays_once() {
    let s = setup().await;
    let pair_id = random::<16>();
    assert_eq!(
        pair_socket(&s, &pair_id, "offer", None).await.err(),
        Some(401)
    );
    assert_eq!(
        pair_socket(&s, &pair_id, "join", None).await.err(),
        Some(404)
    );
    let mut offer = pair_socket(&s, &pair_id, "offer", Some(&s.a.token))
        .await
        .unwrap();
    tokio::time::sleep(std::time::Duration::from_millis(100)).await;
    let mut join = pair_socket(&s, &pair_id, "join", None).await.unwrap();
    assert_eq!(
        next_frame(&mut join).await,
        Message::Text("{\"event\":\"peer_joined\"}".into())
    );
    assert_eq!(
        next_frame(&mut offer).await,
        Message::Text("{\"event\":\"peer_joined\"}".into())
    );
    // A second joiner is refused.
    assert_eq!(
        pair_socket(&s, &pair_id, "join", None).await.err(),
        Some(404)
    );
    join.send(Message::Binary(vec![1, 2, 3].into()))
        .await
        .unwrap();
    assert_eq!(
        next_frame(&mut offer).await,
        Message::Binary(vec![1, 2, 3].into())
    );
    offer
        .send(Message::Binary(vec![4, 5].into()))
        .await
        .unwrap();
    assert_eq!(
        next_frame(&mut join).await,
        Message::Binary(vec![4, 5].into())
    );
    offer.close(None).await.unwrap();
    assert_eq!(
        next_frame(&mut join).await,
        Message::Text("{\"event\":\"peer_left\"}".into())
    );
    tokio::time::sleep(std::time::Duration::from_millis(100)).await;
    // The id can't be used again.
    assert_eq!(
        pair_socket(&s, &pair_id, "offer", Some(&s.a.token))
            .await
            .err(),
        Some(409)
    );
}

#[tokio::test]
async fn info_health_and_metrics() {
    let server = TestServer::start().await;
    let (status, info) = server.http().get("/info", None).await;
    assert_eq!(status, 200);
    assert_eq!(info["protocol_versions"], json!([1]));
    assert_eq!(info["registration"], "open");
    let res = reqwest::get(format!("{}/healthz", server.url))
        .await
        .unwrap();
    assert_eq!(res.status(), 200);
    let text = reqwest::get(format!("{}/metrics", server.url))
        .await
        .unwrap()
        .text()
        .await
        .unwrap();
    assert!(text.contains("inkstead_messages_stored_total 0"));
    let res = reqwest::Client::new()
        .post(format!("{}/v1/push/register", server.url))
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 501);
}
