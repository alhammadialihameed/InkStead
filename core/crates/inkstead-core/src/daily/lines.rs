// SPDX-License-Identifier: GPL-3.0-or-later

//! Lines typed at the same place on two devices (MD-12).
//!
//! Two devices open the same daily note offline and each types a line at
//! its end. When they meet, Yrs puts both runs after the same character,
//! one after the other: without a newline at the end of the first run the
//! two lines become one ("- from the iPad- from the phone"). After a remote
//! update is applied, [`separate_joined_lines`] puts a newline between such
//! runs. Only the device for which the second run is new sees the joint, so
//! one newline is added; when a third device adds one too, the extra one is
//! taken out again by every device alike (the one with the larger id goes).
//!
//! A joint is repaired only when both runs were typed on an empty line:
//! the character before the place (the second run's origin) is a newline
//! or the start, the character after it (its right origin) a newline or the
//! end, and neither run ends or starts with a newline at the joint. Text
//! typed before an existing line by someone who saw it is not a joint: it
//! points at that line as its right origin.

use yrs::encoding::read::Read;
use yrs::updates::decoder::{Decoder, DecoderV1};
use yrs::{
    Assoc, Doc, GetString, ID, IndexedSequence, ReadTxn, StateVector, StickyIndex, Text, TextRef,
    Transact,
};

use crate::crdt::origin;

/// What the repair needs of one block of an update.
#[derive(Debug)]
struct Block {
    id: ID,
    origin: Option<ID>,
    right_origin: Option<ID>,
    /// The root type, for blocks without origins.
    parent: Option<String>,
    /// String content; `None` for other content.
    text: Option<String>,
}

const HAS_ORIGIN: u8 = 0b1000_0000;
const HAS_RIGHT_ORIGIN: u8 = 0b0100_0000;
const HAS_PARENT_SUB: u8 = 0b0010_0000;

/// The blocks of a Yrs v1 update. `None` when it holds content the repair
/// does not read (nested types, subdocuments), or cannot be read.
fn blocks(update: &[u8]) -> Option<Vec<Block>> {
    let mut d = DecoderV1::from(update);
    let clients: u32 = d.read_var().ok()?;
    let mut out = Vec::new();
    for _ in 0..clients {
        let count: u32 = d.read_var().ok()?;
        let client = d.read_client().ok()?;
        let mut clock: u32 = d.read_var().ok()?;
        for _ in 0..count {
            let info = d.read_info().ok()?;
            match info {
                // Skip and GC.
                10 => {
                    let len: u32 = d.read_var().ok()?;
                    clock += len;
                    continue;
                }
                0 => {
                    clock += d.read_len().ok()?;
                    continue;
                }
                _ => {}
            }
            let origin = if info & HAS_ORIGIN != 0 {
                Some(d.read_left_id().ok()?)
            } else {
                None
            };
            let right_origin = if info & HAS_RIGHT_ORIGIN != 0 {
                Some(d.read_right_id().ok()?)
            } else {
                None
            };
            let mut parent = None;
            if info & (HAS_ORIGIN | HAS_RIGHT_ORIGIN) == 0 {
                if d.read_parent_info().ok()? {
                    parent = Some(d.read_string().ok()?.to_owned());
                } else {
                    d.read_left_id().ok()?;
                }
                if info & HAS_PARENT_SUB != 0 {
                    d.read_string().ok()?;
                }
            }
            let (len, text) = match info & 0b1111 {
                // Deleted.
                1 => (d.read_len().ok()?, None),
                // JSON: len + 1 strings.
                2 => {
                    let n = d.read_len().ok()?;
                    for _ in 0..=n {
                        d.read_string().ok()?;
                    }
                    (n, None)
                }
                3 => {
                    d.read_buf().ok()?;
                    (1, None)
                }
                4 => {
                    let s = d.read_string().ok()?.to_owned();
                    (s.encode_utf16().count() as u32, Some(s))
                }
                5 => {
                    d.read_json().ok()?;
                    (1, None)
                }
                6 => {
                    d.read_key().ok()?;
                    d.read_json().ok()?;
                    (1, None)
                }
                8 => {
                    let n = d.read_len().ok()?;
                    for _ in 0..n {
                        d.read_any().ok()?;
                    }
                    (n, None)
                }
                _ => return None,
            };
            out.push(Block {
                id: ID::new(client, clock),
                origin,
                right_origin,
                parent,
                text,
            });
            clock += len;
        }
    }
    Some(out)
}

/// The UTF-16 index of the character with `id` in `body`, if it is a
/// visible character of `body`.
fn index_of<T: ReadTxn>(txn: &T, body: &TextRef, deleted: &yrs::IdSet, id: &ID) -> Option<usize> {
    if deleted.contains(id) {
        return None;
    }
    let offset = StickyIndex::from_id(*id, Assoc::After).get_offset(txn)?;
    let own = body.sticky_index(txn, 0, Assoc::Before)?.get_offset(txn)?;
    (offset.branch == own.branch).then_some(offset.index as usize)
}

