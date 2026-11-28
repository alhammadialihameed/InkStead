// SPDX-License-Identifier: GPL-3.0-or-later

//! "Copy to notes" into a note or a page, and "Page N changed" (flow 14).
//!
//! A view of a notebook keeps the version of each page's text when it was
//! made, in the property `pages` (`[{"id":"p-…","v":"…"}]`, in page
//! order). [`Assistant::view_changes`] compares them with the pages now, so
//! the stale notice can say which page changed. Views made before keep no
//! page versions and get no page changes: the apps show the general line.

use serde::{Deserialize, Serialize};

use super::model::AiError;
use super::sources::Anchor;
use super::views::{body_of, properties, property, version_of, view_callout};
use super::{Assistant, lock};
use crate::PageChange;
use crate::ids::{NotebookId, PageId};
use crate::paths;
use crate::tree::ItemKind;

/// The space between a copied callout and the page's edge or content, pt.
const MARGIN: f64 = 56.0;
/// Room a callout needs at least, pt, before it goes on a page of its own.
const ROOM: f64 = 120.0;

/// The version of one page's text when a view was made.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct PageVersion {
    #[serde(rename = "id")]
    pub page_id: String,
    #[serde(rename = "v")]
    pub version: String,
}

/// What happened to a page since a view was made.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PageChangeKind {
    Added,
    Changed,
    Removed,
}

impl PageChangeKind {
    pub fn as_str(self) -> &'static str {
        match self {
            PageChangeKind::Added => "added",
            PageChangeKind::Changed => "changed",
            PageChangeKind::Removed => "removed",
        }
    }
}

/// "Page 3 changed".
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ViewChange {
    pub page_id: String,
    /// From 1: where the page is now, or where it was for a removed page.
    pub page_number: u32,
    pub kind: PageChangeKind,
}

/// Where "Copy to notes" put a view on a notebook page.
#[derive(Clone, Debug, PartialEq)]
pub struct ViewCopy {
    pub page_id: String,
    /// The callout went on a new page: the one asked for had no room, or
    /// none was given.
    pub new_page: bool,
    /// What to redraw when the page is open.
    pub change: PageChange,
}

/// The `pages` property of a view, in page order.
pub fn pages_property(pages: &[PageVersion]) -> String {
    if pages.is_empty() {
        return String::new();
    }
    format!(
        "pages: {}\n",
        serde_json::to_string(pages).unwrap_or_else(|_| "[]".into())
    )
}

/// The page versions a view's text keeps; none for an older view.
pub fn page_versions_of(view_text: &str) -> Vec<PageVersion> {
    serde_json::from_str(&property(&properties(view_text), "pages")).unwrap_or_default()
}

/// The pages that changed between `then` and `now`, in the order of the
/// pages now, then the removed ones in their old order.
pub fn page_changes(then: &[PageVersion], now: &[PageVersion]) -> Vec<ViewChange> {
    if then.is_empty() {
        return Vec::new();
    }
    let number = |i: usize| u32::try_from(i + 1).unwrap_or(u32::MAX);
    let mut out = Vec::new();
    for (i, page) in now.iter().enumerate() {
        let kind = match then.iter().find(|p| p.page_id == page.page_id) {
            None => PageChangeKind::Added,
            Some(old) if old.version != page.version => PageChangeKind::Changed,
            Some(_) => continue,
        };
        out.push(ViewChange {
            page_id: page.page_id.clone(),
            page_number: number(i),
            kind,
        });
    }
    for (i, page) in then.iter().enumerate() {
        if !now.iter().any(|p| p.page_id == page.page_id) {
            out.push(ViewChange {
                page_id: page.page_id.clone(),
                page_number: number(i),
                kind: PageChangeKind::Removed,
            });
        }
    }
    out
}

/// The text a view gives "Copy to notes": `part` when there is one, else
/// the view without its properties and its `# Name` heading.
fn copied_text(view_text: &str, part: Option<&str>) -> String {
    if let Some(p) = part.map(str::trim).filter(|p| !p.is_empty()) {
        return p.to_owned();
    }
    let body = body_of(view_text).trim_start();
    let body = match body.split_once('\n') {
        Some((first, rest)) if first.starts_with("# ") => rest,
        None if body.starts_with("# ") => "",
        _ => body,
    };
    body.trim().to_owned()
}

