// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::HashSet;

use crate::crdt::log::Protection;
use crate::doc::note::note_doc_id;
use crate::error::{Error, Result};
use crate::ids::ItemId;
use crate::library::Library;
use crate::markdown::{find_tags, links, props, tag_key};
use crate::text::{Utf16Map, nfc};
use crate::tree::ItemKind;
use crate::{paths, vault};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct TagOperationReport {
    pub changed_notes: u32,
    /// Includes every locked note, whose tags cannot be checked.
    pub skipped_locked_notes: u32,
}

struct TagEdit {
    descendants: bool,
    source: String,
    // Removing a tag from one note matches the exact tag. Replacing a
    // tag in the library also moves the tags below it.
    target: Option<String>,
}

impl TagEdit {
    fn replacement(&self, tag: &str) -> Option<String> {
        let name = tag.trim().trim_start_matches('#');
        let key = tag_key(name);
        let suffix = if key == self.source {
            ""
        } else {
            if self.target.is_none() && !self.descendants {
                return None;
            }
            key.strip_prefix(&self.source)?.strip_prefix('/')?;
            // Use the spelling in the note, since NFC and case folding can
            // change byte offsets.
            let depth = self.source.bytes().filter(|&b| b == b'/').count();
            let (start, _) = name.match_indices('/').nth(depth)?;
            &name[start..]
        };
        Some(self.target.as_ref().map_or_else(String::new, |target| {
            let marker = if tag.starts_with('#') { "#" } else { "" };
            format!("{marker}{target}{suffix}")
        }))
    }

    fn rewrite(&self, tags: &[&str]) -> Vec<String> {
        let replacements: Vec<_> = tags.iter().map(|tag| self.replacement(tag)).collect();
        let affected: HashSet<_> = replacements
            .iter()
            .flatten()
            .filter(|tag| !tag.is_empty())
            .map(|tag| tag_key(tag))
            .collect();
        let mut seen = HashSet::new();
        tags.iter()
            .zip(replacements)
            .map(|(&original, replacement)| {
                let tag = replacement.unwrap_or_else(|| original.to_owned());
                let key = tag_key(tag.trim());
                if affected.contains(&key) && !seen.insert(key) {
                    String::new()
                } else {
                    tag
                }
            })
            .collect()
    }

    fn edits(&self, text: &str) -> Result<Vec<(u32, u32, String)>> {
        let mut edits = Vec::new();
        let body_start = props::front_matter(text).map_or(0, |(_, block)| block.end);
        if let Some((range, replacement)) = props::rewrite_tags(text, |tags| self.rewrite(tags))? {
            let start = text[..range.start].encode_utf16().count() as u32;
            edits.extend(
                crate::merge::diff(&text[range], &replacement)
                    .into_iter()
                    .map(|(offset, len, text)| (start + offset, len, text)),
            );
        }
        let body = &text[body_start..];
        let ranges = links::tag_ranges(body);
        let tags: Vec<_> = ranges.iter().map(|range| &body[range.clone()]).collect();
        let inline = ranges
            .into_iter()
            .zip(&tags)
            .zip(self.rewrite(&tags))
            .filter(|((_, tag), replacement)| replacement != *tag);
        let mut inline = inline.peekable();
        if inline.peek().is_some() {
            let units = Utf16Map::new(text);
            edits.extend(inline.map(|((range, _), replacement)| {
                let start = units.at(body_start + range.start);
                // Remove a following separator with a deleted tag. Leaving it
                // behind can turn a line of tags into an indented code block.
                let end = range.end
                    + usize::from(
                        replacement.is_empty() && body.as_bytes().get(range.end) == Some(&b' '),
                    );
                (start, units.at(body_start + end) - start, replacement)
            }));
        }
        Ok(edits)
    }
}

fn tag_name(tag: &str) -> &str {
    tag.trim().trim_start_matches('#')
}

fn source_key(tag: &str) -> Result<String> {
    let source = tag_key(tag_name(tag));
    if source.is_empty() {
        return Err(Error::InvalidArgument("a tag must have a name".into()));
    }
    Ok(source)
}

impl Library {
    /// Renames a tag and its descendants in every accessible Markdown note.
    pub fn rename_tag(&self, old_tag: &str, new_tag: &str) -> Result<TagOperationReport> {
        self.replace_tag(old_tag, new_tag, false)
    }

    /// Merges a tag and its descendants into another tag, removing duplicates
    /// among the resulting tags in front matter and in the Markdown body.
    pub fn merge_tags(&self, source_tag: &str, target_tag: &str) -> Result<TagOperationReport> {
        self.replace_tag(source_tag, target_tag, true)
    }

