// SPDX-License-Identifier: GPL-3.0-or-later

//! The library tree, trash, Markdown notes and search (M2), the same API as
//! the UniFFI bindings. Item paths are relative to the library root with
//! `/`; text offsets are UTF-16 code units, as in ArkTS strings. Byte
//! sizes and times are numbers.

use std::sync::Arc;

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, to_js_error};

#[napi(string_enum = "lowercase")]
pub enum ItemKind {
    Folder,
    Notebook,
    Note,
    File,
}

impl From<core::ItemKind> for ItemKind {
    fn from(k: core::ItemKind) -> Self {
        match k {
            core::ItemKind::Folder => ItemKind::Folder,
            core::ItemKind::Notebook => ItemKind::Notebook,
            core::ItemKind::Note => ItemKind::Note,
            core::ItemKind::File => ItemKind::File,
            // M6: text files (`.txt`, `.base`) show as files.
            core::ItemKind::Text => ItemKind::File,
            core::ItemKind::InkBlock => ItemKind::File,
        }
    }
}

#[napi(object)]
pub struct LibraryItem {
    pub path: String,
    pub name: String,
    pub kind: ItemKind,
    pub parent: String,
    pub modified_ms: i64,
    pub created_ms: i64,
    pub size: i64,
    pub child_count: u32,
    pub notebook_id: Option<String>,
    /// An encrypted note (`.md.age`) or folder (SYN-23).
    pub encrypted: bool,
    /// M9: a folder's color, a palette name from `folderColors()`.
    pub color: Option<String>,
    /// M9: a folder's symbol, a name from `folderSymbols()`.
    pub symbol: Option<String>,
    /// M9: a notebook's cover (`page`, `builtin:<id>`, `image:...`).
    pub cover: Option<String>,
    /// M9: pinned to the top of its folder and to the home screen.
    pub pinned: bool,
    /// M9: a locked notebook (PAG-25), encrypted too. Ask
    /// `notebook_access` before opening it.
    pub locked: bool,
    /// M9: a locked notebook that may not open now, while titles of locked
    /// notebooks are hidden: show "Locked notebook" instead of `name`.
    pub title_hidden: bool,
}

impl From<core::LibraryItem> for LibraryItem {
    fn from(i: core::LibraryItem) -> Self {
        LibraryItem {
            path: i.path,
            name: i.name,
            kind: i.kind.into(),
            parent: i.parent,
            modified_ms: i.modified_ms,
            created_ms: i.created_ms,
            size: i.size.min(i64::MAX as u64) as i64,
            child_count: i.child_count,
            notebook_id: i.notebook_id,
            encrypted: i.encrypted,
            color: i.color,
            symbol: i.symbol,
            cover: i.cover,
            pinned: i.pinned,
            locked: i.locked,
            title_hidden: i.title_hidden,
        }
    }
}

pub(crate) fn items(list: Vec<core::LibraryItem>) -> Vec<LibraryItem> {
    list.into_iter().map(Into::into).collect()
}

#[napi(string_enum = "lowercase")]
pub enum SortField {
    Name,
    Modified,
    Created,
    Size,
    Kind,
}

#[napi(object)]
pub struct SortOrder {
    pub field: SortField,
    pub ascending: bool,
    pub folders_first: bool,
}

impl From<SortOrder> for core::SortOrder {
    fn from(s: SortOrder) -> Self {
        core::SortOrder {
            field: match s.field {
                SortField::Name => core::SortField::Name,
                SortField::Modified => core::SortField::Modified,
                SortField::Created => core::SortField::Created,
                SortField::Size => core::SortField::Size,
                SortField::Kind => core::SortField::Kind,
            },
            ascending: s.ascending,
            folders_first: s.folders_first,
        }
    }
}

#[napi(object)]
pub struct TrashEntry {
    pub id: String,
    pub name: String,
    pub kind: ItemKind,
    pub original_parent: String,
    pub trashed_ms: i64,
    pub days_left: u32,
}

