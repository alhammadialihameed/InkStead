// SPDX-License-Identifier: AGPL-3.0-or-later

mod common;

use common::*;
use inkstead_sync::config::Registration;
use inkstead_sync_proto::v1::Kind;
use std::{
    fs,
    path::{Path, PathBuf},
    process::Command,
    time::Instant,
};

fn offline(action: &str, src: &Path, parent: &Path, success: bool) -> PathBuf {
    let output = Command::new("./offline.py")
        .arg(action)
        .arg(src)
        .arg(parent)
        .output()
        .unwrap();
    assert_eq!(
        output.status.success(),
        success,
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    PathBuf::from(String::from_utf8(output.stdout).unwrap().trim())
}

#[tokio::test]
async fn offline_round_trip() {
    let mut s = setup().await;
    let client = &s.http.client;
    let blob = random::<32>();
    let path = format!("/v1/spaces/{}/blobs/{}", b64(&s.space), b64(&blob));
    let bytes = random::<8192>().to_vec();
    let upload = |base: &str| {
        client
            .put(format!("{base}{path}"))
            .bearer_auth(&s.a.token)
            .header("Upload-Length", bytes.len())
    };
    assert_eq!(
        upload(&s.server.url)
            .body(bytes.clone())
            .send()
            .await
            .unwrap()
            .status(),
        201
    );
    let partial = format!(
        "/v1/spaces/{}/blobs/{}",
        b64(&s.space),
        b64(&random::<32>())
    );
    let response = client
        .put(format!("{}{partial}", s.server.url))
        .bearer_auth(&s.a.token)
        .header("Upload-Length", bytes.len())
        .body(bytes[..100].to_vec())
        .send()
        .await
        .unwrap();
    assert_eq!(response.status(), 202);
    let mut writer = Conn::connect(&s.server, &s.a).await.unwrap();
    writer.catch_up(&s.space, 0).await;
    let mut expected = Vec::new();
    let start = Instant::now();
    for seq in 1..=64 {
        let env = envelope(
            &mut s.a,
            &s.space,
            &[7; 16],
            1,
            Kind::Update,
            &random::<1024>(),
        );
        writer.push(env.clone()).await;
        assert_eq!(writer.ack(env.client_msg_id).await, seq);
        expected.push(env);
        if seq == 32 {
            let mut reader = Conn::connect(&s.server, &s.b).await.unwrap();
            let (entries, through, _) = reader.catch_up(&s.space, 0).await;
            assert_eq!((entries.len(), through), (32, 32));
        }
    }
    eprintln!(
        "64 sequential signed 1 KiB updates through ACK: {:?}",
        start.elapsed()
    );
    drop(writer);
    let metrics = client
        .get(format!("{}/metrics", s.server.url))
        .send()
        .await
        .unwrap()
        .text()
        .await
        .unwrap();
    for line in [
        "inkstead_messages_stored_total 64",
        "inkstead_message_bytes_total 65536",
        "inkstead_blob_bytes_uploaded_total 8292",
        "inkstead_messages_rejected_total 0",
    ] {
        assert!(metrics.lines().any(|m| m == line), "{metrics}");
    }
    s.server.server.take().unwrap().stop().await;
    let root = tempfile::tempdir().unwrap();
    let backup = offline("backup", s.server.dir.path(), root.path(), true);
    let file = inkstead_sync::blobs::blob_path(&backup.join("blobs"), &s.space, &blob);
    fs::write(&file, vec![0; bytes.len()]).unwrap();
    offline("restore", &backup, root.path(), false);
    assert_eq!(fs::read_dir(root.path()).unwrap().count(), 1);
    fs::write(file, &bytes).unwrap();
    let db = backup.join("inkstead.db");
    let original = fs::read(&db).unwrap();
    fs::write(&db, b"broken").unwrap();
    offline("restore", &backup, root.path(), false);
    assert_eq!(fs::read_dir(root.path()).unwrap().count(), 1);
    fs::write(db, original).unwrap();
    let restored = offline("restore", &backup, root.path(), true);
    let mut server = TestServer::start_with(config(&restored, Registration::Open), root).await;
    server.restart().await;
    let start = Instant::now();
    let mut reader = Conn::connect(&server, &s.b).await.unwrap();
    let (entries, through, _) = reader.catch_up(&s.space, 32).await;
    eprintln!("reconnect and replay 32 updates: {:?}", start.elapsed());
    assert_eq!((entries.len(), through), (32, 64));
    for (i, (got, want)) in entries.iter().zip(&expected[32..]).enumerate() {
        assert_eq!(got.seq, 33 + i as u64);
        assert_eq!(got.ciphertext, want.ciphertext);
        assert_eq!(got.signature, want.signature);
    }
    let (status, body) = token(&server.http(), &s.b.key).await;
    assert_eq!(status, 200);
    let auth = body["token"].as_str().unwrap();
    let response = client
        .patch(format!("{}{partial}", server.url))
        .bearer_auth(auth)
        .header("Upload-Offset", 100)
        .body(bytes[100..].to_vec())
        .send()
        .await
        .unwrap();
    assert_eq!(response.status(), 204);
    for download in [path, partial] {
        let response = client
            .get(format!("{}{download}", server.url))
            .bearer_auth(auth)
            .send()
            .await
            .unwrap();
        assert_eq!(response.status(), 200);
        assert_eq!(response.bytes().await.unwrap().as_ref(), bytes);
    }
}

#[tokio::test]
async fn truncated_upload_cannot_be_zero_padded_on_resume() {
    let s = setup().await;
    let blob = random::<32>();
    let url = format!(
        "{}/v1/spaces/{}/blobs/{}",
        s.server.url,
        b64(&s.space),
        b64(&blob)
    );
    let client = &s.http.client;
    let res = client
        .put(&url)
        .bearer_auth(&s.a.token)
        .header("Upload-Length", 6)
        .body("abc")
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 202);
    let part = inkstead_sync::blobs::part_path(&s.server.state().blob_dir, &s.space, &blob);
    fs::write(&part, b"a").unwrap();
    let res = client
        .patch(&url)
        .bearer_auth(&s.a.token)
        .header("Upload-Offset", 3)
        .body("def")
        .send()
        .await
        .unwrap();
    assert_eq!(res.status(), 409);
    assert_eq!(fs::read(part).unwrap(), b"a");
}