    fn replace_tag(&self, old_tag: &str, new_tag: &str, merge: bool) -> Result<TagOperationReport> {
        let source = source_key(old_tag)?;
        let target = nfc(tag_name(new_tag));
        let inline = format!("#{target}");
        if target.split('/').any(str::is_empty)
            || !matches!(find_tags(&inline, 0..inline.len()).as_slice(),
                [range] if range.start == 0 && range.end == inline.len())
        {
            return Err(Error::InvalidArgument("invalid destination tag".into()));
        }
        let target_key = tag_key(&target);
        if target_key
            .strip_prefix(&source)
            .is_some_and(|suffix| suffix.starts_with('/'))
        {
            return Err(Error::InvalidArgument(
                "cannot move a tag into its own subtree".into(),
            ));
        }
        let mut report = TagOperationReport::default();
        if tag_name(old_tag) == target || (merge && source == target_key) {
            return Ok(report);
        }
        let edit = TagEdit {
            descendants: false,
            source,
            target: Some(target),
        };

        let _guard = self.lock_tree();
        self.after_reconcile(&self.scan_external_locked()?);
        let tree = self.tree();
        let mut notes: Vec<_> = tree
            .paths
            .iter()
            .filter(|(id, _)| {
                tree.entry(id)
                    .is_some_and(|entry| entry.kind == ItemKind::Note)
            })
            .collect();
        notes.sort_unstable_by_key(|(_, path)| *path);
        for (id, path) in notes {
            match self.edit_note_tag(id, path, &edit) {
                Ok(true) => report.changed_notes += 1,
                Ok(false) => {}
                Err(Error::Locked) => report.skipped_locked_notes += 1,
                Err(error) => return Err(error),
            }
        }
        Ok(report)
    }

    /// Removes the exact tag from the note. Returns whether the note changed.
    pub fn remove_tag_from_note(&self, path: &str, tag: &str) -> Result<bool> {
        let path = paths::normalize(path)?;
        let edit = TagEdit {
            descendants: false,
            source: source_key(tag)?,
            target: None,
        };
        let _guard = self.lock_tree();
        self.after_reconcile(&self.scan_external_locked()?);
        let tree = self.tree();
        let id = tree
            .id_at(&path)
            .ok_or_else(|| Error::NotFound(format!("note {path}")))?;
        if !tree
            .entry(id)
            .is_some_and(|entry| entry.kind == ItemKind::Note)
        {
            return Err(Error::InvalidArgument(
                "tag removal requires a Markdown note".into(),
            ));
        }
        let path = tree
            .path(id)
            .ok_or_else(|| Error::NotFound(format!("note {path}")))?;
        self.edit_note_tag(id, path, &edit)
    }

    pub(crate) fn check_note_access(&self, id: &ItemId, path: &str) -> Result<()> {
        let encrypted = vault::is_encrypted_path(path);
        let log = self.log();
        let protection = log.protection(&note_doc_id(id), true)?;
        if protection == Protection::Pending
            || (encrypted && !log.vault().is_unlocked())
            || (!encrypted && (protection == Protection::Sealed || self.in_encrypted_folder(path)))
        {
            return Err(Error::Locked);
        }
        Ok(())
    }
    fn edit_note_tag(&self, id: &ItemId, path: &str, edit: &TagEdit) -> Result<bool> {
        self.check_note_access(id, path)?;
        let encrypted = vault::is_encrypted_path(path);
        let log = self.log();
        let note = self.open_note(path)?;
        let changed = note.edit_text(|text| {
            if encrypted && !log.vault().is_unlocked() {
                return Err(Error::Locked);
            }
            let edits = edit.edits(text)?;
            if !edits.is_empty() {
                self.history.checkpoint(
                    &note_doc_id(id),
                    text,
                    crate::VersionReason::BeforeChange,
                )?;
            }
            Ok(edits)
        })?;
        if changed {
            note.save()?;
        }
        Ok(changed)
    }
}

mod removal;
pub use removal::*;
#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tag_replacement_matches_normalized_hierarchies() {
        let edit = TagEdit {
            descendants: false,
            source: source_key("CAFE\u{301}/Bio").unwrap(),
            target: Some("study".into()),
        };
        assert_eq!(
            edit.rewrite(&["#Café/BIO/Cells", "#CAFE\u{301}/bio", "#Café/Biology"]),
            ["#study/Cells", "#study", "#Café/Biology"]
        );
    }

    #[test]
    fn tag_edit_does_not_change_other_yaml_fields_or_markdown_code() {
        let edit = TagEdit {
            descendants: false,
            source: source_key("old").unwrap(),
            target: Some("new".into()),
        };
        let text = concat!(
            "---\ntitle: 'Keep #old'\ntags: old\n...\n",
            "---\n\n#old\n\n---\n\n",
            "A `literal #old\nwith #old` alongside #old\n\n",
            "```\n#old\n```\n",
        );
        let mut edits = edit.edits(text).unwrap();
        edits.sort_by_key(|(start, _, _)| std::cmp::Reverse(*start));
        let mut rewritten = text.to_owned();
        for (start, len, replacement) in edits {
            let start_byte = crate::text::utf16_to_byte(text, start).unwrap();
            let end_byte = crate::text::utf16_to_byte(text, start + len).unwrap();
            rewritten.replace_range(start_byte..end_byte, &replacement);
        }
        assert!(rewritten.contains("title: 'Keep #old'\n"));
        assert!(rewritten.contains("---\n\n#new\n\n---"));
        // The second body occurrence was a duplicate.
        assert!(rewritten.contains("A `literal #old\nwith #old` alongside \n"));
        assert!(rewritten.ends_with("```\n#old\n```\n"));
        assert_eq!(props::tags(&rewritten), ["new"]);
    }

    #[test]
    fn tag_edit_refuses_to_change_unrelated_alias_values() {
        let edit = TagEdit {
            descendants: false,
            source: source_key("old").unwrap(),
            target: None,
        };
        let note = "---\ntags: &shared [old]\nlabels: *shared\n---\n#old\n";
        assert!(edit.edits(note).is_err());
    }
}