/// After `update` (Yrs v1, from another device) was applied to `doc`,
/// whose state vector before was `before`: puts a newline between lines
/// typed at the same place on two devices, and takes out a second such
/// newline. True when `body` changed.
pub(crate) fn separate_joined_lines(
    doc: &Doc,
    body: &TextRef,
    update: &[u8],
    before: &StateVector,
) -> bool {
    let Some(blocks) = blocks(update) else {
        return false;
    };
    let new = |b: &Block| b.id.clock >= before.get(&b.id.client);
    let candidates: Vec<&Block> = blocks
        .iter()
        .filter(|b| new(b) && b.text.as_deref().is_some_and(|t| !t.is_empty()))
        .collect();
    if candidates.is_empty() {
        return false;
    }
    let mut txn = doc.transact_mut_with(origin::MATERIALIZER);
    let text: Vec<u16> = body.get_string(&txn).encode_utf16().collect();
    let deleted = txn.snapshot().delete_set;
    let nl = u16::from(b'\n');
    let at = |i: usize| text.get(i).copied();
    let id_at = |txn: &yrs::TransactionMut, i: usize| -> Option<ID> {
        body.sticky_index(txn, i as u32, Assoc::After)?
            .id()
            .copied()
    };
    let mut inserts: Vec<usize> = Vec::new();
    let mut removes: Vec<usize> = Vec::new();
    for r in &candidates {
        let Some(pos) = index_of(&txn, body, &deleted, &r.id) else {
            continue;
        };
        let text_r = r.text.as_deref().unwrap_or_default();
        // A lone newline between two runs: a repair. Two repairs side by
        // side: the one with the larger id goes, on every device.
        if text_r == "\n" {
            let (Some(o), Some(ro)) = (&r.origin, &r.right_origin) else {
                continue;
            };
            let (Some(oi), Some(ri)) = (
                index_of(&txn, body, &deleted, o),
                index_of(&txn, body, &deleted, ro),
            ) else {
                continue;
            };
            // `origin \n \n right`, with text on both sides.
            if ri != oi + 3
                || at(oi) == Some(nl)
                || at(ri) == Some(nl)
                || at(oi + 1) != Some(nl)
                || at(oi + 2) != Some(nl)
            {
                continue;
            }
            let other = if pos == oi + 1 { oi + 2 } else { oi + 1 };
            if let Some(x) = id_at(&txn, other) {
                if (r.id.client, r.id.clock) > (x.client, x.clock) {
                    removes.push(pos);
                } else {
                    removes.push(other);
                }
            }
            continue;
        }
        // The place both runs were typed: after a newline or at the start.
        let start = match &r.origin {
            Some(o) => match index_of(&txn, body, &deleted, o) {
                Some(i) if at(i) == Some(nl) => i + 1,
                _ => continue,
            },
            None if r.parent.as_deref() == Some("body") => 0,
            None => continue,
        };
        // ... and before a newline or at the end.
        if let Some(ro) = &r.right_origin {
            match index_of(&txn, body, &deleted, ro) {
                Some(i) if at(i) == Some(nl) => {}
                _ => continue,
            }
        }
        if pos <= start || text_r.starts_with('\n') {
            continue;
        }
        // Text between the place and this run: a run typed there at the
        // same time, unless it was typed knowing this one.
        if at(pos - 1) == Some(nl) {
            continue;
        }
        if let Some(left) = id_at(&txn, pos - 1)
            && blocks.iter().any(|b| {
                b.right_origin == Some(r.id)
                    && b.id.client == left.client
                    && b.id.clock <= left.clock
            })
        {
            continue;
        }
        inserts.push(pos);
    }
    if inserts.is_empty() && removes.is_empty() {
        return false;
    }
    let mut edits: Vec<(usize, bool)> = inserts
        .into_iter()
        .map(|p| (p, true))
        .chain(removes.into_iter().map(|p| (p, false)))
        .collect();
    edits.sort();
    edits.dedup();
    for (p, insert) in edits.into_iter().rev() {
        if insert {
            body.insert(&mut txn, p as u32, "\n");
        } else {
            body.remove_range(&mut txn, p as u32, 1);
        }
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;
    use yrs::updates::decoder::Decode;
    use yrs::{OffsetKind, Options, Update};

    fn doc(client: u64) -> (Doc, TextRef) {
        let doc = Doc::with_options(Options {
            client_id: yrs::block::ClientID::new(client),
            offset_kind: OffsetKind::Utf16,
            ..Options::default()
        });
        let body = doc.get_or_insert_text("body");
        (doc, body)
    }

    fn full(doc: &Doc) -> Vec<u8> {
        doc.transact()
            .encode_state_as_update_v1(&StateVector::default())
    }

    /// Applies `update` to `doc` as a remote update and repairs.
    fn receive(doc: &Doc, body: &TextRef, update: &[u8]) -> bool {
        let before = doc.transact().state_vector();
        doc.transact_mut_with(origin::REMOTE)
            .apply_update(Update::decode_v1(update).unwrap())
            .unwrap();
        separate_joined_lines(doc, body, update, &before)
    }

    fn text(doc: &Doc, body: &TextRef) -> String {
        body.get_string(&doc.transact())
    }

    fn base(client: u64, other: &Doc) -> (Doc, TextRef) {
        let (d, b) = doc(client);
        d.transact_mut()
            .apply_update(Update::decode_v1(&full(other)).unwrap())
            .unwrap();
        (d, b)
    }

    #[test]
    fn two_lines_at_the_end_get_a_newline() {
        let (a, ab) = doc(10);
        ab.insert(&mut a.transact_mut(), 0, "# Day\n\n## Tasks\n");
        let (b, bb) = base(20, &a);
        let len = ab.len(&a.transact());
        ab.insert(&mut a.transact_mut(), len, "- from the iPad");
        bb.insert(&mut b.transact_mut(), len, "- from the phone");
        let to_b = full(&a);
        let to_a = full(&b);
        let fixed_a = receive(&a, &ab, &to_a);
        let fixed_b = receive(&b, &bb, &to_b);
        // Exactly one of them sees the joint.
        assert!(fixed_a ^ fixed_b);
        // Their repairs meet.
        let ua = full(&a);
        let ub = full(&b);
        receive(&a, &ab, &ub);
        receive(&b, &bb, &ua);
        let ta = text(&a, &ab);
        assert_eq!(ta, text(&b, &bb));
        assert!(ta.contains("- from the iPad\n") || ta.contains("- from the phone\n"));
        assert_eq!(ta.lines().count(), 5, "{ta}");
        assert!(ta.starts_with("# Day\n\n## Tasks\n- from the "), "{ta}");
    }

    #[test]
    fn a_third_device_does_not_double_the_newline() {
        let (a, ab) = doc(10);
        ab.insert(&mut a.transact_mut(), 0, "Top\n");
        let (b, bb) = base(20, &a);
        let (c, cb) = base(30, &a);
        ab.insert(&mut a.transact_mut(), 4, "one");
        bb.insert(&mut b.transact_mut(), 4, "two");
        let ua = full(&a);
        let ub = full(&b);
        // A and B both get both; whoever repairs, C gets the same runs and
        // repairs too.
        let by_a = receive(&a, &ab, &ub);
        let by_b = receive(&b, &bb, &ua);
        assert!(!receive(&c, &cb, &ua));
        // C repairs as well: two repairs now exist.
        assert!(receive(&c, &cb, &ub));
        assert!(by_a ^ by_b);
        for _ in 0..2 {
            let (fa, fb, fc) = (full(&a), full(&b), full(&c));
            for (d, t) in [(&a, &ab), (&b, &bb), (&c, &cb)] {
                for u in [&fa, &fb, &fc] {
                    receive(d, t, u);
                }
            }
        }
        let t = text(&a, &ab);
        assert_eq!(t, text(&b, &bb));
        assert_eq!(t, text(&c, &cb));
        assert_eq!(t.matches('\n').count(), 2, "{t:?}");
    }

    #[test]
    fn edits_inside_a_line_are_left_alone() {
        // Both type at the start of an existing line: not new lines.
        let (a, ab) = doc(10);
        ab.insert(&mut a.transact_mut(), 0, "Top\nfoo\n");
        let (b, bb) = base(20, &a);
        ab.insert(&mut a.transact_mut(), 4, "x ");
        bb.insert(&mut b.transact_mut(), 4, "y ");
        assert!(!receive(&a, &ab, &full(&b)));
        assert!(!receive(&b, &bb, &full(&a)));
        // Appending to a line seen on both: no joint either.
        let (a, ab) = doc(10);
        ab.insert(&mut a.transact_mut(), 0, "Top\nfoo");
        let (b, bb) = base(20, &a);
        bb.insert(&mut b.transact_mut(), 7, " bar");
        assert!(!receive(&a, &ab, &full(&b)));
        assert_eq!(text(&a, &ab), "Top\nfoo bar");
        // Typing before a line one has seen: no joint.
        let (a, ab) = doc(10);
        ab.insert(&mut a.transact_mut(), 0, "Top\n");
        let (b, bb) = base(20, &a);
        ab.insert(&mut a.transact_mut(), 4, "line");
        receive(&b, &bb, &full(&a));
        bb.insert(&mut b.transact_mut(), 4, "pre ");
        assert!(!receive(&a, &ab, &full(&b)));
        assert_eq!(text(&a, &ab), "Top\npre line");
        // A full state sent again changes nothing.
        assert!(!receive(&a, &ab, &full(&b)));
    }
}