impl Assistant {
    /// The version of each page's text of the notebook at `note`, in page
    /// order; none for anything else.
    pub(super) fn page_versions(&self, note: &str) -> Result<Vec<PageVersion>, AiError> {
        let item = self.lib.item(note)?;
        if item.kind != ItemKind::Notebook {
            return Ok(Vec::new());
        }
        let Some(id) = &item.notebook_id else {
            return Ok(Vec::new());
        };
        let id = NotebookId::parse(id).map_err(|e| AiError::Invalid(e.to_string()))?;
        let book = self.lib.open_notebook_shared(&id)?;
        let pages = lock(&book).pages();
        let (_, mut segs) = self.sources_of(&item.path)?;
        // Text read from pictures on a page counts for that page too.
        segs.extend(self.media_of(&item).into_iter().flat_map(|m| m.segments));
        Ok(pages
            .iter()
            .map(|page| {
                let id = page.id.as_str();
                let texts = segs.iter().filter_map(|s| match &s.anchor {
                    Anchor::Page { page_id, .. } if page_id == id => Some(s.text.as_str()),
                    _ => None,
                });
                PageVersion {
                    page_id: id.to_owned(),
                    version: version_of(texts),
                }
            })
            .collect())
    }

    /// "Page 3 changed": the pages of the view's notebook that were added,
    /// changed or removed since the view at `view_path` was made. Empty for
    /// a view that keeps no page versions (made before, or not of a
    /// notebook) and for a view that is up to date.
    pub fn view_changes(&self, view_path: &str) -> Result<Vec<ViewChange>, AiError> {
        let rel = paths::normalize(view_path)?;
        let text = self.lib.open_note(&rel)?.text();
        let then = page_versions_of(&text);
        if then.is_empty() {
            return Ok(Vec::new());
        }
        let note = self.note_of_view(&rel)?;
        Ok(page_changes(&then, &self.page_versions(&note)?))
    }

