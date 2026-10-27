// SPDX-License-Identifier: GPL-3.0-or-later

//! A new note takes its first heading as its name. A note starts as
//! "Untitled" (in the app's language), with `# Untitled` as its first line;
//! once the user has written a real first heading, leaving the note renames
//! the file after it. A note the user named, or one whose first line is not
//! a heading, keeps its name.

use crate::error::Result;
use crate::library::Library;
use crate::paths;
use crate::tree::{ItemKind, LibraryItem};
use crate::util::{safe_file_stem, unique_name};

/// The text of the note's first heading, when the first line with text
/// (after front matter) is an ATX heading.
pub fn first_heading(text: &str) -> Option<String> {
    let text = text.strip_prefix('\u{feff}').unwrap_or(text);
    let mut lines = text.lines().peekable();
    if lines.peek().map(|l| l.trim_end()) == Some("---") {
        lines.next();
        for line in lines.by_ref() {
            let l = line.trim_end();
            if l == "---" || l == "..." {
                break;
            }
        }
    }
    let line = lines.find(|l| !l.trim().is_empty())?.trim();
    let hashes = line.chars().take_while(|&c| c == '#').count();
    if !(1..=6).contains(&hashes) {
        return None;
    }
    let rest = &line[hashes..];
    if !rest.is_empty() && !rest.starts_with([' ', '\t']) {
        return None;
    }
    // A closing run of `#` is not part of the heading.
    let mut title = rest.trim();
    let without = title.trim_end_matches('#');
    if without.len() < title.len() && (without.is_empty() || without.ends_with([' ', '\t'])) {
        title = without.trim_end();
    }
    (!title.is_empty()).then(|| title.to_owned())
}

/// True when `stem` is `untitled` or `untitled (N)`, ignoring case.
fn is_untitled(stem: &str, untitled: &str) -> bool {
    let stem = stem.to_lowercase();
    let untitled = untitled.trim().to_lowercase();
    if untitled.is_empty() {
        return false;
    }
    if stem == untitled {
        return true;
    }
    stem.strip_prefix(&untitled)
        .and_then(|r| r.strip_prefix(" ("))
        .and_then(|r| r.strip_suffix(')'))
        .is_some_and(|n| !n.is_empty() && n.chars().all(|c| c.is_ascii_digit()))
}

impl Library {
    /// Renames a note that still has its "Untitled" name after its first
    /// heading. `untitled` is the name the app gives new notes. Returns the
    /// renamed item, or `None` when the name stays.
    pub fn title_from_heading(&self, path: &str, untitled: &str) -> Result<Option<LibraryItem>> {
        let item = self.item(path)?;
        if item.kind != ItemKind::Note {
            return Ok(None);
        }
        let stem = paths::name(&item.path)
            .strip_suffix(".md")
            .unwrap_or(&item.name)
            .to_owned();
        if !is_untitled(&stem, untitled) {
            return Ok(None);
        }
        let Some(heading) = first_heading(&self.read_text(&item.path)?) else {
            return Ok(None);
        };
        let wanted = safe_file_stem(&heading);
        if is_untitled(&wanted, untitled) || is_untitled(&wanted, "Untitled") {
            return Ok(None);
        }
        let dir = paths::fs_path(self.root(), &item.parent);
        let name = unique_name(&dir, &wanted, ".md")?;
        let new_stem = name.strip_suffix(".md").unwrap_or(&name);
        Ok(Some(self.rename_item(&item.path, new_stem)?))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_the_first_heading() {
        assert_eq!(first_heading("# Shopping\nmilk"), Some("Shopping".into()));
        assert_eq!(first_heading("\n\n## Plan ##\n"), Some("Plan".into()));
        assert_eq!(
            first_heading("---\ntags: [a]\n---\n# Trip\n"),
            Some("Trip".into())
        );
        assert_eq!(first_heading("# C#"), Some("C#".into()));
        assert_eq!(first_heading("Text first\n# Later"), None);
        assert_eq!(first_heading("#hashtag"), None);
        assert_eq!(first_heading("#"), None);
        assert_eq!(first_heading(""), None);
    }

    #[test]
    fn untitled_names() {
        assert!(is_untitled("Untitled", "Untitled"));
        assert!(is_untitled("naamloos (3)", "Naamloos"));
        assert!(!is_untitled("Untitled notes", "Untitled"));
        assert!(!is_untitled("Untitled ()", "Untitled"));
        assert!(!is_untitled("Untitled", ""));
    }

    #[test]
    fn renames_an_untitled_note_once() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let note = lib.create_note("", "Untitled").unwrap();
        // The heading is still the default one: nothing happens.
        assert!(
            lib.title_from_heading(&note.path, "Untitled")
                .unwrap()
                .is_none()
        );
        std::fs::write(dir.path().join(&note.path), "# Groceries: week 3\n").unwrap();
        let renamed = lib
            .title_from_heading(&note.path, "Untitled")
            .unwrap()
            .unwrap();
        assert_eq!(renamed.path, "Groceries\u{A789} week 3.md");
        // A named note keeps its name.
        std::fs::write(dir.path().join(&renamed.path), "# Other\n").unwrap();
        assert!(
            lib.title_from_heading(&renamed.path, "Untitled")
                .unwrap()
                .is_none()
        );
        // A second untitled note with the same heading gets a free name.
        let second = lib.create_note("", "Untitled").unwrap();
        std::fs::write(dir.path().join(&second.path), "# Groceries: week 3\n").unwrap();
        let again = lib
            .title_from_heading(&second.path, "Untitled")
            .unwrap()
            .unwrap();
        assert_eq!(again.path, "Groceries\u{A789} week 3 (2).md");
    }
}
