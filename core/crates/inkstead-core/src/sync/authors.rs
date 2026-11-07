// SPDX-License-Identifier: GPL-3.0-or-later

//! Author colors ("Show authors", SYN-26, `docs/collaboration.md` 6.6):
//! who wrote which part of a note and drew which stroke, shown in each
//! person's color.
//!
//! Every Yrs change carries the client id of the document session that
//! made it. The core learns which device a client id belongs to from what
//! it can check: this device's own changes when it seals them, and other
//! devices' changes from their signed envelopes when they arrive. A device
//! belongs to a person through the roster (this person) or the checked
//! member list (others). Nothing new is written into the documents, and a
//! server can't make text look like someone else's. Text from before this
//! version, or from a client id this device never saw arrive, has no
//! author.

use std::collections::HashMap;

use inkstead_sync_proto::Message as _;
use inkstead_sync_proto::v1::{self as pb, Kind};
use yrs::types::text::YChange;
use yrs::updates::decoder::Decode;
use yrs::{Map, Out, ReadTxn, Text, Transact};

use super::engine::Engine;
use crate::crdt::log::CrdtLog;
use crate::crdt::{DocState, origin};
use crate::error::{Error, Result};
use crate::library::Library;
use crate::util::b64_encode;

/// Cache key of "Show authors" on this device.
const SHOW_KEY: &str = "collab_show_authors";
/// Cache key set once the envelopes already in the store were read.
const BACKFILLED_KEY: &str = "collab_authors_backfilled";

/// A run of text by one person, in UTF-16 units: `start..end`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AuthorSpan {
    pub start: u32,
    pub end: u32,
    /// The person, base64url.
    pub person_id: String,
    pub name: String,
    /// ARGB.
    pub color: u32,
}

/// The person who drew a stroke.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StrokeAuthor {
    pub stroke_id: String,
    pub person_id: String,
    pub name: String,
    /// ARGB.
    pub color: u32,
}

/// The client ids whose changes are in a Yrs v1 update.
pub(crate) fn clients_of(update_v1: &[u8]) -> Vec<u64> {
    yrs::Update::decode_v1(update_v1)
        .map(|u| u.state_vector().iter().map(|(c, _)| c.get()).collect())
        .unwrap_or_default()
}

/// Learns the authors of opened envelopes. Snapshots hold everyone's
/// changes and say nothing about who made them.
pub(crate) fn learn(engine: &Engine, opened: &[(&pb::Envelope, &[u8])]) {
    let me = engine.config().device().public.to_vec();
    let mut from_other: Option<&[u8]> = None;
    for (env, update) in opened {
        if env.kind != Kind::Update as i32 {
            continue;
        }
        let _ = engine
            .cache
            .add_authors(&clients_of(update), &env.sender_device);
        if env.sender_device != me {
            from_other = Some(&env.sender_device);
        }
    }
    if let Some(device) = from_other {
        let value = format!("{}|{}", b64_encode(device), crate::util::now_ms());
        let _ = engine.cache.set(LAST_CHANGE_KEY, value.as_bytes());
    }
}

const LAST_CHANGE_KEY: &str = "sync_last_change";

/// The other device whose change arrived last, and when (Unix ms).
pub(crate) fn last_change(engine: &Engine) -> Option<(String, i64)> {
    let raw = engine.cache.get(LAST_CHANGE_KEY)?;
    let text = String::from_utf8(raw).ok()?;
    let (device, at) = text.split_once('|')?;
    Some((device.to_owned(), at.parse().ok()?))
}

/// Reads the envelopes already in the store once, so text written before
/// this version shows its authors.
pub(crate) fn backfill(engine: &Engine) {
    if engine.cache.get(BACKFILLED_KEY).is_some() {
        return;
    }
    let cfg = engine.config();
    let store = &engine.mesh.store;
    for (sender, newest) in store.version_vector() {
        let mut from = 0;
        while from < newest {
            let Ok(batch) = store.after(&sender, from, 256) else {
                break;
            };
            let Some((last, _)) = batch.last() else { break };
            let last = *last;
            for (_, data) in &batch {
                if let Ok(env) = pb::Envelope::decode(data.as_slice())
                    && env.kind == Kind::Update as i32
                    && let Some((doc, update)) = super::mesh::open_envelope(&cfg, &env)
                    && !doc.starts_with(crate::vault::SEALED_PREFIX)
                {
                    let _ = engine.cache.add_authors(&clients_of(&update), &sender);
                }
            }
            from = last;
        }
    }
    let _ = engine.cache.set(BACKFILLED_KEY, b"1");
}

