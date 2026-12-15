// SPDX-License-Identifier: GPL-3.0-or-later

//! The library tree, trash, Markdown notes and search (M2).
//!
//! Items are addressed by their path relative to the library root, with
//! `/` separators, in NFC; the root is `""`. Text offsets are UTF-16 code
//! units, as in Swift and Kotlin strings.

use std::sync::Arc;

use inkstead_core as core;

use crate::{InkLibrary, InksteadError};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum ItemKind {
    Folder,
    /// A handwritten notebook (`Name.ink/`); open it with `open_notebook`
    /// and the item's `notebook_id`.
    Notebook,
    /// A Markdown note (`Name.md`); open it with `open_note`.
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct LibraryItem {
    pub path: String,
    /// File name without `.md` for notes, the title for notebooks, the full
    /// name for folders and files.
    pub name: String,
    pub kind: ItemKind,
    /// Item path of the containing folder (`""` for the root).
    pub parent: String,
    pub modified_ms: i64,
    pub created_ms: i64,
    pub size: u64,
    /// Visible items inside, for folders.
    pub child_count: u32,
    /// For notebooks: the id for `open_notebook`.
    pub notebook_id: Option<String>,
    /// An encrypted note (`.md.age`) or folder (SYN-23).
    pub encrypted: bool,
    /// M9: a folder's color, a palette name from `folder_colors()`.
    pub color: Option<String>,
    /// M9: a folder's symbol, a name from `folder_symbols()`.
    pub symbol: Option<String>,
    /// M9: a notebook's cover (`page`, `builtin:<id>`, `image:...`); `None`
    /// for the default. Draw it with `notebook_cover`.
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
            size: i.size,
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

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum SortField {
    Name,
    Modified,
    Created,
    Size,
    Kind,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TrashEntry {
    pub id: String,
    pub name: String,
    pub kind: ItemKind,
    pub original_parent: String,
    pub trashed_ms: i64,
    /// Whole days until the 30-day purge.
    pub days_left: u32,
    pub locked: bool,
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
            locked: t.locked,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SearchHit {
    pub path: String,
    pub title: String,
    pub kind: ItemKind,
    /// Matched words are wrapped in U+0002 and U+0003.
    pub snippet: String,
    /// Line of the snippet in the note, from 0.
    pub line: u32,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct LinkRef {
    pub source_path: String,
    pub source_title: String,
    /// Line, from 0.
    pub line: u32,
    /// The text of that line.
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TagCount {
    /// `a/b`, without `#`.
    pub tag: String,
    pub count: u32,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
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

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct NoteProperty {
    pub key: String,
    /// A scalar as text; a list or map as JSON.
    pub value: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, uniffi::Enum)]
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
    /// Markup characters to fade in live preview: `#`, `**`, `[[`, `]]`,
    /// backticks, `>`, a link's `](url)`, ...
    Syntax,
    /// M6: a callout, in addition to its `Quote`.
    Callout,
    /// M6: display math.
    MathBlock,
    /// M6: a `mermaid` fence.
    Mermaid,
    /// M6: a code fence's language name.
    CodeLang,
    /// M6: a fenced div (`:::`); level is the depth.
    Div,
    /// M6: the opening fence of a column after the first.
    ColumnBreak,
    /// M6: a `---` line between slides.
    SlideBreak,
    /// M6: speaker notes.
    SpeakerNote,
    /// M6: a task field (`📅 2026-10-25`, `[due:: ...]`, `(@...)`).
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

/// A style range in UTF-16 code units, `end` exclusive.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct MdSpan {
    pub start: u32,
    pub end: u32,
    pub kind: MdSpanKind,
    /// Heading level, list or quote depth (from 1), else 0.
    pub level: u8,
}

/// Style ranges for the source and live preview editors, sorted by start.
/// Fast enough to call on every edit (well under 5 ms for 100 KB).
/// An image embedded in a note (`![[photo.png]]`, `![alt](photo.png)`);
/// `start` and `end` in UTF-16 code units around the whole embed.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct ImageEmbed {
    /// The link target as written, for `resolve_link`.
    pub target: String,
    pub start: u32,
    pub end: u32,
}

/// The image embed the caret at `offset` (UTF-16) is on, for dragging the
/// image out of the note (M9).
#[uniffi::export]
pub fn image_embed_at(text: String, offset: u32) -> Option<ImageEmbed> {
    core::markdown::embeds::image_embed_at(&text, offset).map(|e| ImageEmbed {
        target: e.target,
        start: e.start,
        end: e.end,
    })
}

/// The MIME type of an image file by its name (`image/png`), or `None`.
#[uniffi::export]
pub fn image_mime_type(name: String) -> Option<String> {
    core::markdown::embeds::image_mime_type(&name).map(str::to_owned)
}

#[uniffi::export]
pub fn markdown_spans(text: String) -> Vec<MdSpan> {
    core::markdown_spans(&text)
        .into_iter()
        .map(|s| MdSpan {
            start: s.start,
            end: s.end,
            kind: s.kind.into(),
            level: s.level,
        })
        .collect()
}

/// The reading view of a note (an HTML fragment), resolved against the
/// library opened last. Prefer `InkLibrary.markdown_html`, which names the
/// library. Without an open library, links render as unresolved.
#[uniffi::export]
pub fn markdown_html(text: String, note_path: String) -> String {
    crate::last_opened()
        .and_then(|lib| lib.markdown_html(&text, &note_path).ok())
        .unwrap_or_else(|| core::markdown_html_standalone(&text, &note_path))
}

/// The note's YAML front matter, in file order. Invalid YAML gives none.
#[uniffi::export]
pub fn note_properties(text: String) -> Vec<NoteProperty> {
    core::note_properties(&text)
        .into_iter()
        .map(|p| NoteProperty {
            key: p.key,
            value: p.value,
        })
        .collect()
}

/// An open Markdown note. Safe to use from any thread. When the note (or a
/// folder above it) is renamed or moved through the library, this object
/// follows: re-read `path()` and `text()` after such a change, because link
/// updates may also have edited the text.
#[derive(uniffi::Object)]
pub struct InkNote {
    inner: Arc<core::Note>,
}

#[uniffi::export]
impl InkNote {
    /// This handle was closed by a vault lock. Reopen after unlocking.
    pub fn retired_by_lock(&self) -> bool {
        self.inner.retired_by_lock()
    }

    pub fn path(&self) -> String {
        self.inner.relative_path()
    }

    pub fn title(&self) -> String {
        self.inner.title()
    }

    pub fn text(&self) -> String {
        self.inner.text()
    }

    /// Replaces `len` UTF-16 units at `start` with `text`. One undo step.
    /// Throws `InvalidArgument` for a range outside the text.
    pub fn replace(&self, start: u32, len: u32, text: String) -> Result<(), InksteadError> {
        Ok(self.inner.replace(start, len, &text)?)
    }

    /// Replaces the whole text; only the changed part becomes an edit. One
    /// undo step.
    pub fn set_text(&self, text: String) {
        self.inner.set_text(&text);
    }

    /// Replaces the whole text with each changed part edited on its own:
    /// one undo step, and text in between is not touched. Keeps the text
    /// from before as a version. For "Update the note" (DOC-16).
    pub fn set_text_in_parts(&self, text: String) {
        self.inner.set_text_in_parts(&text);
    }

    pub fn undo(&self) -> bool {
        self.inner.undo()
    }

    pub fn redo(&self) -> bool {
        self.inner.redo()
    }

    pub fn can_undo(&self) -> bool {
        self.inner.can_undo()
    }

    pub fn can_redo(&self) -> bool {
        self.inner.can_redo()
    }

    /// Writes the change log and the `.md` file (atomically), and updates
    /// the search index. Call it debounced, off the main thread, and when
    /// the app pauses.
    pub fn save(&self) -> Result<(), InksteadError> {
        Ok(self.inner.save()?)
    }

    /// Applies the changes other devices made since the last call (after a
    /// `Document` change for this note) and returns them as text edits, so
    /// the text view can apply them without moving the cursor.
    pub fn take_remote_edits(&self) -> Vec<crate::TextEdit> {
        self.inner
            .take_remote_edits()
            .map(crate::sync::text_edits)
            .unwrap_or_default()
    }

    /// True while edits from other devices wait for `take_remote_edits`.
    /// Asking applies nothing and takes nothing.
    pub fn has_remote_edits(&self) -> bool {
        self.inner.has_remote_edits()
    }
}

#[uniffi::export]
impl InkLibrary {
    /// Visible items of a folder, sorted. Hides `.inkstead`, dot names and
    /// `.inksteadignore` matches.
    pub fn list_folder(
        &self,
        path: String,
        sort: SortOrder,
    ) -> Result<Vec<LibraryItem>, InksteadError> {
        self.with(|lib| Ok(items(lib.list_folder(&path, sort.into())?)))
    }

    pub fn item(&self, path: String) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.item(&path)?.into()))
    }

    /// A notebook's current item, addressed by the same id used to open it.
    pub fn notebook_item(&self, id: String) -> Result<LibraryItem, InksteadError> {
        let id = core::NotebookId::parse(&id).map_err(|e| InksteadError::InvalidArgument {
            detail: e.to_string(),
        })?;
        self.with(|lib| Ok(lib.notebook_item(&id)?.into()))
    }

    /// "New folder (2)" when the name is taken.
    pub fn create_folder(
        &self,
        parent: String,
        name: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.create_folder(&parent, &name)?.into()))
    }

    /// A note `<title>.md` in `parent`, starting with `# <title>`.
    pub fn create_note(&self, parent: String, title: String) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.create_note(&parent, &title)?.into()))
    }

    pub fn create_notebook_in(
        &self,
        parent: String,
        title: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.create_notebook_in(&parent, &title)?.into()))
    }

    /// Renames an item and updates links to it. Throws `InvalidArgument`
    /// when the name is taken.
    pub fn rename_item(
        &self,
        path: String,
        new_name: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.rename_item(&path, &new_name)?.into()))
    }

    /// Renames a note that still has its "Untitled" name (`untitled`, the
    /// name the app gives new notes, or `untitled (N)`) after its first
    /// heading. Call it when the user leaves the note. Returns the renamed
    /// item, or `None` when the name stays.
    pub fn title_from_heading(
        &self,
        path: String,
        untitled: String,
    ) -> Result<Option<LibraryItem>, InksteadError> {
        self.with(|lib| Ok(lib.title_from_heading(&path, &untitled)?.map(Into::into)))
    }

    /// Moves an item into a folder and updates relative links. Throws
    /// `InvalidArgument` for a move into itself.
    pub fn move_item(
        &self,
        path: String,
        new_parent: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.move_item(&path, &new_parent)?.into()))
    }

    /// Copies a file into `parent`; `.md`, `.markdown` and `.txt` become
    /// notes. A taken name gets " (2)".
    pub fn import_file(
        &self,
        source_path: String,
        parent: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.import_file(&source_path, &parent)?.into()))
    }

    /// The notes and files with exactly the bytes of `source_path`, for "already here" before
    /// [`import_file`](Self::import_file): first those with its name, then by path.
    pub fn find_same_file(&self, source_path: String) -> Result<Vec<LibraryItem>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .find_same_file(&source_path)?
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    /// "Add the Welcome notebook again": the bundled `inkstead-sample` JSON
    /// becomes a notebook in `parent`, with fresh ids and a free name.
    pub fn add_sample_notebook(
        &self,
        parent: String,
        sample_json: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.add_sample_notebook(&parent, &sample_json)?.into()))
    }

    pub fn trash_item(&self, path: String) -> Result<TrashEntry, InksteadError> {
        self.with(|lib| Ok(lib.trash_item(&path)?.into()))
    }

    /// Most recently trashed first.
    pub fn list_trash(&self) -> Result<Vec<TrashEntry>, InksteadError> {
        self.with(|lib| Ok(lib.list_trash()?.into_iter().map(Into::into).collect()))
    }

    /// Back to the original folder, or the root when it is gone.
    pub fn restore_trash(&self, id: String) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.restore_trash(&id)?.into()))
    }

    pub fn delete_trash(&self, id: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.delete_trash(&id)?))
    }

    pub fn empty_trash(&self) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.empty_trash()?))
    }

    /// Deletes entries older than `retention_days`; call with 30 on open.
    pub fn purge_trash(&self, retention_days: u32) -> Result<u32, InksteadError> {
        self.with(|lib| Ok(lib.purge_trash(retention_days)?))
    }

    /// Opens a note by item path. A second open returns the same note.
    pub fn open_note(&self, path: String) -> Result<Arc<InkNote>, InksteadError> {
        let inner = self.with(|lib| lib.open_note(&path))?;
        Ok(Arc::new(InkNote { inner }))
    }

    /// The reading view (HTML fragment) of a note's text.
    pub fn markdown_html(&self, text: String, note_path: String) -> Result<String, InksteadError> {
        self.with(|lib| Ok(lib.markdown_html(&text, &note_path)?))
    }

    /// Opens or creates `<cache_dir>/index.sqlite` (app-private storage,
    /// one folder per library, never inside the library).
    pub fn attach_index(&self, cache_dir: String) -> Result<IndexStatus, InksteadError> {
        self.with(|lib| Ok(lib.attach_index(&cache_dir)?.into()))
    }

    /// Re-reads changed files into the index. Call on open and when the
    /// app returns to the foreground, off the main thread.
    pub fn reindex(&self) -> Result<IndexStatus, InksteadError> {
        self.with(|lib| Ok(lib.reindex()?.into()))
    }

    /// Progress of the running (or last) reindex.
    pub fn index_status(&self) -> IndexStatus {
        self.with(|lib| lib.index_status().into())
    }

    /// Full-text search; see core/README.md for the query syntax.
    pub fn search(&self, query: String, limit: u32) -> Result<Vec<SearchHit>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .search(&query, limit)?
                .into_iter()
                .map(|h| SearchHit {
                    path: h.path,
                    title: h.title,
                    kind: h.kind.into(),
                    snippet: h.snippet,
                    line: h.line,
                })
                .collect())
        })
    }

    /// Fuzzy match on names; an empty query gives the recents.
    pub fn quick_switch(
        &self,
        query: String,
        limit: u32,
    ) -> Result<Vec<LibraryItem>, InksteadError> {
        self.with(|lib| Ok(items(lib.quick_switch(&query, limit)?)))
    }

    pub fn mark_opened(&self, path: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.mark_opened(&path)?))
    }

    pub fn recent(&self, limit: u32) -> Result<Vec<LibraryItem>, InksteadError> {
        self.with(|lib| Ok(items(lib.recent(limit)?)))
    }

    pub fn backlinks(&self, path: String) -> Result<Vec<LinkRef>, InksteadError> {
        self.with(|lib| Ok(lib.backlinks(&path)?.into_iter().map(Into::into).collect()))
    }

    pub fn unlinked_mentions(&self, path: String) -> Result<Vec<LinkRef>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .unlinked_mentions(&path)?
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    /// The item path a link target reaches from the note `from_path`.
    pub fn resolve_link(
        &self,
        target: String,
        from_path: String,
    ) -> Result<Option<String>, InksteadError> {
        self.with(|lib| Ok(lib.resolve_link(&target, &from_path)?))
    }

    /// All tags with counts (parents count their children's items).
    pub fn tags(&self) -> Result<Vec<TagCount>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .tags()?
                .into_iter()
                .map(|t| TagCount {
                    tag: t.tag,
                    count: t.count,
                })
                .collect())
        })
    }

    /// Items with the tag or a tag below it.
    pub fn items_with_tag(&self, tag: String) -> Result<Vec<LibraryItem>, InksteadError> {
        self.with(|lib| Ok(items(lib.items_with_tag(&tag)?)))
    }

    /// Renames a tag and its descendants in accessible Markdown notes.
    pub fn rename_tag(
        &self,
        old_tag: String,
        new_tag: String,
    ) -> Result<TagOperationReport, InksteadError> {
        self.with(|lib| {
            lib.rename_tag(&old_tag, &new_tag)
                .map(Into::into)
                .map_err(Into::into)
        })
    }

    /// Merges a tag and its descendants, deduplicating the resulting tags.
    pub fn merge_tags(
        &self,
        source_tag: String,
        target_tag: String,
    ) -> Result<TagOperationReport, InksteadError> {
        self.with(|lib| {
            lib.merge_tags(&source_tag, &target_tag)
                .map(Into::into)
                .map_err(Into::into)
        })
    }

    /// Removes the exact tag and returns whether the note changed.
    pub fn remove_tag_from_note(&self, path: String, tag: String) -> Result<bool, InksteadError> {
        self.with(|lib| lib.remove_tag_from_note(&path, &tag).map_err(Into::into))
    }

    /// Lists the searches saved in this library.
    pub fn list_saved_searches(&self) -> Result<Vec<SavedSearch>, InksteadError> {
        self.with(|lib| {
            lib.list_saved_searches()
                .map(|searches| searches.into_iter().map(Into::into).collect())
                .map_err(Into::into)
        })
    }

    /// Creates a search with an empty id or saves it under its existing id.
    pub fn save_search(&self, search: SavedSearch) -> Result<SavedSearch, InksteadError> {
        self.with(|lib| {
            lib.save_search(search.into())
                .map(Into::into)
                .map_err(Into::into)
        })
    }

    /// Deletes a saved search by id.
    pub fn delete_saved_search(&self, id: String) -> Result<(), InksteadError> {
        self.with(|lib| lib.delete_saved_search(&id).map_err(Into::into))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::open_library;

    #[test]
    fn tag_operations_and_saved_searches_round_trip_through_bindings() {
        let dir = tempfile::tempdir().unwrap();
        let lib = open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let item = lib.create_note("".into(), "Lesson".into()).unwrap();
        let note = lib.open_note(item.path.clone()).unwrap();
        note.replace(0, 0, "#subject/child #destination/child\n".into())
            .unwrap();
        note.save().unwrap();
        let report = lib.rename_tag("subject".into(), "renamed".into()).unwrap();
        assert_eq!((report.changed_notes, report.skipped_locked_notes), (1, 0));
        assert_eq!(
            lib.merge_tags("renamed".into(), "destination".into())
                .unwrap()
                .changed_notes,
            1
        );
        assert!(
            lib.remove_tag_from_note(item.path, "destination/child".into())
                .unwrap()
        );
        assert!(!note.text().contains("#destination/child"));

        let saved = lib
            .save_search(SavedSearch {
                id: String::new(),
                name: "Lesson search".into(),
                query: "lesson".into(),
                folder: Some("Courses".into()),
                tag: Some("subject/child".into()),
                kind: Some("note".into()),
            })
            .unwrap();
        let updated = lib
            .save_search(SavedSearch {
                folder: None,
                ..saved
            })
            .unwrap();
        assert_eq!(
            lib.list_saved_searches().unwrap().as_slice(),
            std::slice::from_ref(&updated)
        );
        lib.delete_saved_search(updated.id).unwrap();
        assert!(lib.list_saved_searches().unwrap().is_empty());
    }

    fn name_sort() -> SortOrder {
        SortOrder {
            field: SortField::Name,
            ascending: true,
            folders_first: true,
        }
    }

    #[test]
    fn library_api_round_trip() {
        let dir = tempfile::tempdir().unwrap();
        let cache = tempfile::tempdir().unwrap();
        let lib = open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        let status = lib
            .attach_index(cache.path().to_string_lossy().into_owned())
            .unwrap();
        assert!(!status.ready);
        let folder = lib.create_folder("".into(), "Courses".into()).unwrap();
        assert_eq!(folder.kind, ItemKind::Folder);
        let a = lib
            .create_note("Courses".into(), "Lesson 2".into())
            .unwrap();
        lib.create_note("Courses".into(), "Lesson 10".into())
            .unwrap();
        let book = lib
            .create_notebook_in("Courses".into(), "Sketches".into())
            .unwrap();
        assert!(lib.open_notebook(book.notebook_id.clone().unwrap()).is_ok());
        let list = lib.list_folder("Courses".into(), name_sort()).unwrap();
        let names: Vec<&str> = list.iter().map(|i| i.name.as_str()).collect();
        assert_eq!(names, ["Lesson 2", "Lesson 10", "Sketches"]);
        assert_eq!(lib.item(a.path.clone()).unwrap(), list[0]);

        let note = lib.open_note(a.path.clone()).unwrap();
        assert_eq!(note.title(), "Lesson 2");
        note.replace(
            note.text().encode_utf16().count() as u32,
            0,
            "See [[Lesson 10]] #bio/cell\n".into(),
        )
        .unwrap();
        assert!(matches!(
            note.replace(1000, 0, "x".into()),
            Err(InksteadError::InvalidArgument { .. })
        ));
        assert!(note.can_undo());
        note.save().unwrap();
        assert_eq!(lib.reindex().unwrap().total, 3);
        assert!(lib.index_status().ready);
        let hits = lib.search("tag:#bio see".into(), 10).unwrap();
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].snippet, "\u{2}See\u{3} Lesson 10 #bio/cell");
        let back = lib.backlinks("Courses/Lesson 10.md".into()).unwrap();
        assert_eq!(back[0].source_path, "Courses/Lesson 2.md");
        assert_eq!(lib.tags().unwrap()[1].tag, "bio/cell");
        assert_eq!(lib.items_with_tag("bio".into()).unwrap().len(), 1);
        assert_eq!(
            lib.resolve_link("Lesson 10".into(), a.path.clone())
                .unwrap()
                .as_deref(),
            Some("Courses/Lesson 10.md")
        );
        lib.mark_opened(a.path.clone()).unwrap();
        assert_eq!(lib.recent(5).unwrap()[0].path, a.path);
        assert_eq!(
            lib.quick_switch("les10".into(), 5).unwrap()[0].name,
            "Lesson 10"
        );
        assert!(lib.unlinked_mentions(a.path.clone()).unwrap().is_empty());

        let renamed = lib
            .rename_item("Courses/Lesson 10.md".into(), "Lesson 3".into())
            .unwrap();
        assert_eq!(renamed.path, "Courses/Lesson 3.md");
        assert!(note.text().contains("[[Lesson 3]]"));
        let moved = lib.move_item(a.path.clone(), "".into()).unwrap();
        assert_eq!(note.path(), moved.path);
        assert!(matches!(
            lib.move_item("Courses".into(), "Courses".into()),
            Err(InksteadError::InvalidArgument { .. })
        ));

        let html = lib.markdown_html(note.text(), note.path()).unwrap();
        assert!(html.contains("inkstead://open?path=Courses%2FLesson%203.md"));
        assert!(markdown_html(note.text(), note.path()).contains("<h1>Lesson 2</h1>"));
        assert!(core::markdown_html_standalone("[[x]]", "a.md").contains("unresolved"));
        assert!(
            markdown_spans("**b**".into())
                .iter()
                .any(|s| s.kind == MdSpanKind::Bold)
        );
        assert_eq!(note_properties("---\na: 1\n---\n".into())[0].value, "1");

        let entry = lib.trash_item(moved.path.clone()).unwrap();
        assert_eq!(entry.days_left, 30);
        assert_eq!(lib.list_trash().unwrap(), vec![entry.clone()]);
        assert_eq!(lib.restore_trash(entry.id).unwrap().path, moved.path);
        let entry = lib.trash_item(moved.path.clone()).unwrap();
        lib.delete_trash(entry.id).unwrap();
        lib.trash_item("Courses".into()).unwrap();
        assert_eq!(lib.purge_trash(30).unwrap(), 0);
        lib.empty_trash().unwrap();
        assert!(lib.list_trash().unwrap().is_empty());

        let src_dir = tempfile::tempdir().unwrap();
        let src = src_dir.path().join("import.txt");
        std::fs::write(&src, "hello").unwrap();
        let imported = lib
            .import_file(src.to_string_lossy().into_owned(), "".into())
            .unwrap();
        assert_eq!(imported.kind, ItemKind::Note);
        assert!(matches!(
            lib.open_note("nope.md".into()),
            Err(InksteadError::NotFound { .. })
        ));
    }
}
