// SPDX-License-Identifier: GPL-3.0-or-later

//! Look up, translate and search the web from a selection (UI-28): the
//! rules all three apps share. The apps do the rest with the system's own
//! dictionary, translation and browser.
//!
//! - What the selection menu offers for each kind of text.
//! - "Replace" after a translation only where the text is the person's
//!   own (Markdown, text boxes, sticky notes), never in a PDF, an ePub or
//!   recognized handwriting.
//! - The text handed to a dictionary, a translator or a search: trimmed,
//!   one line, not too long.
//! - "Search the web" in an encrypted note asks before text leaves the
//!   app.
//!
//! Privacy: look up and translate stay on the device where the platform
//! offers it; nothing is sent by Inkstead. "Search the web" hands the text
//! to the person's own browser and search engine, and asks first in an
//! encrypted note.

use crate::error::Result;
use crate::library::Library;
use crate::paths;

/// Where the selected text is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SelectionKind {
    Markdown,
    TextBox,
    StickyNote,
    PdfText,
    EpubText,
    /// Recognized handwriting (AUD-12).
    Handwriting,
}

impl SelectionKind {
    pub fn parse(s: &str) -> Option<Self> {
        Some(match s {
            "markdown" => SelectionKind::Markdown,
            "text-box" => SelectionKind::TextBox,
            "sticky-note" => SelectionKind::StickyNote,
            "pdf" => SelectionKind::PdfText,
            "epub" => SelectionKind::EpubText,
            "handwriting" => SelectionKind::Handwriting,
            _ => return None,
        })
    }

    /// The text is the person's own, so a translation may replace it.
    pub fn editable(self) -> bool {
        matches!(
            self,
            SelectionKind::Markdown | SelectionKind::TextBox | SelectionKind::StickyNote
        )
    }
}

/// What the selection menu shows for a selection.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SelectionTools {
    /// "Look up": a word or a short phrase (at most four words).
    pub look_up: bool,
    pub translate: bool,
    /// "Replace" on the translation card.
    pub replace: bool,
    pub search_web: bool,
    /// "Search the web" asks first: the note is encrypted.
    pub confirm_web: bool,
    /// The text handed to the system.
    pub text: String,
}

/// Longest text handed to a search engine.
pub const MAX_SEARCH: usize = 300;
/// Longest text handed to a translator.
pub const MAX_TRANSLATE: usize = 5000;

/// `text` as one line, white space collapsed, at most `max` characters
/// (cut at a word).
pub fn clean_text(text: &str, max: usize) -> String {
    let one: String = text.split_whitespace().collect::<Vec<_>>().join(" ");
    if one.chars().count() <= max {
        return one;
    }
    let cut: String = one.chars().take(max).collect();
    match cut.rfind(' ') {
        Some(i) if i > max / 2 => cut[..i].to_owned(),
        _ => cut,
    }
}

/// The tools for `text` selected in `kind`. `encrypted` is whether the
/// note is encrypted (SYN-23).
pub fn tools_for(text: &str, kind: SelectionKind, encrypted: bool) -> SelectionTools {
    let clean = clean_text(text, MAX_TRANSLATE);
    let has_text = clean.chars().any(char::is_alphanumeric);
    let words = clean.split_whitespace().count();
    SelectionTools {
        look_up: has_text && words <= 4,
        translate: has_text,
        replace: has_text && kind.editable(),
        search_web: has_text,
        confirm_web: has_text && encrypted,
        text: clean,
    }
}

/// A search address for an engine that is not the system's own, with the
/// text encoded (`%s` in `template` is replaced). The apps use the system
/// default where there is one (`x-web-search://` on iPad and iPhone,
/// `ACTION_WEB_SEARCH` on Android).
pub fn search_url(template: &str, text: &str) -> String {
    let q = clean_text(text, MAX_SEARCH);
    let mut enc = String::new();
    for b in q.bytes() {
        match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                enc.push(b as char)
            }
            b' ' => enc.push('+'),
            _ => enc.push_str(&format!("%{b:02X}")),
        }
    }
    template.replace("%s", &enc)
}

impl Library {
    /// Whether the item at `path`, or a folder above it, is encrypted.
    pub fn in_encrypted(&self, path: &str) -> Result<bool> {
        let rel = paths::normalize(path)?;
        let mut at = rel.as_str();
        loop {
            if self.is_encrypted(at)? {
                return Ok(true);
            }
            let parent = paths::parent(at);
            if parent.is_empty() || parent == at {
                return Ok(false);
            }
            at = parent;
        }
    }

    /// The selection tools for text selected in the item at `path`.
    pub fn selection_tools(
        &self,
        path: &str,
        text: &str,
        kind: SelectionKind,
    ) -> Result<SelectionTools> {
        let encrypted = !path.is_empty() && self.in_encrypted(path)?;
        Ok(tools_for(text, kind, encrypted))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tools_follow_the_text_and_where_it_is() {
        let t = tools_for("  mitochondria\n", SelectionKind::Markdown, false);
        assert!(t.look_up && t.translate && t.replace && t.search_web && !t.confirm_web);
        assert_eq!(t.text, "mitochondria");
        let t = tools_for(
            "The cell makes energy from sugar and oxygen.",
            SelectionKind::PdfText,
            false,
        );
        assert!(!t.look_up, "too many words to look up");
        assert!(t.translate && !t.replace);
        assert!(!tools_for("x", SelectionKind::Handwriting, false).replace);
        assert!(tools_for("x", SelectionKind::StickyNote, false).replace);
        let none = tools_for(" -- ", SelectionKind::Markdown, false);
        assert!(!none.look_up && !none.translate && !none.search_web);
        assert!(tools_for("secret", SelectionKind::Markdown, true).confirm_web);
        for k in [
            "markdown",
            "text-box",
            "sticky-note",
            "pdf",
            "epub",
            "handwriting",
        ] {
            assert!(SelectionKind::parse(k).is_some());
        }
    }

    #[test]
    fn text_is_cleaned_and_encoded() {
        assert_eq!(clean_text("a\n\n b\tc", 100), "a b c");
        assert_eq!(clean_text("one two three four", 12), "one two");
        assert_eq!(
            search_url("https://duckduckgo.com/?q=%s", "cell & nucleus?"),
            "https://duckduckgo.com/?q=cell+%26+nucleus%3F"
        );
        assert_eq!(
            search_url("https://e.example/?q=%s", "الخلية"),
            "https://e.example/?q=%D8%A7%D9%84%D8%AE%D9%84%D9%8A%D8%A9"
        );
    }

    #[test]
    fn encrypted_notes_ask_first() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let item = lib.create_note("", "Plain").unwrap();
        let t = lib
            .selection_tools(&item.path, "nucleus", SelectionKind::Markdown)
            .unwrap();
        assert!(!t.confirm_web);
        assert!(lib.in_encrypted("Secret.md.age").unwrap());
    }
}