    /// The note a view belongs to: `Biology/Cells.views/Overview.md` gives
    /// `Biology/Cells.md`, `Cells.ink`, `Cells.md.age` or a file `Cells`.
    fn note_of_view(&self, view: &str) -> Result<String, AiError> {
        let folder = paths::parent(view);
        let stem = folder
            .strip_suffix(super::views::VIEWS_SUFFIX)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| AiError::Invalid("not a note view".into()))?;
        [
            format!("{stem}.md"),
            format!("{stem}.md.age"),
            format!("{stem}.ink"),
            stem.to_owned(),
        ]
        .into_iter()
        .find(|p| self.lib.item(p).is_ok())
        .ok_or_else(|| AiError::Invalid("the view's note is gone".into()))
    }

    /// "Copy to notes": the view at `view_path`, or `part` of it, as a
    /// callout in the note or notebook at `target`.
    ///
    /// - A Markdown note: appended at the end, one undo step in the note;
    ///   returns `None`.
    /// - A notebook: a text box below the content of page `page_id`, on a
    ///   new page after it when there is no room, or on a new last page
    ///   when `page_id` is `None`. One undo step on that page, which is
    ///   saved. Returns where it went and what to redraw.
    pub fn copy_view_to_note(
        &self,
        view_path: &str,
        target: &str,
        page_id: Option<&str>,
        part: Option<&str>,
    ) -> Result<Option<ViewCopy>, AiError> {
        let view = paths::normalize(view_path)?;
        let view_text = self.lib.open_note(&view)?.text();
        let text = copied_text(&view_text, part);
        if text.is_empty() {
            return Err(AiError::NoText("The view has nothing to copy.".into()));
        }
        let name = paths::name(&view);
        let name = name
            .strip_suffix(".md.age")
            .or_else(|| name.strip_suffix(".md"))
            .unwrap_or(name);
        let callout = view_callout(name, &text);
        let target = self.lib.item(&paths::normalize(target)?)?;
        match target.kind {
            ItemKind::Note | ItemKind::Text => {
                let note = self.lib.open_note(&target.path)?;
                let old = note.text();
                let gap = if old.is_empty() || old.ends_with("\n\n") {
                    ""
                } else if old.ends_with('\n') {
                    "\n"
                } else {
                    "\n\n"
                };
                note.insert(note.len_utf16(), &format!("{gap}{callout}"))?;
                note.save()?;
                Ok(None)
            }
            ItemKind::Notebook => {
                let id = target
                    .notebook_id
                    .as_deref()
                    .ok_or_else(|| AiError::Invalid("not a notebook".into()))?;
                let id = NotebookId::parse(id).map_err(|e| AiError::Invalid(e.to_string()))?;
                let book = self.lib.open_notebook_shared(&id)?;
                self.copy_to_page(book.as_ref(), page_id, &callout)
                    .map(Some)
            }
            _ => Err(AiError::Invalid(
                "a view can be copied into a note or a notebook".into(),
            )),
        }
    }

    fn copy_to_page(
        &self,
        book: &std::sync::Mutex<crate::Notebook>,
        page_id: Option<&str>,
        callout: &str,
    ) -> Result<ViewCopy, AiError> {
        let lines = callout.lines().count().max(1) as f64;
        let height = (lines * 22.0).max(ROOM);
        // The page asked for, when it has room below its content.
        let mut spot = None;
        if let Some(pid) = page_id {
            let pid = PageId::parse(pid).map_err(|e| AiError::Invalid(e.to_string()))?;
            let (summary, editor) = {
                let b = lock(book);
                (b.page_summary(&pid)?, b.open_editor(&pid)?)
            };
            let bottom = lock(&editor).content_bottom();
            let y = bottom.map_or(MARGIN, |b| b + 24.0).max(MARGIN);
            if y + height.min(ROOM) <= summary.height - MARGIN / 2.0 {
                spot = Some((pid, summary.width, y, editor, false));
            } else {
                let at = summary.index as usize + 1;
                let added = lock(book).insert_page(at, "")?;
                let editor = lock(book).open_editor(&added.id)?;
                spot = Some((added.id, added.width, MARGIN, editor, true));
            }
        }
        let (pid, width, y, editor, new_page) = match spot {
            Some(s) => s,
            None => {
                let added = lock(book).insert_page(usize::MAX, "")?;
                let editor = lock(book).open_editor(&added.id)?;
                (added.id, added.width, MARGIN, editor, true)
            }
        };
        let json = serde_json::json!({
            "type": "text",
            "x": MARGIN,
            "y": y,
            "w": (width - 2.0 * MARGIN).max(120.0),
            "md": callout.trim_end(),
        })
        .to_string();
        let mut ed = lock(&editor);
        let object = ed.add_object(&json)?;
        ed.save()?;
        Ok(ViewCopy {
            page_id: pid.as_str().to_owned(),
            new_page,
            change: PageChange {
                added_objects: vec![object],
                ..PageChange::default()
            },
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn v(id: &str, version: &str) -> PageVersion {
        PageVersion {
            page_id: id.into(),
            version: version.into(),
        }
    }

    #[test]
    fn pages_that_changed_are_named() {
        let then = [v("p-a", "1"), v("p-b", "2"), v("p-c", "3")];
        let now = [v("p-a", "1"), v("p-c", "9"), v("p-d", "4")];
        let changes = page_changes(&then, &now);
        let got: Vec<(&str, u32, &str)> = changes
            .iter()
            .map(|c| (c.page_id.as_str(), c.page_number, c.kind.as_str()))
            .collect();
        assert_eq!(
            got,
            vec![
                ("p-c", 2, "changed"),
                ("p-d", 3, "added"),
                ("p-b", 2, "removed")
            ]
        );
        assert!(page_changes(&then, &then).is_empty());
        // An older view keeps no pages: no page changes.
        assert!(page_changes(&[], &now).is_empty());
    }

    #[test]
    fn the_pages_property_round_trips() {
        let pages = [v("p-a", "1f"), v("p-b", "2e")];
        let prop = pages_property(&pages);
        assert_eq!(
            prop,
            "pages: [{\"id\":\"p-a\",\"v\":\"1f\"},{\"id\":\"p-b\",\"v\":\"2e\"}]\n"
        );
        let text = format!("---\nview: overview\n{prop}---\n# Overview\n");
        assert_eq!(page_versions_of(&text), pages);
        assert!(pages_property(&[]).is_empty());
        assert!(page_versions_of("---\nview: overview\n---\n").is_empty());
    }

    #[test]
    fn copy_takes_the_view_without_its_heading_or_a_part() {
        let view = "---\nview: key-points\n---\n# Key points\n\n- One [[Cells|1]]\n";
        assert_eq!(copied_text(view, None), "- One [[Cells|1]]");
        assert_eq!(copied_text(view, Some("  - Two ")), "- Two");
        assert_eq!(copied_text(view, Some(" ")), "- One [[Cells|1]]");
        assert_eq!(copied_text("---\nview: x\n---\n# Only\n", None), "");
    }
}
