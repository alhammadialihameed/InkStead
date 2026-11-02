// SPDX-License-Identifier: AGPL-3.0-or-later

//! Collaboration: space invites, join requests and the member list
//! (`docs/collaboration.md`).

mod common;

use common::*;
use inkstead_sync::config::Registration;
use inkstead_sync_proto::v1 as pb;
use serde_json::json;

#[tokio::test]
async fn invite_request_accept_and_members() {
    let dir = tempfile::tempdir().unwrap();
    let server = TestServer::start_with(config(dir.path(), Registration::Invite), dir).await;
    let http = server.http();

    // The owner, registered with a server invite.
    let (_, invite) = http
        .post(
            "/admin/invites",
            Some("admin-secret"),
            json!({"name": "Ali"}),
        )
        .await;
    let mut owner = Person::new();
    let mut a = Device::new();
    let (status, body) = register(&http, &mut owner, &mut a, invite["token"].as_str()).await;
    assert_eq!(status, 201, "{body}");
    let space = create_space(&http, &owner, &a, &[&a]).await;
    let sid = b64(&space);

    // An invite for an editor.
    let invite_id = random::<16>();
    let expires = inkstead_sync::util::now_ms() + 3_600_000;
    let (status, body) = http
        .post(
            &format!("/spaces/{sid}/invites"),
            Some(&a.token),
            json!({"invite_id": b64(&invite_id), "role": "editor", "expires_ms": expires,
                   "max_uses": 1, "confirm": true}),
        )
        .await;
    assert_eq!(status, 201, "{body}");
    let (status, info) = http
        .get(&format!("/invites/{}", b64(&invite_id)), None)
        .await;
    assert_eq!(status, 200);
    assert_eq!(info["role"], "editor");

    // Sara registers through the space invite alone.
    let mut sara = Person::new();
    let mut s1 = Device::new();
    let (status, _) = register(&http, &mut sara, &mut s1, None).await;
    assert_eq!(status, 403, "a closed server needs an invite");
    let (status, body) = register_with(&http, &mut sara, &mut s1, None, Some(&invite_id)).await;
    assert_eq!(status, 201, "{body}");

    // Before joining she is not a member.
    let (status, _) = http
        .get(&format!("/spaces/{sid}/members"), Some(&s1.token))
        .await;
    assert_eq!(status, 403);

    let request_id = random::<16>();
    let iid = b64(&invite_id);
    let (status, _) = http
        .post(
            &format!("/invites/{iid}/requests"),
            Some(&s1.token),
            json!({"request_id": b64(&request_id), "sealed": b64(b"sealed request")}),
        )
        .await;
    assert_eq!(status, 201);
    // The invite is used up now.
    let (status, _) = http.get(&format!("/invites/{iid}"), None).await;
    assert_eq!(status, 404);
    let mut other = Person::new();
    let mut o1 = Device::new();
    let (status, _) = register_with(&http, &mut other, &mut o1, None, Some(&invite_id)).await;
    assert_eq!(status, 403, "a used-up invite registers nobody");

    let rid = b64(&request_id);
    let (status, body) = http
        .get(&format!("/invites/{iid}/requests/{rid}"), Some(&s1.token))
        .await;
    assert_eq!(status, 200);
    assert_eq!(body["state"], "waiting");

    // Only admins see requests.
    let (status, _) = http
        .get(&format!("/spaces/{sid}/requests"), Some(&s1.token))
        .await;
    assert_eq!(status, 403);
    let (status, list) = http
        .get(&format!("/spaces/{sid}/requests"), Some(&a.token))
        .await;
    assert_eq!(status, 200);
    let requests = list["requests"].as_array().unwrap();
    assert_eq!(requests.len(), 1);
    assert_eq!(requests[0]["person_id"], b64(&sara.id()));
    assert_eq!(requests[0]["role"], "editor");
    assert_eq!(
        unb64(requests[0]["sealed"].as_str().unwrap()),
        b"sealed request"
    );

    // Accepting before adding the person is refused.
    let (status, _) = http
        .post(
            &format!("/spaces/{sid}/requests/{rid}"),
            Some(&a.token),
            json!({"accept": true, "sealed": b64(b"answer")}),
        )
        .await;
    assert_eq!(status, 409);

    let (status, body) = http
        .get(&format!("/spaces/{sid}/membership"), Some(&a.token))
        .await;
    assert_eq!(status, 200, "{body}");
    let existing: Vec<Vec<u8>> = body["entries"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| unb64(e["entry"].as_str().unwrap()))
        .collect();
    let (_, entry) = owner.membership_entry(
        &existing,
        pb::MemberAction::Add,
        &sara.id(),
        pb::Role::Editor,
    );
    let (status, body) = http
        .post(&format!("/spaces/{sid}/membership"), Some(&a.token), entry)
        .await;
    assert_eq!(status, 201, "{body}");
    let (status, body) = http
        .put(
            &format!("/spaces/{sid}/keyboxes/{}", b64(&s1.pk())),
            Some(&a.token),
            json!({"epoch": 1, "sealed": b64(&random::<80>())}),
        )
        .await;
    assert_eq!(status, 204, "{body}");
    let (status, _) = http
        .post(
            &format!("/spaces/{sid}/requests/{rid}"),
            Some(&a.token),
            json!({"accept": true, "sealed": b64(b"answer")}),
        )
        .await;
    assert_eq!(status, 204);
    let (status, body) = http
        .get(&format!("/invites/{iid}/requests/{rid}"), Some(&s1.token))
        .await;
    assert_eq!(status, 200);
    assert_eq!(body["state"], "accepted");
    assert_eq!(unb64(body["sealed"].as_str().unwrap()), b"answer");
    // Another person can't read Sara's answer.
    let (status, _) = http
        .get(&format!("/invites/{iid}/requests/{rid}"), Some(&a.token))
        .await;
    assert_eq!(status, 404);

    // Both see both members with their devices.
    let (status, body) = http
        .get(&format!("/spaces/{sid}/members"), Some(&s1.token))
        .await;
    assert_eq!(status, 200, "{body}");
    let members = body["members"].as_array().unwrap();
    assert_eq!(members.len(), 2);
    let sara_row = members
        .iter()
        .find(|m| m["person_id"] == b64(&sara.id()))
        .unwrap();
    assert_eq!(sara_row["role"], "editor");
    assert_eq!(sara_row["devices"][0]["device_pk"], b64(&s1.pk()));
    assert_eq!(sara_row["entries"].as_array().unwrap().len(), 1);

    // The answered request is no longer listed.
    let (_, list) = http
        .get(&format!("/spaces/{sid}/requests"), Some(&a.token))
        .await;
    assert!(list["requests"].as_array().unwrap().is_empty());
}

