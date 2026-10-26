// SPDX-License-Identifier: GPL-3.0-or-later

//! Text helpers shared by the library, the index and the Markdown code:
//! NFC normalization, search folding, natural sort, percent encoding and
//! UTF-16 offsets.

use std::cmp::Ordering;

use unicode_normalization::char::is_combining_mark;
use unicode_normalization::{UnicodeNormalization, is_nfc};

/// The NFC form of `s`. File names and item paths are compared and stored
/// in this form.
pub fn nfc(s: &str) -> String {
    if is_nfc(s) {
        s.to_owned()
    } else {
        s.nfc().collect()
    }
}

/// Folds one character for search and sorting, pushing the result to `out`.
///
/// Compatibility decomposition (so ligatures and full-width forms match),
/// combining marks removed (so "cafe" finds "café" and Arabic harakat do
/// not matter), lowercase, and the Arabic letter variants mapped to one
/// form: alef with hamza or madda to alef, alef maksura to yeh, teh marbuta
/// to heh. Tatweel is dropped.
fn fold_char(c: char, out: &mut impl FnMut(char)) {
    if c.is_ascii() {
        out(c.to_ascii_lowercase());
        return;
    }
    for d in std::iter::once(c).nfkd() {
        if is_combining_mark(d) || d == '\u{0640}' {
            continue;
        }
        let d = match d {
            '\u{0622}' | '\u{0623}' | '\u{0625}' | '\u{0671}' => '\u{0627}',
            '\u{0649}' => '\u{064A}',
            '\u{0629}' => '\u{0647}',
            _ => d,
        };
        for l in d.to_lowercase() {
            out(l);
        }
    }
}

/// Folds `s` for search and sorting (see [`fold_char`]).
pub fn fold(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        fold_char(c, &mut |f| out.push(f));
    }
    out
}

/// Folds `s` and returns, for every byte of the folded string, the byte
/// offset in `s` of the character it came from. One extra entry at the end
/// maps the folded length to `s.len()`.
pub fn fold_with_map(s: &str) -> (String, Vec<usize>) {
    let mut out = String::with_capacity(s.len());
    let mut map = Vec::with_capacity(s.len() + 1);
    for (i, c) in s.char_indices() {
        fold_char(c, &mut |f| {
            out.push(f);
            map.extend(std::iter::repeat_n(i, f.len_utf8()));
        });
    }
    map.push(s.len());
    (out, map)
}

/// The value of a decimal digit in any of the scripts the apps support
/// (ASCII, Arabic-Indic and extended Arabic-Indic).
fn digit_value(c: char) -> Option<u32> {
    match c {
        '0'..='9' => Some(c as u32 - '0' as u32),
        '\u{0660}'..='\u{0669}' => Some(c as u32 - 0x0660),
        '\u{06F0}'..='\u{06F9}' => Some(c as u32 - 0x06F0),
        _ => None,
    }
}

/// Compares two names the way people expect: case- and accent-insensitive,
/// with runs of digits compared by value, so "Lesson 2" comes before
/// "Lesson 10". Names equal after folding fall back to plain code point
/// order, so the result is a total order.
pub fn natural_cmp(a: &str, b: &str) -> Ordering {
    let fa: Vec<char> = fold(a).chars().collect();
    let fb: Vec<char> = fold(b).chars().collect();
    let (mut i, mut j) = (0, 0);
    while i < fa.len() && j < fb.len() {
        match (digit_value(fa[i]), digit_value(fb[j])) {
            (Some(_), Some(_)) => {
                let start_i = i;
                let start_j = j;
                while i < fa.len() && digit_value(fa[i]).is_some() {
                    i += 1;
                }
                while j < fb.len() && digit_value(fb[j]).is_some() {
                    j += 1;
                }
                let da: Vec<u32> = fa[start_i..i]
                    .iter()
                    .filter_map(|&c| digit_value(c))
                    .collect();
                let db: Vec<u32> = fb[start_j..j]
                    .iter()
                    .filter_map(|&c| digit_value(c))
                    .collect();
                let ta = trim_zeros(&da);
                let tb = trim_zeros(&db);
                let ord = ta.len().cmp(&tb.len()).then_with(|| ta.cmp(tb));
                if ord != Ordering::Equal {
                    return ord;
                }
                // "02" after "2", so equal numbers still sort the same way
                // every time.
                let ord = da.len().cmp(&db.len());
                if ord != Ordering::Equal {
                    return ord;
                }
            }
            _ => {
                let ord = fa[i].cmp(&fb[j]);
                if ord != Ordering::Equal {
                    return ord;
                }
                i += 1;
                j += 1;
            }
        }
    }
    (fa.len() - i).cmp(&(fb.len() - j)).then_with(|| a.cmp(b))
}

fn trim_zeros(digits: &[u32]) -> &[u32] {
    let first = digits.iter().position(|&d| d != 0).unwrap_or(digits.len());
    &digits[first..]
}

