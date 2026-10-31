// SPDX-License-Identifier: GPL-3.0-or-later

//! Handwriting blocks in notes (MD-18): an embedded SVG (`![[x.svg]]` or
//! `![...](x.svg)`) is a handwriting block when `x.inkj` sits next to it.
//! The editors show the SVG and, when the block is editable, open the ink
//! editor on the `.inkj`.

use crate::error::Result;
use crate::library::Library;
use crate::paths;
use crate::text::Utf16Map;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct InkBlockRef {
    /// UTF-16 range of the embed line (without its line break).
    pub start: u32,
    pub end: u32,
    /// Item paths.
    pub svg_path: String,
    pub inkj_path: String,
    /// The `.inkj` can be read.
    pub editable: bool,
}

impl Library {
    /// Where an embed target points, as an item path: next to the note,
    /// from the library root, or (for a bare wikilink name) anywhere.
    pub(crate) fn embed_path(
        &self,
        note_rel: &str,
        target: &str,
        wikilink: bool,
    ) -> Option<String> {
        let folder = paths::parent(note_rel);
        let mut candidates = Vec::new();
        if let Some(r) = paths::resolve_relative(folder, target) {
            candidates.push(r);
        }
        if let Ok(r) = paths::normalize(target) {
            candidates.push(r);
        }
        for c in &candidates {
            if paths::fs_path(self.root(), c).is_file() {
                return Some(c.clone());
            }
        }
        if wikilink && !target.contains('/') {
            let want = target.to_lowercase();
            return self
                .walk("")
                .ok()?
                .into_iter()
                .find(|s| paths::name(&s.path).to_lowercase() == want)
                .map(|s| s.path);
        }
        None
    }

    /// The handwriting blocks of a note's text.
    pub fn ink_block_refs(&self, note_path: &str, text: &str) -> Result<Vec<InkBlockRef>> {
        let note_rel = paths::normalize(note_path)?;
        let map = Utf16Map::new(text);
        let mut out = Vec::new();
        let mut pos = 0;
        let mut fence = false;
        for raw in text.split_inclusive('\n') {
            let line = raw.trim_end_matches(['\n', '\r']);
            let t = line.trim();
            if t.starts_with("```") || t.starts_with("~~~") {
                fence = !fence;
            }
            if !fence && let Some(target) = super::blocks::svg_embed_target(line) {
                let wikilink = t.starts_with("![[");
                if let Some(svg) = self.embed_path(&note_rel, &target, wikilink) {
                    let inkj = format!(
                        "{}.inkj",
                        svg.strip_suffix(".svg")
                            .or_else(|| svg.strip_suffix(".SVG"))
                            .unwrap_or(&svg)
                    );
                    let abs = paths::fs_path(self.root(), &inkj);
                    if abs.is_file() {
                        let editable = std::fs::File::open(&abs).is_ok();
                        out.push(InkBlockRef {
                            start: map.at(pos),
                            end: map.at(pos + line.len()),
                            svg_path: svg,
                            inkj_path: inkj,
                            editable,
                        });
                    }
                }
            }
            pos += raw.len();
        }
        Ok(out)
    }
}

#[cfg(test)]
mod tests {
    use crate::library::Library;

    #[test]
    fn only_with_an_inkj_next_to_it() {
        let dir = tempfile::tempdir().unwrap();
        let a = dir.path().join("Notes/attachments");
        std::fs::create_dir_all(&a).unwrap();
        for f in [
            "ink1.svg",
            "ink1.inkj",
            "plain.svg",
            "ink2.svg",
            "ink2.inkj",
        ] {
            std::fs::write(a.join(f), "<svg/>").unwrap();
        }
        let lib = Library::open(dir.path()).unwrap();
        let text = "# Note\n![[ink1.svg]]\n![[plain.svg]]\n![sketch](attachments/ink2.svg)\n```\n![[ink1.svg]]\n```\n![[missing.svg]]\n";
        let refs = lib.ink_block_refs("Notes/Page.md", text).unwrap();
        assert_eq!(refs.len(), 2);
        assert_eq!(refs[0].svg_path, "Notes/attachments/ink1.svg");
        assert_eq!(refs[0].inkj_path, "Notes/attachments/ink1.inkj");
        assert!(refs[0].editable);
        assert_eq!((refs[0].start, refs[0].end), (7, 20));
        assert_eq!(refs[1].svg_path, "Notes/attachments/ink2.svg");
    }
}