/// The text of `body` in runs of one client id each: (start, end, client)
/// in UTF-16 units. Reads a copy of the document from the log.
pub(crate) fn text_runs(log: &CrdtLog, doc_id: &str) -> Result<Vec<(u32, u32, u64)>> {
    let mut body = None;
    let state = DocState::load(log, doc_id.to_owned(), |doc| {
        body = Some(doc.get_or_insert_text("body"));
        doc.get_or_insert_map("meta");
    })?;
    let body = body.ok_or_else(|| Error::Index("the note has no text".into()))?;
    let mut txn = state.doc.transact_mut_with(origin::REMOTE);
    let now = txn.snapshot();
    // Everything visible now and not in the empty snapshot is "added",
    // each run with the id of its first character.
    let diffs = body.diff_range(
        &mut txn,
        Some(&now),
        Some(&yrs::Snapshot::default()),
        YChange::identity,
    );
    let mut out = Vec::new();
    let mut at = 0u32;
    for d in diffs {
        let len = match &d.insert {
            Out::Any(yrs::Any::String(s)) => s.encode_utf16().count() as u32,
            _ => 1,
        };
        if let Some(change) = d.ychange {
            out.push((at, at + len, change.id.client.get()));
        }
        at += len;
    }
    Ok(out)
}

/// The client id that made each stroke of a page.
pub(crate) fn stroke_clients(log: &CrdtLog, doc_id: &str) -> Result<Vec<(String, u64)>> {
    let mut strokes = None;
    let state = DocState::load(log, doc_id.to_owned(), |doc| {
        doc.get_or_insert_map("meta");
        strokes = Some(doc.get_or_insert_map("strokes"));
        doc.get_or_insert_map("objects");
    })?;
    let strokes = strokes.ok_or_else(|| Error::Index("the page has no strokes".into()))?;
    let txn = state.doc.transact();
    Ok(strokes
        .iter(&txn)
        .filter_map(|(id, value)| match value {
            Out::YMap(m) => match m.as_ref().id() {
                yrs::branch::BranchID::Nested(item) => Some((id.to_owned(), item.client.get())),
                yrs::branch::BranchID::Root(_) => None,
            },
            _ => None,
        })
        .collect())
}

/// Joins neighbouring runs of the same person; runs of nobody known are
/// left out.
pub(crate) fn person_runs(
    runs: &[(u32, u32, u64)],
    person_of: impl Fn(u64) -> Option<String>,
) -> Vec<(u32, u32, String)> {
    let mut out: Vec<(u32, u32, String)> = Vec::new();
    for &(start, end, client) in runs {
        let Some(person) = person_of(client) else {
            continue;
        };
        match out.last_mut() {
            Some(last) if last.1 == start && last.2 == person => last.1 = end,
            _ => out.push((start, end, person)),
        }
    }
    out
}

impl Library {
    /// The person (base64url) whose device has each client id.
    fn client_people(&self, engine: &Engine) -> Result<HashMap<u64, String>> {
        let devices = engine.cache.authors()?;
        let cfg = engine.config();
        let me = b64_encode(&cfg.shared.person_id());
        let own: std::collections::HashSet<Vec<u8>> = engine
            .mesh
            .members(engine)
            .into_iter()
            .map(|m| m.device_pk)
            .collect();
        let mut out = HashMap::new();
        for (client, device) in devices {
            let person = if own.contains(&device) || device == cfg.device().public.to_vec() {
                Some(me.clone())
            } else {
                engine.collab.person_of_any(&device).map(|p| b64_encode(&p))
            };
            if let Some(p) = person {
                out.insert(client, p);
            }
        }
        Ok(out)
    }

    fn author_engine(&self) -> Option<std::sync::Arc<Engine>> {
        let engine = self.sync_engine()?;
        backfill(&engine);
        Some(engine)
    }