/// Percent-encodes everything except unreserved characters and the bytes
/// listed in `keep`.
pub fn percent_encode(s: &str, keep: &[u8]) -> String {
    let mut out = String::with_capacity(s.len());
    for &b in s.as_bytes() {
        if b.is_ascii_alphanumeric() || b"-._~".contains(&b) || keep.contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

/// Decodes `%XX` sequences. Invalid sequences and invalid UTF-8 are kept as
/// they are.
pub fn percent_decode(s: &str) -> String {
    if !s.contains('%') {
        return s.to_owned();
    }
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && i + 2 < bytes.len()
            && let (Some(h), Some(l)) = (hex(bytes[i + 1]), hex(bytes[i + 2]))
        {
            out.push(h * 16 + l);
            i += 3;
            continue;
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8(out).unwrap_or_else(|_| s.to_owned())
}

fn hex(b: u8) -> Option<u8> {
    match b {
        b'0'..=b'9' => Some(b - b'0'),
        b'a'..=b'f' => Some(b - b'a' + 10),
        b'A'..=b'F' => Some(b - b'A' + 10),
        _ => None,
    }
}

/// Byte offset to UTF-16 offset for every byte boundary of `text`.
pub(crate) struct Utf16Map {
    /// `units[i]` is the UTF-16 offset of byte `i`; one entry per byte plus
    /// one for the end.
    units: Vec<u32>,
}

impl Utf16Map {
    pub fn new(text: &str) -> Self {
        let mut units = Vec::with_capacity(text.len() + 1);
        let mut u = 0u32;
        for c in text.chars() {
            let n = c.len_utf8();
            units.extend(std::iter::repeat_n(u, n));
            u += c.len_utf16() as u32;
        }
        units.push(u);
        Utf16Map { units }
    }

    /// UTF-16 offset of byte offset `byte` (clamped to the text).
    pub fn at(&self, byte: usize) -> u32 {
        self.units[byte.min(self.units.len() - 1)]
    }
}

/// Converts a UTF-16 offset to a byte offset in `text`, or `None` when it
/// is outside the text or inside a surrogate pair.
pub(crate) fn utf16_to_byte(text: &str, offset: u32) -> Option<usize> {
    let mut u = 0u32;
    for (i, c) in text.char_indices() {
        if u == offset {
            return Some(i);
        }
        u += c.len_utf16() as u32;
        if u > offset {
            return None;
        }
    }
    (u == offset).then_some(text.len())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn folding() {
        assert_eq!(fold("Café"), "cafe");
        assert_eq!(fold("ÉCOLE"), "ecole");
        assert_eq!(fold("\u{0133}s"), "ijs");
        assert_eq!(fold("مَدْرَسَة"), "مدرسه");
        assert_eq!(fold("أحمد"), "احمد");
        assert_eq!(fold("مـــدرسة"), "مدرسه");
        assert_eq!(fold("على"), "علي");
        let (f, map) = fold_with_map("aé😀b");
        assert_eq!(f, "ae😀b");
        assert_eq!(map[1], 1);
        assert_eq!(map[2], 3);
        assert_eq!(map[f.len() - 1], 7);
        assert_eq!(*map.last().unwrap(), "aé😀b".len());
    }

    #[test]
    fn natural_order() {
        let mut names = vec![
            "Lesson 10",
            "lesson 2",
            "Lesson 1",
            "École",
            "apple",
            "Zebra",
            "file02",
            "file2",
            "file1",
        ];
        names.sort_by(|a, b| natural_cmp(a, b));
        assert_eq!(
            names,
            [
                "apple",
                "École",
                "file1",
                "file2",
                "file02",
                "Lesson 1",
                "lesson 2",
                "Lesson 10",
                "Zebra"
            ]
        );
        assert_eq!(natural_cmp("درس ٢", "درس ١٠"), Ordering::Less);
        assert_eq!(natural_cmp("a", "A"), "a".cmp("A"));
    }

    #[test]
    fn percent() {
        assert_eq!(percent_encode("My note.md", b"/"), "My%20note.md");
        assert_eq!(percent_decode("My%20note.md"), "My note.md");
        assert_eq!(percent_decode("100%"), "100%");
        assert_eq!(percent_decode("%D8%A7"), "ا");
        assert_eq!(percent_encode("a/b c", b"/"), "a/b%20c");
    }

    #[test]
    fn utf16() {
        let text = "aé😀b";
        let map = Utf16Map::new(text);
        assert_eq!(map.at(0), 0);
        assert_eq!(map.at(1), 1);
        assert_eq!(map.at(3), 2);
        assert_eq!(map.at(7), 4);
        assert_eq!(map.at(8), 5);
        assert_eq!(utf16_to_byte(text, 4), Some(7));
        assert_eq!(utf16_to_byte(text, 3), None);
        assert_eq!(utf16_to_byte(text, 5), Some(8));
        assert_eq!(utf16_to_byte(text, 6), None);
    }
}