impl From<core::TrashEntry> for TrashEntry {
    fn from(t: core::TrashEntry) -> Self {
        TrashEntry {
            id: t.id,
            name: t.name,
            kind: t.kind.into(),
            original_parent: t.original_parent,
            trashed_ms: t.trashed_ms,
            days_left: t.days_left,
        }
    }
}

#[napi(object)]
pub struct IndexStatus {
    pub indexed: u32,
    pub total: u32,
    pub ready: bool,
}

impl From<core::IndexStatus> for IndexStatus {
    fn from(s: core::IndexStatus) -> Self {
        IndexStatus {
            indexed: s.indexed,
            total: s.total,
            ready: s.ready,
        }
    }
}

#[napi(object)]
pub struct SearchHit {
    pub path: String,
    pub title: String,
    pub kind: ItemKind,
    pub snippet: String,
    pub line: u32,
}

#[napi(object)]
pub struct LinkRef {
    pub source_path: String,
    pub source_title: String,
    pub line: u32,
    pub context: String,
}

impl From<core::LinkRef> for LinkRef {
    fn from(l: core::LinkRef) -> Self {
        LinkRef {
            source_path: l.source_path,
            source_title: l.source_title,
            line: l.line,
            context: l.context,
        }
    }
}

#[napi(object)]
pub struct TagCount {
    pub tag: String,
    pub count: u32,
}

#[napi(object)]
pub struct TagOperationReport {
    pub changed_notes: u32,
    /// Every locked note is counted because its tags cannot be checked.
    pub skipped_locked_notes: u32,
}

impl From<core::TagOperationReport> for TagOperationReport {
    fn from(report: core::TagOperationReport) -> Self {
        Self {
            changed_notes: report.changed_notes,
            skipped_locked_notes: report.skipped_locked_notes,
        }
    }
}

#[napi(object)]
pub struct SavedSearch {
    /// Empty to create a search. Keep the assigned id to update it.
    pub id: String,
    pub name: String,
    pub query: String,
    pub folder: Option<String>,
    pub tag: Option<String>,
    pub kind: Option<String>,
}

impl From<core::SavedSearch> for SavedSearch {
    fn from(search: core::SavedSearch) -> Self {
        Self {
            id: search.id,
            name: search.name,
            query: search.query,
            folder: search.folder,
            tag: search.tag,
            kind: search.kind,
        }
    }
}

impl From<SavedSearch> for core::SavedSearch {
    fn from(search: SavedSearch) -> Self {
        Self {
            id: search.id,
            name: search.name,
            query: search.query,
            folder: search.folder,
            tag: search.tag,
            kind: search.kind,
        }
    }
}

#[napi(object)]
pub struct NoteProperty {
    pub key: String,
    pub value: String,
}

#[napi(string_enum = "camelCase")]
pub enum MdSpanKind {
    Heading,
    Bold,
    Italic,
    Strike,
    Highlight,
    InlineCode,
    CodeBlock,
    Quote,
    ListMarker,
    TaskOpen,
    TaskDone,
    Link,
    Wikilink,
    Embed,
    Tag,
    Url,
    FrontMatter,
    Rule,
    Table,
    Math,
    Comment,
    Syntax,
    // M6
    Callout,
    MathBlock,
    Mermaid,
    CodeLang,
    Div,
    ColumnBreak,
    SlideBreak,
    SpeakerNote,
    TaskField,
}