    /// Who wrote which part of the Markdown note at `path`, in UTF-16
    /// units. Empty when the library is not synced, or the note is
    /// encrypted (only who has the password should learn about it).
    pub fn text_authors(&self, path: &str) -> Result<Vec<AuthorSpan>> {
        let Some(engine) = self.author_engine() else {
            return Ok(Vec::new());
        };
        let rel = crate::paths::normalize(path)?;
        if self.is_encrypted(&rel)? {
            return Ok(Vec::new());
        }
        let id = self
            .tree()
            .id_at(&rel)
            .cloned()
            .ok_or_else(|| Error::NotFound(rel.clone()))?;
        let doc = crate::doc::note::note_doc_id(&id);
        let runs = text_runs(self.log(), &doc)?;
        let people = self.client_people(&engine)?;
        Ok(person_runs(&runs, |c| people.get(&c).cloned())
            .into_iter()
            .map(|(start, end, person)| {
                let (name, color) = self.person_look_b64(&person);
                AuthorSpan {
                    start,
                    end,
                    person_id: person,
                    name,
                    color,
                }
            })
            .collect())
    }

    /// Who drew each stroke of a notebook page (strokes of nobody known
    /// are left out).
    pub fn stroke_authors(&self, page_id: &str) -> Result<Vec<StrokeAuthor>> {
        let Some(engine) = self.author_engine() else {
            return Ok(Vec::new());
        };
        let page = crate::ids::PageId::parse(page_id)
            .map_err(|_| Error::InvalidArgument(format!("{page_id:?} is not a page id")))?;
        let doc = crate::doc::page::page_doc_id(&page);
        if self.log().vault().is_sealed(&doc) {
            return Ok(Vec::new());
        }
        let strokes = stroke_clients(self.log(), &doc)?;
        let people = self.client_people(&engine)?;
        let mut out: Vec<StrokeAuthor> = strokes
            .into_iter()
            .filter_map(|(stroke_id, client)| {
                let person = people.get(&client)?.clone();
                let (name, color) = self.person_look_b64(&person);
                Some(StrokeAuthor {
                    stroke_id,
                    person_id: person,
                    name,
                    color,
                })
            })
            .collect();
        out.sort_by(|a, b| a.stroke_id.cmp(&b.stroke_id));
        Ok(out)
    }

    /// "Show authors" on this device for this library (off by default).
    pub fn show_authors(&self) -> bool {
        self.cache.get(SHOW_KEY).as_deref() == Some(b"1")
    }

    pub fn set_show_authors(&self, show: bool) -> Result<()> {
        self.cache.set(SHOW_KEY, if show { b"1" } else { b"0" })?;
        self.notify(crate::library::ChangeKind::Presence, None);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn runs_join_per_person_and_skip_the_unknown() {
        let runs = [(0, 3, 1), (3, 5, 2), (5, 9, 1), (9, 12, 7), (12, 14, 3)];
        let who = |c: u64| match c {
            1 | 2 => Some("ali".to_owned()),
            3 => Some("sara".to_owned()),
            _ => None,
        };
        assert_eq!(
            person_runs(&runs, who),
            vec![(0, 9, "ali".into()), (12, 14, "sara".into())]
        );
    }

    #[test]
    fn text_runs_follow_the_writers() {
        let dir = tempfile::tempdir().unwrap();
        let log = CrdtLog::new(dir.path().to_owned(), crate::ids::DeviceId::generate());
        let doc = |id| {
            yrs::Doc::with_options(yrs::Options {
                client_id: yrs::block::ClientID::new(id),
                offset_kind: yrs::OffsetKind::Utf16,
                ..Default::default()
            })
        };
        let (a, b) = (doc(11), doc(22));
        let ta = a.get_or_insert_text("body");
        let tb = b.get_or_insert_text("body");
        ta.insert(&mut a.transact_mut(), 0, "héllo ");
        let first = a
            .transact()
            .encode_state_as_update_v1(&yrs::StateVector::default());
        b.transact_mut()
            .apply_update(yrs::Update::decode_v1(&first).unwrap())
            .unwrap();
        tb.insert(&mut b.transact_mut(), 6, "world");
        let both = b
            .transact()
            .encode_state_as_update_v1(&yrs::StateVector::default());
        assert_eq!(clients_of(&first), vec![11]);
        let mut clients = clients_of(&both);
        clients.sort();
        assert_eq!(clients, vec![11, 22]);
        log.append(crate::crdt::log::RecordKind::Update, "md:test", &both)
            .unwrap();
        let runs = text_runs(&log, "md:test").unwrap();
        let joined = person_runs(&runs, |c| Some(c.to_string()));
        assert_eq!(joined, vec![(0, 6, "11".into()), (6, 11, "22".into())]);
    }
}
