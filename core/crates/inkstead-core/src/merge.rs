// SPDX-License-Identifier: GPL-3.0-or-later

//! Text diffs and the three-way merge of a note changed outside Inkstead
//! (SYN-02). Edits are `(start, len, text)` with UTF-16 offsets, as the
//! notes use them.

use std::time::{Duration, Instant};

use similar::{Algorithm, DiffOp, capture_diff_slices_deadline};

/// A replacement: UTF-16 start and length in the old text, and new text.
pub type Edit = (u32, u32, String);

/// Longest a character diff may take before it settles for a coarser one.
const DIFF_TIME: Duration = Duration::from_secs(2);

fn utf16_offsets(chars: &[char]) -> Vec<u32> {
    let mut out = Vec::with_capacity(chars.len() + 1);
    let mut at = 0u32;
    out.push(0);
    for c in chars {
        at += c.len_utf16() as u32;
        out.push(at);
    }
    out
}

/// Character-level diff ops between two texts (indexes in chars).
fn char_ops(old: &[char], new: &[char]) -> Vec<DiffOp> {
    // Common prefix and suffix first: most edits are small.
    let prefix = old.iter().zip(new).take_while(|(a, b)| a == b).count();
    let suffix = old[prefix..]
        .iter()
        .rev()
        .zip(new[prefix..].iter().rev())
        .take_while(|(a, b)| a == b)
        .count();
    let old_mid = &old[prefix..old.len() - suffix];
    let new_mid = &new[prefix..new.len() - suffix];
    let mut ops = Vec::new();
    if prefix > 0 {
        ops.push(DiffOp::Equal {
            old_index: 0,
            new_index: 0,
            len: prefix,
        });
    }
    let deadline = Instant::now() + DIFF_TIME;
    for op in capture_diff_slices_deadline(Algorithm::Myers, old_mid, new_mid, Some(deadline)) {
        ops.push(match op {
            DiffOp::Equal {
                old_index,
                new_index,
                len,
            } => DiffOp::Equal {
                old_index: old_index + prefix,
                new_index: new_index + prefix,
                len,
            },
            DiffOp::Delete {
                old_index,
                old_len,
                new_index,
            } => DiffOp::Delete {
                old_index: old_index + prefix,
                old_len,
                new_index: new_index + prefix,
            },
            DiffOp::Insert {
                old_index,
                new_index,
                new_len,
            } => DiffOp::Insert {
                old_index: old_index + prefix,
                new_index: new_index + prefix,
                new_len,
            },
            DiffOp::Replace {
                old_index,
                old_len,
                new_index,
                new_len,
            } => DiffOp::Replace {
                old_index: old_index + prefix,
                old_len,
                new_index: new_index + prefix,
                new_len,
            },
        });
    }
    if suffix > 0 {
        ops.push(DiffOp::Equal {
            old_index: old.len() - suffix,
            new_index: new.len() - suffix,
            len: suffix,
        });
    }
    ops
}

/// Replacements in char indexes of `old`: (start, end, new text).
fn char_replacements(old: &[char], new: &[char]) -> Vec<(usize, usize, String)> {
    let mut out: Vec<(usize, usize, String)> = Vec::new();
    for op in char_ops(old, new) {
        let (tag, o, n) = op.as_tag_tuple();
        if tag == similar::DiffTag::Equal {
            continue;
        }
        let text: String = new[n].iter().collect();
        // Join with a directly preceding change.
        if let Some(last) = out.last_mut()
            && last.1 == o.start
        {
            last.1 = o.end;
            last.2.push_str(&text);
            continue;
        }
        out.push((o.start, o.end, text));
    }
    out
}

/// The edits that turn `old` into `new`, against `old` (not overlapping, in
/// order). Small, so a cursor elsewhere in the text stays put.
pub fn diff(old: &str, new: &str) -> Vec<Edit> {
    let old_chars: Vec<char> = old.chars().collect();
    let new_chars: Vec<char> = new.chars().collect();
    let units = utf16_offsets(&old_chars);
    char_replacements(&old_chars, &new_chars)
        .into_iter()
        .map(|(s, e, text)| (units[s], units[e] - units[s], text))
        .collect()
}

/// The same edits as [`diff`], each against the text as it is after the
/// edits before it, so they can be applied one after the other.
pub fn diff_sequential(old: &str, new: &str) -> Vec<Edit> {
    let mut shift: i64 = 0;
    diff(old, new)
        .into_iter()
        .map(|(start, len, text)| {
            let at = (i64::from(start) + shift) as u32;
            shift += text.encode_utf16().count() as i64 - i64::from(len);
            (at, len, text)
        })
        .collect()
}