impl From<core::MdSpanKind> for MdSpanKind {
    fn from(k: core::MdSpanKind) -> Self {
        use core::MdSpanKind as K;
        match k {
            K::Heading => MdSpanKind::Heading,
            K::Bold => MdSpanKind::Bold,
            K::Italic => MdSpanKind::Italic,
            K::Strike => MdSpanKind::Strike,
            K::Highlight => MdSpanKind::Highlight,
            K::InlineCode => MdSpanKind::InlineCode,
            K::CodeBlock => MdSpanKind::CodeBlock,
            K::Quote => MdSpanKind::Quote,
            K::ListMarker => MdSpanKind::ListMarker,
            K::TaskOpen => MdSpanKind::TaskOpen,
            K::TaskDone => MdSpanKind::TaskDone,
            K::Link => MdSpanKind::Link,
            K::Wikilink => MdSpanKind::Wikilink,
            K::Embed => MdSpanKind::Embed,
            K::Tag => MdSpanKind::Tag,
            K::Url => MdSpanKind::Url,
            K::FrontMatter => MdSpanKind::FrontMatter,
            K::Rule => MdSpanKind::Rule,
            K::Table => MdSpanKind::Table,
            K::Math => MdSpanKind::Math,
            K::Comment => MdSpanKind::Comment,
            K::Syntax => MdSpanKind::Syntax,
            K::Callout => MdSpanKind::Callout,
            K::MathBlock => MdSpanKind::MathBlock,
            K::Mermaid => MdSpanKind::Mermaid,
            K::CodeLang => MdSpanKind::CodeLang,
            K::Div => MdSpanKind::Div,
            K::ColumnBreak => MdSpanKind::ColumnBreak,
            K::SlideBreak => MdSpanKind::SlideBreak,
            K::SpeakerNote => MdSpanKind::SpeakerNote,
            K::TaskField => MdSpanKind::TaskField,
        }
    }
}

#[napi(object)]
pub struct MdSpan {
    pub start: u32,
    pub end: u32,
    pub kind: MdSpanKind,
    pub level: u32,
}

/// An image embedded in a note; `start` and `end` in UTF-16 code units.
#[napi(object)]
pub struct ImageEmbed {
    pub target: String,
    pub start: u32,
    pub end: u32,
}

/// The image embed the caret at `offset` is on, for dragging the image out
/// of the note (M9).
#[napi]
pub fn image_embed_at(text: String, offset: u32) -> Option<ImageEmbed> {
    inkstead_core::markdown::embeds::image_embed_at(&text, offset).map(|e| ImageEmbed {
        target: e.target,
        start: e.start,
        end: e.end,
    })
}

/// The MIME type of an image file by its name, or null.
#[napi]
pub fn image_mime_type(name: String) -> Option<String> {
    inkstead_core::markdown::embeds::image_mime_type(&name).map(str::to_owned)
}

#[napi]
pub fn markdown_spans(text: String) -> Vec<MdSpan> {
    core::markdown_spans(&text)
        .into_iter()
        .map(|s| MdSpan {
            start: s.start,
            end: s.end,
            kind: s.kind.into(),
            level: u32::from(s.level),
        })
        .collect()
}

#[napi]
pub fn markdown_html(text: String, note_path: String) -> String {
    crate::last_opened()
        .and_then(|lib| lib.markdown_html(&text, &note_path).ok())
        .unwrap_or_else(|| core::markdown_html_standalone(&text, &note_path))
}

#[napi]
pub fn note_properties(text: String) -> Vec<NoteProperty> {
    core::note_properties(&text)
        .into_iter()
        .map(|p| NoteProperty {
            key: p.key,
            value: p.value,
        })
        .collect()
}

#[napi]
pub struct InkNote {
    inner: Arc<core::Note>,
}

#[napi]
impl InkNote {
    #[napi]
    pub fn path(&self) -> String {
        self.inner.relative_path()
    }

    #[napi]
    pub fn title(&self) -> String {
        self.inner.title()
    }

    #[napi]
    pub fn text(&self) -> String {
        self.inner.text()
    }

    #[napi]
    pub fn replace(&self, start: u32, len: u32, text: String) -> Result<()> {
        self.inner.replace(start, len, &text).map_err(to_js_error)
    }

    #[napi]
    pub fn set_text(&self, text: String) {
        self.inner.set_text(&text);
    }

    /// Replaces the whole text with each changed part edited on its own:
    /// one undo step. For "Update the note" (DOC-16).
    #[napi]
    pub fn set_text_in_parts(&self, text: String) {
        self.inner.set_text_in_parts(&text);
    }

    #[napi]
    pub fn undo(&self) -> bool {
        self.inner.undo()
    }

    #[napi]
    pub fn redo(&self) -> bool {
        self.inner.redo()
    }