#[tokio::test]
async fn only_admins_manage_invites() {
    let s = setup().await;
    let sid = b64(&s.space);
    let expires = inkstead_sync::util::now_ms() + 3_600_000;
    let body = |id: &[u8], role: &str| json!({"invite_id": b64(id), "role": role, "expires_ms": expires, "max_uses": 5, "confirm": false});
    let reader_invite = random::<16>();
    let (status, _) = s
        .http
        .post(
            &format!("/spaces/{sid}/invites"),
            Some(&s.a.token),
            body(&reader_invite, "reader"),
        )
        .await;
    assert_eq!(status, 201);
    let (status, _) = s
        .http
        .post(
            &format!("/spaces/{sid}/invites"),
            Some(&s.a.token),
            body(&random::<16>(), "owner"),
        )
        .await;
    assert_eq!(status, 400, "nobody is invited as owner");

    // A reader who joined can't invite anyone.
    let mut reader = Person::new();
    let mut r1 = Device::new();
    let (status, _) = register(&s.http, &mut reader, &mut r1, None).await;
    assert_eq!(status, 201);
    let (status, body_m) = s
        .http
        .get(&format!("/spaces/{sid}/membership"), Some(&s.a.token))
        .await;
    assert_eq!(status, 200);
    let existing: Vec<Vec<u8>> = body_m["entries"]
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
    let (status, _) = s
        .http
        .post(
            &format!("/spaces/{sid}/membership"),
            Some(&s.a.token),
            entry,
        )
        .await;
    assert_eq!(status, 201);
    let (status, _) = s
        .http
        .post(
            &format!("/spaces/{sid}/invites"),
            Some(&r1.token),
            body(&random::<16>(), "editor"),
        )
        .await;
    assert_eq!(status, 403);
    let (status, _) = s
        .http
        .get(&format!("/spaces/{sid}/invites"), Some(&r1.token))
        .await;
    assert_eq!(status, 403);

    // A member can't ask to join again.
    let (status, _) = s
        .http
        .post(
            &format!("/invites/{}/requests", b64(&reader_invite)),
            Some(&r1.token),
            json!({"request_id": b64(&random::<16>()), "sealed": b64(b"x")}),
        )
        .await;
    assert_eq!(status, 409);

    // Revoking closes the invite.
    let (status, list) = s
        .http
        .get(&format!("/spaces/{sid}/invites"), Some(&s.a.token))
        .await;
    assert_eq!(status, 200);
    assert_eq!(list["invites"].as_array().unwrap().len(), 1);
    let res = s
        .http
        .client
        .delete(format!(
            "{}/spaces/{sid}/invites/{}",
            s.http.base,
            b64(&reader_invite)
        ))
        .bearer_auth(&s.a.token)
        .send()
        .await
        .unwrap();
    assert_eq!(res.status().as_u16(), 204);
    let (status, _) = s
        .http
        .get(&format!("/invites/{}", b64(&reader_invite)), None)
        .await;
    assert_eq!(status, 404);
}
