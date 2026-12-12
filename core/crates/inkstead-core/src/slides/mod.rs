// SPDX-License-Identifier: GPL-3.0-or-later

//! Slides from a note (MD-20), split the way Obsidian's Slides plugin does:
//! a line with only `---` starts a new slide; front matter and `---` inside
//! code are not breaks. Speaker notes are taken out of the slide: an
//! Obsidian comment `%% ... %%` (the form Inkstead writes), a paragraph
//! starting `Note:` (to the end of the slide), an `<aside class="notes">`
//! block, and an HTML comment.

mod choice;
pub use choice::{SlideSplit, SlideSplitInfo, slide_split, slide_split_info, slide_split_patch};

use crate::error::Result;
use crate::library::Library;
use crate::markdown::props;
use crate::text::Utf16Map;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Slide {
    /// UTF-16 range of the slide's source, without the break lines.
    pub start: u32,
    pub end: u32,
    /// The reading view of the slide (notes left out).
    pub html: String,
    /// Speaker notes as plain text.
    pub notes: String,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SlideDeck {
    /// `16:9`, `4:3`, ...
    pub aspect: String,
    pub theme: String,
    /// True for right-to-left decks (front matter `dir: rtl`, or mostly
    /// Arabic or Hebrew text).
    pub rtl: bool,
    pub slides: Vec<Slide>,
}

/// Byte ranges of the slides (front matter left out).
pub fn split(text: &str) -> Vec<std::ops::Range<usize>> {
    choice::ranges(text, slide_split(text))
}

fn break_ranges(text: &str, body_start: usize) -> Vec<std::ops::Range<usize>> {
    let mut out = Vec::new();
    let mut start = body_start;
    let mut pos = body_start;
    let mut fence: Option<(char, usize)> = None;
    for line in text[body_start..].split_inclusive('\n') {
        let t = line.trim_end_matches(['\n', '\r']);
        let trimmed = t.trim_start();
        let lead = t.len() - trimmed.len();
        if let Some(c) = trimmed.chars().next().filter(|c| *c == '`' || *c == '~') {
            let n = trimmed.len() - trimmed.trim_start_matches(c).len();
            if n >= 3 && lead < 4 {
                match fence {
                    None => fence = Some((c, n)),
                    Some((fc, fnn))
                        if fc == c
                            && n >= fnn
                            && trimmed.trim_start_matches(c).trim().is_empty() =>
                    {
                        fence = None
                    }
                    _ => {}
                }
            }
        }
        if fence.is_none() && t.trim_end() == "---" && lead == 0 {
            out.push(start..pos);
            start = pos + line.len();
        }
        pos += line.len();
    }
    out.push(start..text.len());
    nonempty(text, out)
}

fn nonempty(text: &str, out: Vec<std::ops::Range<usize>>) -> Vec<std::ops::Range<usize>> {
    // Leading and trailing blank lines do not count; empty slides go.
    out.into_iter()
        .map(|r| {
            let s = &text[r.clone()];
            let lead = s.len() - s.trim_start_matches(['\n', '\r']).len();
            let trail = s.len() - s.trim_end().len();
            r.start + lead..(r.end - trail).max(r.start + lead)
        })
        .filter(|r| !text[r.clone()].trim().is_empty())
        .collect()
}

/// Takes `%% ... %%` comments out of `slide` (not inside code fences or
/// inline code), adding their text to `notes`.
fn take_percent_notes(slide: &str, notes: &mut Vec<String>) -> String {
    let mut out = String::with_capacity(slide.len());
    let mut fence: Option<(char, usize)> = None;
    let mut open: Option<String> = None;
    for line in slide.split_inclusive('\n') {
        if open.is_none() {
            let t = line.trim_start();
            if let Some(c) = t.chars().next().filter(|c| *c == '`' || *c == '~') {
                let n = t.len() - t.trim_start_matches(c).len();
                if n >= 3 {
                    match fence {
                        None => fence = Some((c, n)),
                        Some((fc, fnn))
                            if fc == c && n >= fnn && t.trim_start_matches(c).trim().is_empty() =>
                        {
                            fence = None
                        }
                        _ => {}
                    }
                    out.push_str(line);
                    continue;
                }
            }
            if fence.is_some() {
                out.push_str(line);
                continue;
            }
        }
        let mut rest = line;
        loop {
            if let Some(note) = open.as_mut() {
                match rest.find("%%") {
                    Some(end) => {
                        note.push_str(&rest[..end]);
                        let text = note.trim().to_owned();
                        if !text.is_empty() {
                            notes.push(text);
                        }
                        open = None;
                        rest = &rest[end + 2..];
                    }
                    None => {
                        note.push_str(rest);
                        break;
                    }
                }
            } else {
                // `%%` inside inline code stays.
                let mut at = None;
                let mut in_code = false;
                let b = rest.as_bytes();
                let mut i = 0;
                while i < b.len() {
                    if b[i] == b'`' {
                        in_code = !in_code;
                    } else if !in_code && b[i] == b'%' && b.get(i + 1) == Some(&b'%') {
                        at = Some(i);
                        break;
                    }
                    i += 1;
                }
                match at {
                    Some(start) => {
                        out.push_str(&rest[..start]);
                        open = Some(String::new());
                        rest = &rest[start + 2..];
                    }
                    None => {
                        out.push_str(rest);
                        break;
                    }
                }
            }
        }
    }
    // An unclosed comment runs to the end of the slide, as in Obsidian.
    if let Some(note) = open {
        let text = note.trim().to_owned();
        if !text.is_empty() {
            notes.push(text);
        }
    }
    out
}

/// A slide's text without its notes, and the notes.
pub fn take_notes(slide: &str) -> (String, String) {
    let mut body = String::new();
    let mut notes: Vec<String> = Vec::new();
    let without_percent = take_percent_notes(slide, &mut notes);
    let mut rest = without_percent.as_str();
    // HTML comments and asides.
    loop {
        let c = rest.find("<!--");
        let a = rest.to_lowercase().find("<aside class=\"notes\">");
        let (at, open, close) = match (c, a) {
            (Some(c), Some(a)) if a < c => (a, "<aside class=\"notes\">".len(), "</aside>"),
            (Some(c), _) => (c, 4, "-->"),
            (None, Some(a)) => (a, "<aside class=\"notes\">".len(), "</aside>"),
            (None, None) => break,
        };
        body.push_str(&rest[..at]);
        let after = &rest[at + open..];
        let lower = after.to_lowercase();
        match lower.find(close) {
            Some(end) => {
                notes.push(after[..end].trim().to_owned());
                rest = &after[end + close.len()..];
            }
            None => {
                notes.push(after.trim().to_owned());
                rest = "";
            }
        }
    }
    body.push_str(rest);
    // `Note:` to the end of the slide.
    let mut kept = String::new();
    let mut in_note = false;
    let mut note_text = String::new();
    let mut fence = false;
    for line in body.split_inclusive('\n') {
        let t = line.trim();
        if t.starts_with("```") || t.starts_with("~~~") {
            fence = !fence;
        }
        let lower = t.to_lowercase();
        if !fence && !in_note && (lower.starts_with("note:") || lower.starts_with("notes:")) {
            in_note = true;
            let after = t.split_once(':').map_or("", |(_, r)| r).trim();
            note_text.push_str(after);
            note_text.push('\n');
            continue;
        }
        if in_note {
            note_text.push_str(line.trim_end_matches(['\r']));
            if !line.ends_with('\n') {
                note_text.push('\n');
            }
        } else {
            kept.push_str(line);
        }
    }
    if !note_text.trim().is_empty() {
        notes.push(note_text.trim().to_owned());
    }
    (kept, notes.join("\n\n"))
}

fn is_rtl(text: &str) -> bool {
    let (mut rtl, mut ltr) = (0usize, 0usize);
    for c in text.chars() {
        match c {
            '\u{0590}'..='\u{08FF}' | '\u{FB1D}'..='\u{FDFF}' | '\u{FE70}'..='\u{FEFF}' => rtl += 1,
            c if c.is_alphabetic() => ltr += 1,
            _ => {}
        }
    }
    rtl > ltr
}

impl Library {
    /// The slides of a note's text. `aspect` and `theme` come from the
    /// front matter (`aspect`, `theme`), else `slides.aspect` (`16:9`) and
    /// `slides.theme` (`default`).
    pub fn slides(&self, note_path: &str, text: &str) -> Result<SlideDeck> {
        let fm = props::front_matter_json(text);
        let get = |k: &str| fm.get(k).and_then(|v| v.as_str()).map(str::to_owned);
        let aspect = get("aspect")
            .or_else(|| crate::templates::setting_str(self, "slides.aspect"))
            .unwrap_or_else(|| "16:9".to_owned());
        let theme = get("theme")
            .or_else(|| crate::templates::setting_str(self, "slides.theme"))
            .unwrap_or_else(|| "default".to_owned());
        let rtl = match get("dir").as_deref() {
            Some("rtl") => true,
            Some("ltr") => false,
            _ => is_rtl(text),
        };
        let map = Utf16Map::new(text);
        let mut slides = Vec::new();
        for r in split(text) {
            let (body, notes) = take_notes(&text[r.clone()]);
            let html = self
                .markdown_html(&body, note_path)
                .unwrap_or_else(|_| crate::markdown_html_standalone(&body, note_path));
            slides.push(Slide {
                start: map.at(r.start),
                end: map.at(r.end),
                html,
                notes,
            });
        }
        Ok(SlideDeck {
            aspect,
            theme,
            rtl,
            slides,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parts(text: &str) -> Vec<&str> {
        split(text).into_iter().map(|r| &text[r]).collect()
    }

    #[test]
    fn obsidian_split() {
        let text = "---\ntheme: dark\n---\n# One\n\nText\n\n---\n\n# Two\n```md\n---\nnot a break\n---\n```\n---\n## Three\n~~~\n---\n~~~\n";
        assert_eq!(
            parts(text),
            [
                "# One\n\nText",
                "# Two\n```md\n---\nnot a break\n---\n```",
                "## Three\n~~~\n---\n~~~"
            ]
        );
        assert_eq!(parts("a\n---\n---\nb"), ["a", "b"]);
        assert_eq!(parts("only one"), ["only one"]);
        assert_eq!(parts("a\n --- \nb"), ["a\n --- \nb"]);
        assert_eq!(parts("a\r\n---\r\nb\r\n"), ["a", "b"]);
    }

    #[test]
    fn three_kinds_of_notes() {
        let (body, notes) = take_notes("# Title\n\nPoint\n\nNote: say hello\nand smile\n");
        assert_eq!(body, "# Title\n\nPoint\n\n");
        assert_eq!(notes, "say hello\nand smile");
        let (body, notes) = take_notes("# T\n<aside class=\"notes\">Remember X</aside>\nEnd\n");
        assert_eq!(body, "# T\n\nEnd\n");
        assert_eq!(notes, "Remember X");
        let (body, notes) = take_notes("# T\n<!-- presenter: slow down -->\n");
        assert_eq!(body, "# T\n\n");
        assert_eq!(notes, "presenter: slow down");
    }

    #[test]
    fn percent_comments_are_notes() {
        let (body, notes) = take_notes("# T\n\nPoint %%say it slowly%%\n");
        assert_eq!(body, "# T\n\nPoint \n");
        assert_eq!(notes, "say it slowly");
        let (body, notes) = take_notes("# T\n%%\nFirst line\nsecond\n%%\nEnd\n");
        assert_eq!(body, "# T\n\nEnd\n");
        assert_eq!(notes, "First line\nsecond");
        // Code keeps its %%; an unclosed comment runs to the end.
        let (body, notes) =
            take_notes("`100%%` ok\n```\n%% not a note %%\n```\nText\n%% open\nmore\n");
        assert_eq!(body, "`100%%` ok\n```\n%% not a note %%\n```\nText\n");
        assert_eq!(notes, "open\nmore");
        // With the other forms, in order: %% first, then comments, then Note:.
        let (_, notes) = take_notes("A %%one%%\n<!-- two -->\nNote: three\n");
        assert_eq!(notes, "one\n\ntwo\n\nthree");
    }

    #[test]
    fn deck() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let text = "---\naspect: 4:3\n---\n# مرحبا\n\nنص عربي %%قل مرحبا%%\n\n---\n\n# ثانية\nNote: ملاحظة\n";
        let d = lib.slides("Deck.md", text).unwrap();
        assert_eq!(d.aspect, "4:3");
        assert_eq!(d.theme, "default");
        assert!(d.rtl);
        assert_eq!(d.slides.len(), 2);
        assert!(d.slides[0].html.contains("مرحبا"));
        assert_eq!(d.slides[0].notes, "قل مرحبا");
        assert!(!d.slides[0].html.contains("قل مرحبا"));
        assert_eq!(d.slides[1].notes, "ملاحظة");
        assert!(!d.slides[1].html.contains("ملاحظة"));
        let units: Vec<u16> = text.encode_utf16().collect();
        let first =
            String::from_utf16(&units[d.slides[0].start as usize..d.slides[0].end as usize])
                .unwrap();
        assert_eq!(first, "# مرحبا\n\nنص عربي %%قل مرحبا%%");
    }
}
