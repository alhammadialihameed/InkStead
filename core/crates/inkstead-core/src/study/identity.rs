// SPDX-License-Identifier: GPL-3.0-or-later

//! Card identity (LRN-03). Every card block of a note has an id `c_…` in
//! the note's card table, anchored at the block's start. Edits made in
//! Inkstead move the anchor along with the text. After edits outside
//! Inkstead, a block without an anchor of its own takes the id of a lost
//! one with the same question, or one more than 80% alike. Nothing is
//! written into the Markdown.
//!
//! A new id is derived from the note, the question and how many blocks
//! before it have the same question, so two devices that find the same new
//! card give it the same id.

use std::collections::HashSet;

use crate::doc::note::CardAnchor;

/// What [`assign`] needs of a block.
pub(crate) struct BlockKey<'a> {
    /// UTF-16 range of the block in the note.
    pub start: u32,
    pub end: u32,
    pub question: &'a str,
}

/// The result for one block.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Assigned {
    pub id: String,
    /// Other ids that point at the same block (two devices gave it one at
    /// the same time); their history is the block's too.
    pub aliases: Vec<String>,
    /// True when the id is new and must be added to the card table.
    pub new: bool,
}

/// Similarity of two strings, 0 to 1, by characters.
pub(crate) fn similarity(a: &str, b: &str) -> f64 {
    if a == b {
        return 1.0;
    }
    if a.is_empty() || b.is_empty() {
        return 0.0;
    }
    similar::TextDiff::configure()
        .algorithm(similar::Algorithm::Myers)
        .timeout(std::time::Duration::from_millis(20))
        .diff_chars(a, b)
        .ratio() as f64
}

/// A new card id for a note's block.
pub(crate) fn new_id(doc: &str, question: &str, occurrence: usize) -> String {
    let mut h = blake3::Hasher::new();
    h.update(doc.as_bytes());
    h.update(b"\0");
    h.update(question.trim().as_bytes());
    h.update(b"\0");
    h.update(&(occurrence as u64).to_le_bytes());
    let bytes = h.finalize();
    let mut n = [0u8; 16];
    n.copy_from_slice(&bytes.as_bytes()[..16]);
    format!("c_{}", ulid::Ulid::from(u128::from_be_bytes(n)))
}

