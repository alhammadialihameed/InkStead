// SPDX-License-Identifier: GPL-3.0-or-later

//! A slide split is a note property, independent of presentation preferences.

use super::{break_ranges, nonempty};
use crate::doc::note::diff_utf16;
use crate::markdown::{Lines, parse_body, patch, props};
use crate::merge::Edit;
use comrak::Arena;
use comrak::nodes::NodeValue;
use std::ops::Range;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum SlideSplit {
    #[default]
    Breaks,
    HeadingOne,
    HeadingTwo,
    Scroll,
}

impl SlideSplit {
    fn name(self) -> &'static str {
        match self {
            Self::Breaks => "breaks",
            Self::HeadingOne => "h1",
            Self::HeadingTwo => "h2",
            Self::Scroll => "scroll",
        }
    }

    fn from_name(name: &str) -> Option<Self> {
        [
            Self::Breaks,
            Self::HeadingOne,
            Self::HeadingTwo,
            Self::Scroll,
        ]
        .into_iter()
        .find(|mode| mode.name() == name)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SlideSplitInfo {
    pub selected: SlideSplit,
    pub breaks: u32,
    pub heading_one: u32,
    pub heading_two: u32,
    pub scroll: u32,
}

/// Missing or unrecognized values retain the historical Obsidian split.
pub fn slide_split(text: &str) -> SlideSplit {
    props::front_matter_json(text)
        .get("slides")
        .and_then(|v| v.as_str())
        .and_then(SlideSplit::from_name)
        .unwrap_or_default()
}

fn heading_starts(text: &str) -> [Vec<usize>; 2] {
    let arena = Arena::new();
    let (body, root) = parse_body(&arena, text);
    let lines = Lines::new(&text[body..]);
    let mut starts = [Vec::new(), Vec::new()];
    // Only document children count. Nested headings belong to their container.
    for node in root.children() {
        let data = node.data();
        if let NodeValue::Heading(h) = &data.value
            && matches!(h.level, 1 | 2)
        {
            starts[usize::from(h.level - 1)]
                .push(body + lines.line_start(data.sourcepos.start.line.saturating_sub(1)));
        }
    }
    starts
}

// Keep nonempty introductory text, and keep each heading on the slide it introduces.
fn sections(text: &str, body: usize, starts: &[usize]) -> Vec<Range<usize>> {
    let mut start = body;
    let mut parts = Vec::new();
    for end in starts.iter().copied().chain(std::iter::once(text.len())) {
        if end > start {
            parts.push(start..end);
            start = end;
        }
    }
    nonempty(text, parts)
}

pub(super) fn ranges(text: &str, mode: SlideSplit) -> Vec<Range<usize>> {
    let body = props::front_matter(text).map_or(0, |(_, b)| b.end);
    match mode {
        SlideSplit::Breaks => break_ranges(text, body),
        SlideSplit::Scroll => sections(text, body, &[]),
        SlideSplit::HeadingOne => sections(text, body, &heading_starts(text)[0]),
        SlideSplit::HeadingTwo => sections(text, body, &heading_starts(text)[1]),
    }
}

/// All counts come from the same ranges used for rendering. Parse headings once.
pub fn slide_split_info(text: &str) -> SlideSplitInfo {
    let body = props::front_matter(text).map_or(0, |(_, b)| b.end);
    let [one, two] = heading_starts(text);
    SlideSplitInfo {
        selected: slide_split(text),
        breaks: break_ranges(text, body).len() as u32,
        heading_one: sections(text, body, &one).len() as u32,
        heading_two: sections(text, body, &two).len() as u32,
        scroll: sections(text, body, &[]).len() as u32,
    }
}

/// Return a minimal edit, or None for unknown values or ambiguous YAML.
/// Only replace an existing scalar token, retaining its quotes and comments.
pub fn slide_split_patch(text: &str, mode: SlideSplit) -> Option<Edit> {
    let value = mode.name();
    let mut updated = None;
    let mut expected = props::front_matter_json(text);
    if let Some((range, _)) = props::front_matter(text) {
        let yaml = &text[range.clone()];
        let map = &expected;
        let keys = patch::key_spans(yaml);
        let mut keys = keys.iter().filter(|(k, _)| k == "slides");
        if let Some((_, span)) = keys.next() {
            if keys.next().is_some() {
                return None;
            }
            let old = map.get("slides")?.as_str()?;
            SlideSplit::from_name(old)?;
            let raw = &yaml[span.clone()];
            let (_, rest) = raw.split_once(':')?;
            let token = rest.trim_start_matches([' ', '\t']);
            let quote = usize::from(token.starts_with(['\'', '"']));
            let offset = range.start + span.end - token.len() + quote;
            let mut next = text.to_owned();
            if !token[quote..].starts_with(old) {
                return None;
            }
            next.replace_range(offset..offset + old.len(), &patch::scalar(value));
            updated = Some(next);
        } else if map.contains_key("slides")
            || (yaml
                .lines()
                .any(|l| !l.trim().is_empty() && !l.trim_start().starts_with('#'))
                && map.is_empty())
        {
            return None;
        }
    }
    let next = updated.unwrap_or_else(|| {
        patch::set_property(
            text,
            "slides",
            Some(&patch::YamlValue::Scalar(value.to_owned())),
        )
    });
    expected.insert("slides".into(), serde_json::Value::String(value.to_owned()));
    if props::front_matter_json(&next) != expected {
        return None;
    }
    let (start, len, replacement) = diff_utf16(text, &next);
    Some((start, len, replacement.to_owned()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{library::Library, merge::apply};
    use SlideSplit::*;

    const MODES: [SlideSplit; 4] = [Breaks, HeadingOne, HeadingTwo, Scroll];

    #[test]
    fn counts_and_rendered_ranges_agree_for_every_choice() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let body =
            "# افتتاح 🌱\n\n## One\nAlpha\n\n---\n\n## Two\nBeta\n\n# Next\n\n## Three\n\n# End";
        let info = slide_split_info(body);
        assert_eq!(
            info,
            SlideSplitInfo {
                selected: Breaks,
                breaks: 2,
                heading_one: 3,
                heading_two: 4,
                scroll: 1
            }
        );
        for (mode, count) in MODES.into_iter().zip([2, 3, 4, 1]) {
            let text = apply(body, &[slide_split_patch(body, mode).unwrap()]);
            assert_eq!(slide_split_info(&text).selected, mode);
            let deck = lib.slides("Talk.md", &text).unwrap();
            assert_eq!(deck.slides.len(), count);
            let units: Vec<u16> = text.encode_utf16().collect();
            for (s, r) in deck.slides.iter().zip(ranges(body, mode)) {
                let part = String::from_utf16(&units[s.start as usize..s.end as usize]).unwrap();
                assert_eq!(part, body[r]);
            }
        }
    }

    #[test]
    fn headings_inside_containers_and_code_are_not_breaks() {
        let body = "Intro\n# One\n\n> # Quote\n\n- # List\n\n```\n# Fence\n## Fence\n```\n\n    # Indented\n\n## Two\n\nTitle\n===\n";
        let info = slide_split_info(body);
        assert_eq!((info.heading_one, info.heading_two), (3, 2));
        let parts: Vec<_> = ranges(body, HeadingOne)
            .into_iter()
            .map(|r| &body[r])
            .collect();
        assert_eq!(parts[0], "Intro");
        assert!(parts[1].starts_with("# One"));
        assert_eq!(parts[2], "Title\n===");
        for text in ["", "  \n\t", "---\r\nslides: scroll\r\n---\r\n"] {
            let info = slide_split_info(text);
            assert_eq!(
                (info.breaks, info.heading_one, info.heading_two, info.scroll),
                (0, 0, 0, 0)
            );
        }
    }

    #[test]
    fn unknown_or_ambiguous_values_are_never_overwritten() {
        for yaml in [
            "slides: future",
            "slides: [h1]",
            "slides:",
            "slides: h1\nslides: h2",
            "slides: {x: 1}",
            "slides: [",
        ] {
            let text = format!("---\n{yaml}\n---\nA\n---\nB");
            assert_eq!(slide_split(&text), Breaks, "{text}");
            assert_eq!(super::super::split(&text).len(), 2);
            for mode in MODES {
                assert!(slide_split_patch(&text, mode).is_none());
            }
        }
    }

    #[test]
    fn property_edits_keep_comments_quotes_and_unrelated_yaml_byte_exact() {
        for nl in ["\n", "\r\n"] {
            for quote in ["", "'", "\""] {
                for mode in MODES {
                    let note = |v: &str| {
                        format!("---\n# before\ntitle: 🌍\n'slides' :   {quote}{v}{quote}  # shared\ntags:\n  - تجربة\n\n...\n# Title\n").replace('\n', nl)
                    };
                    let source = note("h2");
                    let patch = slide_split_patch(&source, mode).unwrap();
                    assert_eq!(apply(&source, &[patch]), note(mode.name()));
                }
            }
            for (old, expected) in [
                ("# Hello\n", "---\nslides: scroll\n---\n# Hello\n"),
                (
                    "---\n# note\n---\nBody",
                    "---\n# note\nslides: scroll\n---\nBody",
                ),
                (
                    "---\nname: α\n---\nBody",
                    "---\nname: α\nslides: scroll\n---\nBody",
                ),
                ("---\n---\nBody", "---\nslides: scroll\n---\nBody"),
            ] {
                let text = old.replace('\n', nl);
                let patch = slide_split_patch(&text, Scroll).unwrap();
                assert_eq!(apply(&text, &[patch]), expected.replace('\n', nl));
            }
        }
    }
}