    #[napi]
    pub fn can_undo(&self) -> bool {
        self.inner.can_undo()
    }

    #[napi]
    pub fn can_redo(&self) -> bool {
        self.inner.can_redo()
    }

    #[napi]
    pub fn save(&self) -> Result<()> {
        self.inner.save().map_err(to_js_error)
    }

    /// Applies the changes other devices made since the last call and
    /// returns them as text edits (UTF-16 offsets), in order.
    #[napi]
    pub fn take_remote_edits(&self) -> Vec<crate::TextEdit> {
        self.inner
            .take_remote_edits()
            .unwrap_or_default()
            .into_iter()
            .map(|(start, len, text)| crate::TextEdit { start, len, text })
            .collect()
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn list_folder(&self, path: String, sort: SortOrder) -> Result<Vec<LibraryItem>> {
        self.with(|lib| {
            lib.list_folder(&path, sort.into())
                .map(items)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn item(&self, path: String) -> Result<LibraryItem> {
        self.with(|lib| lib.item(&path).map(Into::into).map_err(to_js_error))
    }

    #[napi]
    pub fn create_folder(&self, parent: String, name: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.create_folder(&parent, &name)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn create_note(&self, parent: String, title: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.create_note(&parent, &title)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn create_notebook_in(&self, parent: String, title: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.create_notebook_in(&parent, &title)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn rename_item(&self, path: String, new_name: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.rename_item(&path, &new_name)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// Renames a note that still has its "Untitled" name after its first
    /// heading; `None` when the name stays.
    #[napi]
    pub fn title_from_heading(
        &self,
        path: String,
        untitled: String,
    ) -> Result<Option<LibraryItem>> {
        self.with(|lib| {
            lib.title_from_heading(&path, &untitled)
                .map(|item| item.map(Into::into))
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn move_item(&self, path: String, new_parent: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.move_item(&path, &new_parent)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn import_file(&self, source_path: String, parent: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.import_file(&source_path, &parent)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// The notes and files with exactly the bytes of `source_path`: first
    /// those with its name, then by path.
    #[napi]
    pub fn find_same_file(&self, source_path: String) -> Result<Vec<LibraryItem>> {
        self.with(|lib| {
            lib.find_same_file(&source_path)
                .map(|items| items.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    /// "Add the Welcome notebook again": the bundled `inkstead-sample` JSON
    /// becomes a notebook in `parent`, with fresh ids and a free name.
    #[napi]
    pub fn add_sample_notebook(&self, parent: String, sample_json: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.add_sample_notebook(&parent, &sample_json)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn trash_item(&self, path: String) -> Result<TrashEntry> {
        self.with(|lib| lib.trash_item(&path).map(Into::into).map_err(to_js_error))
    }

    #[napi]
    pub fn list_trash(&self) -> Result<Vec<TrashEntry>> {
        self.with(|lib| {
            lib.list_trash()
                .map(|l| l.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn restore_trash(&self, id: String) -> Result<LibraryItem> {
        self.with(|lib| lib.restore_trash(&id).map(Into::into).map_err(to_js_error))
    }

    #[napi]
    pub fn delete_trash(&self, id: String) -> Result<()> {
        self.with(|lib| lib.delete_trash(&id).map_err(to_js_error))
    }

    #[napi]
    pub fn empty_trash(&self) -> Result<()> {
        self.with(|lib| lib.empty_trash().map_err(to_js_error))
    }

    #[napi]
    pub fn purge_trash(&self, retention_days: u32) -> Result<u32> {
        self.with(|lib| lib.purge_trash(retention_days).map_err(to_js_error))
    }

    #[napi]
    pub fn open_note(&self, path: String) -> Result<InkNote> {
        let inner = self.with(|lib| lib.open_note(&path)).map_err(to_js_error)?;
        Ok(InkNote { inner })
    }

    #[napi]
    pub fn markdown_html(&self, text: String, note_path: String) -> Result<String> {
        self.with(|lib| lib.markdown_html(&text, &note_path).map_err(to_js_error))
    }

    #[napi]
    pub fn attach_index(&self, cache_dir: String) -> Result<IndexStatus> {
        self.with(|lib| {
            lib.attach_index(&cache_dir)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn reindex(&self) -> Result<IndexStatus> {
        self.with(|lib| lib.reindex().map(Into::into).map_err(to_js_error))
    }

    #[napi]
    pub fn index_status(&self) -> IndexStatus {
        self.with(|lib| lib.index_status().into())
    }

    #[napi]
    pub fn search(&self, query: String, limit: u32) -> Result<Vec<SearchHit>> {
        self.with(|lib| {
            lib.search(&query, limit)
                .map(|hits| {
                    hits.into_iter()
                        .map(|h| SearchHit {
                            path: h.path,
                            title: h.title,
                            kind: h.kind.into(),
                            snippet: h.snippet,
                            line: h.line,
                        })
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn quick_switch(&self, query: String, limit: u32) -> Result<Vec<LibraryItem>> {
        self.with(|lib| {
            lib.quick_switch(&query, limit)
                .map(items)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn mark_opened(&self, path: String) -> Result<()> {
        self.with(|lib| lib.mark_opened(&path).map_err(to_js_error))
    }

    #[napi]
    pub fn recent(&self, limit: u32) -> Result<Vec<LibraryItem>> {
        self.with(|lib| lib.recent(limit).map(items).map_err(to_js_error))
    }

    #[napi]
    pub fn backlinks(&self, path: String) -> Result<Vec<LinkRef>> {
        self.with(|lib| {
            lib.backlinks(&path)
                .map(|l| l.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn unlinked_mentions(&self, path: String) -> Result<Vec<LinkRef>> {
        self.with(|lib| {
            lib.unlinked_mentions(&path)
                .map(|l| l.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn resolve_link(&self, target: String, from_path: String) -> Result<Option<String>> {
        self.with(|lib| lib.resolve_link(&target, &from_path).map_err(to_js_error))
    }

    #[napi]
    pub fn tags(&self) -> Result<Vec<TagCount>> {
        self.with(|lib| {
            lib.tags()
                .map(|l| {
                    l.into_iter()
                        .map(|t| TagCount {
                            tag: t.tag,
                            count: t.count,
                        })
                        .collect()
                })
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn items_with_tag(&self, tag: String) -> Result<Vec<LibraryItem>> {
        self.with(|lib| lib.items_with_tag(&tag).map(items).map_err(to_js_error))
    }

    /// Renames a tag and its descendants in accessible Markdown notes.
    #[napi]
    pub fn rename_tag(&self, old_tag: String, new_tag: String) -> Result<TagOperationReport> {
        self.with(|lib| {
            lib.rename_tag(&old_tag, &new_tag)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// Merges a tag and its descendants, deduplicating the resulting tags.
    #[napi]
    pub fn merge_tags(&self, source_tag: String, target_tag: String) -> Result<TagOperationReport> {
        self.with(|lib| {
            lib.merge_tags(&source_tag, &target_tag)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// Removes the exact tag and returns whether the note changed.
    #[napi]
    pub fn remove_tag_from_note(&self, path: String, tag: String) -> Result<bool> {
        self.with(|lib| lib.remove_tag_from_note(&path, &tag).map_err(to_js_error))
    }

    /// Lists the searches saved in this library.
    #[napi]
    pub fn list_saved_searches(&self) -> Result<Vec<SavedSearch>> {
        self.with(|lib| {
            lib.list_saved_searches()
                .map(|searches| searches.into_iter().map(Into::into).collect())
                .map_err(to_js_error)
        })
    }

    /// Creates a search with an empty id or saves it under its existing id.
    #[napi]
    pub fn save_search(&self, search: SavedSearch) -> Result<SavedSearch> {
        self.with(|lib| {
            lib.save_search(search.into())
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// Deletes a saved search by id.
    #[napi]
    pub fn delete_saved_search(&self, id: String) -> Result<()> {
        self.with(|lib| lib.delete_saved_search(&id).map_err(to_js_error))
    }
}