/// Three-way merge: the changes from `base` to `external` (a file edited
/// outside Inkstead), as edits against `internal` (the note now, which may
/// have its own changes since `base`). Both sets of changes survive. Where
/// both changed the same text, the internal text stays and the external
/// text is inserted in front of it.
pub fn three_way(base: &str, external: &str, internal: &str) -> Vec<Edit> {
    // The file already holds the note as it is (written by the core just
    // now): nothing to take in. Merging would insert the change twice.
    if external == internal {
        return Vec::new();
    }
    if internal == base {
        return diff(base, external);
    }
    let base_chars: Vec<char> = base.chars().collect();
    let ext_chars: Vec<char> = external.chars().collect();
    let int_chars: Vec<char> = internal.chars().collect();
    let int_units = utf16_offsets(&int_chars);
    // Where each base position (0..=len) is in the internal text, and
    // whether the base text just after it is unchanged there.
    let mut map = vec![0usize; base_chars.len() + 1];
    let mut kept = vec![false; base_chars.len() + 1];
    for op in char_ops(&base_chars, &int_chars) {
        let (tag, o, n) = op.as_tag_tuple();
        match tag {
            similar::DiffTag::Equal => {
                for k in 0..o.len() {
                    map[o.start + k] = n.start + k;
                    kept[o.start + k] = true;
                }
                map[o.end] = n.end;
            }
            _ => {
                for k in o.clone() {
                    map[k] = n.start;
                }
                map[o.end] = n.end;
            }
        }
    }
    let mut edits = Vec::new();
    for (s, e, text) in char_replacements(&base_chars, &ext_chars) {
        let untouched = (s..e).all(|k| kept[k]) && (s == e || map[e - 1] + 1 == map[e]);
        let start = map[s];
        if untouched {
            let end = if s == e { start } else { map[e] };
            edits.push((int_units[start], int_units[end] - int_units[start], text));
        } else if !text.is_empty() {
            edits.push((int_units[start], 0, text));
        }
    }
    // Two edits at the same place: keep them in order, never overlapping.
    edits.sort_by_key(|e| e.0);
    let mut out: Vec<Edit> = Vec::with_capacity(edits.len());
    for e in edits {
        if let Some(last) = out.last_mut()
            && e.0 < last.0 + last.1
        {
            last.2.push_str(&e.2);
            continue;
        }
        out.push(e);
    }
    out
}

/// Applies edits made by [`diff`] or [`three_way`] (against `text`).
pub fn apply(text: &str, edits: &[Edit]) -> String {
    let units: Vec<u16> = text.encode_utf16().collect();
    let mut out: Vec<u16> = Vec::with_capacity(units.len());
    let mut at = 0usize;
    for (start, len, new) in edits {
        let start = (*start as usize).min(units.len());
        out.extend_from_slice(&units[at.min(start)..start]);
        out.extend(new.encode_utf16());
        at = (start + *len as usize).min(units.len());
    }
    out.extend_from_slice(&units[at.min(units.len())..]);
    String::from_utf16_lossy(&out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn diffs_apply() {
        for (a, b) in [
            ("hello world", "hello brave new world"),
            ("abc", ""),
            ("", "xyz"),
            ("a😀b c", "a😃b d"),
            ("same", "same"),
        ] {
            assert_eq!(apply(a, &diff(a, b)), b);
            let mut text = a.to_owned();
            for (start, len, new) in diff_sequential(a, b) {
                text = apply(&text, &[(start, len, new)]);
            }
            assert_eq!(text, b);
        }
    }

    #[test]
    fn three_way_keeps_both_sides() {
        let base = "# Plan\n\nOne\n\nTwo\n\nThree\n";
        let external = "# Plan\n\nOne, edited outside\n\nTwo\n\nThree\n";
        let internal = "# Plan\n\nOne\n\nTwo\n\nThree, edited inside\n";
        let merged = apply(internal, &three_way(base, external, internal));
        assert_eq!(
            merged,
            "# Plan\n\nOne, edited outside\n\nTwo\n\nThree, edited inside\n"
        );
        // Unchanged internal text: the external version wins.
        assert_eq!(apply(base, &three_way(base, external, base)), external);
        // Both changed the same word: both texts stay.
        let merged = apply("a XX c", &three_way("a b c", "a YY c", "a XX c"));
        assert!(merged.contains("XX") && merged.contains("YY"));
        // Deleted outside, kept inside where inside did not touch it.
        let merged = apply(
            "one two three!",
            &three_way("one two three", "one three", "one two three!"),
        );
        assert_eq!(merged, "one three!");
        // The file already is the note: no edits (not the change twice).
        assert!(three_way(base, internal, internal).is_empty());
    }
}