/// Gives every block an id from `anchors`, or a new one. `doc` is the
/// note's document id.
pub(crate) fn assign(doc: &str, blocks: &[BlockKey<'_>], anchors: &[CardAnchor]) -> Vec<Assigned> {
    let mut used: HashSet<usize> = HashSet::new();
    let mut out: Vec<Option<Assigned>> = vec![None; blocks.len()];
    // 1. Anchors inside a block: the one at its start (or with the same
    // question) is its id; more of them with the same question are
    // aliases.
    for (b, block) in blocks.iter().enumerate() {
        let mut inside: Vec<usize> = anchors
            .iter()
            .enumerate()
            .filter(|(i, a)| {
                !used.contains(i)
                    && a.at
                        .is_some_and(|at| at >= block.start && at < block.end.max(block.start + 1))
            })
            .map(|(i, _)| i)
            .collect();
        if inside.is_empty() {
            continue;
        }
        let score = |i: &usize| {
            let a = &anchors[*i];
            let at_start = a.at == Some(block.start);
            let same = a.question.trim() == block.question.trim();
            (
                same,
                at_start,
                (similarity(&a.question, block.question) * 1000.0) as i64,
            )
        };
        inside.sort_by(|x, y| {
            score(y)
                .cmp(&score(x))
                .then_with(|| anchors[*x].id.cmp(&anchors[*y].id))
        });
        let best = inside[0];
        // Another anchor with the same question at the start too is the
        // same card, given an id on another device at the same time.
        let mut aliases = Vec::new();
        for &i in &inside[1..] {
            let a = &anchors[i];
            if a.question.trim() == anchors[best].question.trim() && a.at == anchors[best].at {
                aliases.push(a.id.clone());
                used.insert(i);
            }
        }
        // The lowest id stays the card's id on every device.
        let mut ids: Vec<String> = aliases.clone();
        ids.push(anchors[best].id.clone());
        ids.sort();
        let id = ids.remove(0);
        used.insert(best);
        out[b] = Some(Assigned {
            id,
            aliases: ids,
            new: false,
        });
    }
    // 2. Blocks without an anchor: a lost anchor with the same question,
    // else the most alike one above 80%.
    for (b, block) in blocks.iter().enumerate() {
        if out[b].is_some() {
            continue;
        }
        let free = |i: &usize| !used.contains(i);
        let exact = (0..anchors.len())
            .filter(free)
            .find(|&i| anchors[i].question.trim() == block.question.trim());
        let found = exact.or_else(|| {
            (0..anchors.len())
                .filter(free)
                .map(|i| (i, similarity(&anchors[i].question, block.question)))
                .filter(|(_, s)| *s > 0.8)
                .max_by(|a, b| {
                    a.1.partial_cmp(&b.1)
                        .unwrap_or(std::cmp::Ordering::Equal)
                        .then_with(|| {
                            let d = |i: usize| {
                                anchors[i]
                                    .at
                                    .map_or(u32::MAX, |at| at.abs_diff(block.start))
                            };
                            d(b.0).cmp(&d(a.0))
                        })
                })
                .map(|(i, _)| i)
        });
        if let Some(i) = found {
            used.insert(i);
            out[b] = Some(Assigned {
                id: anchors[i].id.clone(),
                aliases: Vec::new(),
                new: true,
            });
        }
    }
    // 3. New ids.
    let taken: HashSet<String> = anchors.iter().map(|a| a.id.clone()).collect();
    let mut given: HashSet<String> = out.iter().flatten().map(|a| a.id.clone()).collect();
    for b in 0..blocks.len() {
        if out[b].is_some() {
            continue;
        }
        let q = blocks[b].question.trim();
        let mut occurrence = blocks[..b]
            .iter()
            .filter(|o| o.question.trim() == q)
            .count();
        let mut id = new_id(doc, q, occurrence);
        while taken.contains(&id) || given.contains(&id) {
            occurrence += 1;
            id = new_id(doc, q, occurrence);
        }
        given.insert(id.clone());
        out[b] = Some(Assigned {
            id,
            aliases: Vec::new(),
            new: true,
        });
    }
    out.into_iter().flatten().collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn anchor(id: &str, at: Option<u32>, q: &str) -> CardAnchor {
        CardAnchor {
            id: id.into(),
            at,
            question: q.into(),
            source: None,
        }
    }

    #[test]
    fn keeps_ids_and_finds_moved_cards() {
        let blocks = [
            BlockKey {
                start: 0,
                end: 10,
                question: "Powerhouse of the cell",
            },
            BlockKey {
                start: 12,
                end: 30,
                question: "What does the nucleus hold",
            },
            BlockKey {
                start: 32,
                end: 40,
                question: "Brand new",
            },
        ];
        let anchors = [
            anchor("c_A", Some(0), "Powerhouse of the cel"),
            // Lost after an outside edit, question changed a little.
            anchor("c_B", Some(200), "What does the nucleus hold?"),
            anchor("c_Z", None, "Something else entirely"),
        ];
        let got = assign("md:i-1", &blocks, &anchors);
        assert_eq!(got[0].id, "c_A");
        assert!(!got[0].new);
        assert_eq!(got[1].id, "c_B");
        assert!(got[1].new);
        assert!(got[2].id.starts_with("c_") && got[2].id.len() == 28);
        assert!(got[2].new);
        // The same new card gets the same id elsewhere.
        assert_eq!(got[2].id, assign("md:i-1", &blocks, &anchors)[2].id);
    }

    #[test]
    fn two_ids_for_one_card_become_aliases() {
        let blocks = [BlockKey {
            start: 5,
            end: 20,
            question: "Q",
        }];
        let anchors = [anchor("c_B", Some(5), "Q"), anchor("c_A", Some(5), "Q")];
        let got = assign("md:i-1", &blocks, &anchors);
        assert_eq!(got[0].id, "c_A");
        assert_eq!(got[0].aliases, ["c_B"]);
    }

    #[test]
    fn same_question_twice_gets_two_ids() {
        let blocks = [
            BlockKey {
                start: 0,
                end: 5,
                question: "Q",
            },
            BlockKey {
                start: 6,
                end: 10,
                question: "Q",
            },
        ];
        let got = assign("md:i-1", &blocks, &[]);
        assert_ne!(got[0].id, got[1].id);
    }
}
