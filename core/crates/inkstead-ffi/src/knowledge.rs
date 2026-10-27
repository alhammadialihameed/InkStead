// SPDX-License-Identifier: GPL-3.0-or-later

//! Knowledge base (M6): rich Markdown blocks, code highlighting, the render
//! cache, callout types and KaTeX macros, templates, daily notes, database
//! views (Bases), quick capture and handwriting blocks in notes.
//!
//! Text offsets are UTF-16 code units.

use std::collections::HashMap;

use inkstead_core as core;

use crate::library::LibraryItem;
use crate::{InkLibrary, InksteadError};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum MdBlockKind {
    /// `$$ ... $$` or a `math` fence.
    Math,
    Mermaid,
    /// Any other fenced code.
    Code,
    Callout,
    /// A Pandoc `columns` div; `columns` lists the columns.
    Columns,
    /// Any other fenced div (`::: name`).
    Div,
    /// A `base` fence (database view).
    Base,
    /// A `dataview` or `dataviewjs` fence, shown as source.
    Dataview,
    /// An embedded SVG (`![[x.svg]]`), a handwriting block when `x.inkj`
    /// is next to it (see `ink_block_refs`).
    InkBlock,
}

impl From<core::markdown::blocks::MdBlockKind> for MdBlockKind {
    fn from(k: core::markdown::blocks::MdBlockKind) -> Self {
        use core::markdown::blocks::MdBlockKind as K;
        match k {
            K::Math => MdBlockKind::Math,
            K::Mermaid => MdBlockKind::Mermaid,
            K::Code => MdBlockKind::Code,
            K::Callout => MdBlockKind::Callout,
            K::Columns => MdBlockKind::Columns,
            K::Div => MdBlockKind::Div,
            K::Base => MdBlockKind::Base,
            K::Dataview => MdBlockKind::Dataview,
            K::InkBlock => MdBlockKind::InkBlock,
        }
    }
}

/// One column of a `columns` block: its content range and its share of
/// the width (0 to 1).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct MdColumn {
    pub start: u32,
    pub end: u32,
    pub width: f32,
}

/// A rich block of a note.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct MdBlock {
    pub start: u32,
    pub end: u32,
    pub content_start: u32,
    pub content_end: u32,
    pub kind: MdBlockKind,
    /// The fence's language, the callout's type, the div's classes, or the
    /// embedded file.
    pub info: String,
    /// A callout's title.
    pub title: String,
    /// -1 folded, 0 not foldable, 1 foldable and open.
    pub fold: i8,
    /// A callout's color (`#RRGGBB`).
    pub color: Option<String>,
    /// Nesting depth, from 1.
    pub depth: u8,
    pub columns: Vec<MdColumn>,
}

fn block(b: core::markdown::blocks::MdBlock) -> MdBlock {
    MdBlock {
        start: b.start,
        end: b.end,
        content_start: b.content_start,
        content_end: b.content_end,
        kind: b.kind.into(),
        info: b.info,
        title: b.title,
        fold: b.fold,
        color: b.color,
        depth: b.depth,
        columns: b
            .columns
            .into_iter()
            .map(|c| MdColumn {
                start: c.start,
                end: c.end,
                width: c.width,
            })
            .collect(),
    }
}

/// The rich blocks of a note (built-in callout types; see
/// `InkLibrary.markdown_blocks` for the library's own).
#[uniffi::export]
pub fn markdown_blocks(text: String) -> Vec<MdBlock> {
    core::markdown::blocks::blocks(&text)
        .into_iter()
        .map(block)
        .collect()
}

/// A colored range of code.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CodeSpan {
    pub start: u32,
    pub end: u32,
    /// `#RRGGBB`.
    pub color: String,
    pub bold: bool,
    pub italic: bool,
}

/// Highlights lines `first_line` to `last_line` (from 0; a `last_line`
/// below `first_line` means to the end) of `code`. Offsets count from the
/// start of `code`. Unknown languages give no spans.
#[uniffi::export]
pub fn highlight_code(
    lang: String,
    code: String,
    dark: bool,
    first_line: u32,
    last_line: u32,
) -> Vec<CodeSpan> {
    core::markdown::highlight::highlight(&lang, &code, dark, first_line, last_line)
        .into_iter()
        .map(|s| CodeSpan {
            start: s.start,
            end: s.end,
            color: s.color,
            bold: s.bold,
            italic: s.italic,
        })
        .collect()
}

/// The languages `highlight_code` knows, by name.
#[uniffi::export]
pub fn code_languages() -> Vec<String> {
    core::markdown::highlight::languages()
}

/// A PNG of an SVG (Mermaid output for the live editor) at `scale`.
/// Empty when the SVG cannot be read.
#[uniffi::export]
pub fn svg_to_png(svg: String, scale: f32) -> Vec<u8> {
    core::render::svg_to_png(&svg, scale)
}

/// Formats Unix milliseconds (the device's zone) with a Moment format
/// (`dddd D MMMM YYYY`) in `en`, `nl` or `ar` (`ar-arab` for Eastern
/// Arabic digits).
#[uniffi::export]
pub fn format_date(pattern: String, ms: i64, lang: String) -> String {
    core::templates::format_date(&pattern, ms, &lang)
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CalloutType {
    pub name: String,
    pub aliases: Vec<String>,
    /// A Lucide icon name.
    pub icon: String,
    /// `#RRGGBB`.
    pub color: String,
}

/// A question a template asks (`{{prompt:...}}`, `{{select:...}}`).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TemplatePrompt {
    /// Put the answer under this key in `TemplateContext.answers`.
    pub key: String,
    pub question: String,
    /// For a select; empty for free text.
    pub options: Vec<String>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq, uniffi::Record)]
pub struct TemplateContext {
    pub title: String,
    pub folder: String,
    /// 0 for now.
    pub now_ms: i64,
    pub lang: String,
    pub clipboard: String,
    pub answers: HashMap<String, String>,
}

impl From<TemplateContext> for core::templates::TemplateContext {
    fn from(c: TemplateContext) -> Self {
        core::templates::TemplateContext {
            title: c.title,
            folder: c.folder,
            now_ms: c.now_ms,
            lang: c.lang,
            clipboard: c.clipboard,
            answers: c.answers,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct TemplateResult {
    pub text: String,
    /// Where the cursor goes (UTF-16), from `{{cursor}}`.
    pub cursor: Option<u32>,
    /// Questions to ask; call again with the answers.
    pub prompts: Vec<TemplatePrompt>,
    /// Shown when the template has code Inkstead does not run.
    pub warning: Option<String>,
}

impl From<core::templates::TemplateResult> for TemplateResult {
    fn from(r: core::templates::TemplateResult) -> Self {
        TemplateResult {
            text: r.text,
            cursor: r.cursor,
            prompts: r
                .prompts
                .into_iter()
                .map(|p| TemplatePrompt {
                    key: p.key,
                    question: p.question,
                    options: p.options,
                })
                .collect(),
            warning: r.warning,
        }
    }
}

fn items(list: Vec<core::LibraryItem>) -> Vec<LibraryItem> {
    list.into_iter().map(Into::into).collect()
}

#[uniffi::export]
impl InkLibrary {
    /// The rich blocks of a note, with this library's custom callouts.
    pub fn markdown_blocks(&self, text: String) -> Vec<MdBlock> {
        self.with(|lib| {
            core::markdown::blocks::blocks_with(&text, &lib.custom_callouts())
                .into_iter()
                .map(block)
                .collect()
        })
    }

    /// Rendered KaTeX or Mermaid output by key (app-private storage).
    pub fn render_cache_get(&self, key: String) -> Option<String> {
        self.with(|lib| lib.render_cache_get(&key))
    }

    pub fn render_cache_put(&self, key: String, value: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.render_cache_put(&key, &value)?))
    }

    /// The cache key for `source`: `kind` is `inline`, `display` or
    /// `mermaid`; `theme` (`light`, `dark`, `contrast`) counts for Mermaid.
    /// The reading view uses the same keys (`data-key`).
    pub fn render_key(
        &self,
        kind: String,
        source: String,
        theme: String,
    ) -> Result<String, InksteadError> {
        self.with(|lib| Ok(lib.render_key(&kind, &source, &theme)?))
    }

    /// `markdown_html` with Mermaid diagrams for a theme (`light`, `dark`,
    /// `contrast`).
    pub fn markdown_html_themed(
        &self,
        text: String,
        note_path: String,
        theme: String,
    ) -> Result<String, InksteadError> {
        self.with(|lib| Ok(lib.markdown_html_themed(&text, &note_path, &theme)?))
    }

    /// Built-in and custom callout types.
    pub fn callout_types(&self) -> Vec<CalloutType> {
        self.with(|lib| {
            lib.callout_types()
                .into_iter()
                .map(|t| CalloutType {
                    name: t.name,
                    aliases: t.aliases,
                    icon: t.icon,
                    color: t.color,
                })
                .collect()
        })
    }

    /// Sets the custom callout types: a JSON array of
    /// `{name, aliases, icon, color}`.
    pub fn set_custom_callouts(&self, json: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.set_custom_callouts(&json)?))
    }

    /// The KaTeX macros, a JSON object.
    pub fn katex_macros(&self) -> String {
        self.with(|lib| lib.katex_macros())
    }

    pub fn set_katex_macros(&self, json: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.set_katex_macros(&json)?))
    }

    /// The notes in the templates folder.
    pub fn templates(&self) -> Result<Vec<LibraryItem>, InksteadError> {
        self.with(|lib| Ok(items(lib.templates()?)))
    }

    /// Expands a template. When `prompts` is not empty, ask and call again
    /// with the answers.
    pub fn expand_template(
        &self,
        template_path: String,
        ctx: TemplateContext,
    ) -> Result<TemplateResult, InksteadError> {
        self.with(|lib| Ok(lib.expand_template(&template_path, &ctx.into())?.into()))
    }

    /// A note from a template (`""` for the folder's default).
    pub fn create_note_from_template(
        &self,
        parent: String,
        title: String,
        template_path: String,
        ctx: TemplateContext,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .create_note_from_template(&parent, &title, &template_path, &ctx.into())?
                .into())
        })
    }

    /// The note's new text with the template inserted at `at` (UTF-16);
    /// apply it with `InkNote.set_text`.
    pub fn insert_template(
        &self,
        note_path: String,
        at: u32,
        template_path: String,
        ctx: TemplateContext,
    ) -> Result<TemplateResult, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .insert_template(&note_path, at, &template_path, &ctx.into())?
                .into())
        })
    }

    /// Sets (or with `""` clears) a folder's default template.
    pub fn set_folder_template(
        &self,
        folder: String,
        template_path: String,
    ) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.set_folder_template(&folder, &template_path)?))
    }

    /// Opens or creates the daily note of `date` (`YYYY-MM-DD`, `""` for
    /// today).
    pub fn daily_note(&self, date: String) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.daily_note(&date)?.into()))
    }

    /// Days of `month` (`YYYY-MM`) with a daily note.
    pub fn daily_note_dates(&self, month: String) -> Result<Vec<String>, InksteadError> {
        self.with(|lib| Ok(lib.daily_note_dates(&month)?))
    }

    /// The daily note `step` notes after (negative: before) `path`.
    pub fn adjacent_daily(
        &self,
        path: String,
        step: i32,
    ) -> Result<Option<LibraryItem>, InksteadError> {
        self.with(|lib| Ok(lib.adjacent_daily(&path, step)?.map(Into::into)))
    }

    /// Runs a view (`""` for the first) of a base: `x.base`, or
    /// `note.md#<index>` for the index-th `base` block of a note. Rows
    /// `offset` to `offset + limit` (0 for all).
    pub fn base_query(
        &self,
        source: String,
        view: String,
        offset: u32,
        limit: u32,
    ) -> Result<BaseResult, InksteadError> {
        self.with(|lib| {
            let r = lib.base_query(&source, &view, offset, limit)?;
            Ok(BaseResult {
                views: r
                    .views
                    .into_iter()
                    .map(|v| BaseView {
                        name: v.name,
                        kind: v.kind,
                        group_by: v.group_by,
                    })
                    .collect(),
                columns: r.columns,
                titles: r.titles,
                rows: r
                    .rows
                    .into_iter()
                    .map(|x| BaseRow {
                        path: x.path,
                        cells: x.cells,
                        group: x.group,
                        cover: x.cover,
                    })
                    .collect(),
                groups: r.groups,
                unsupported: r.unsupported,
                read_only: r.read_only,
            })
        })
    }

    /// Sets a note property (`""` removes it; a JSON array gives a list).
    pub fn set_note_property(
        &self,
        path: String,
        key: String,
        value: String,
    ) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.set_note_property(&path, &key, &value)?))
    }

    /// A new note in a kanban column of a base view.
    pub fn create_note_in_group(
        &self,
        source: String,
        view: String,
        group: String,
        title: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .create_note_in_group(&source, &view, &group, &title)?
                .into())
        })
    }

    /// A new `.base` file over the notes in `scope` (`""`: everything).
    pub fn new_base(
        &self,
        parent: String,
        name: String,
        scope: String,
    ) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.new_base(&parent, &name, &scope)?.into()))
    }

    /// A note (`kind` `note`) or notebook (`notebook`) in the inbox, named
    /// after the moment; `via` is recorded (`widget`, `shortcut`, `tile`,
    /// `lockscreen`).
    pub fn quick_capture(&self, kind: String, via: String) -> Result<LibraryItem, InksteadError> {
        self.with(|lib| Ok(lib.quick_capture(&kind, &via)?.into()))
    }

    /// The handwriting blocks of a note's text: embedded SVGs with an
    /// `.inkj` next to them.
    pub fn ink_block_refs(
        &self,
        note_path: String,
        text: String,
    ) -> Result<Vec<InkBlockRef>, InksteadError> {
        self.with(|lib| {
            Ok(lib
                .ink_block_refs(&note_path, &text)?
                .into_iter()
                .map(|r| InkBlockRef {
                    start: r.start,
                    end: r.end,
                    svg_path: r.svg_path,
                    inkj_path: r.inkj_path,
                    editable: r.editable,
                })
                .collect())
        })
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct BaseView {
    pub name: String,
    /// `table`, `kanban`, `list` or `cards`.
    pub kind: String,
    pub group_by: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct BaseRow {
    pub path: String,
    pub cells: Vec<String>,
    pub group: String,
    pub cover: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct BaseResult {
    pub views: Vec<BaseView>,
    pub columns: Vec<String>,
    pub titles: Vec<String>,
    pub rows: Vec<BaseRow>,
    pub groups: Vec<String>,
    /// Set when the base uses something not supported; then no rows.
    pub unsupported: Option<String>,
    pub read_only: bool,
}

/// A handwriting block in a note.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct InkBlockRef {
    /// UTF-16 range of the embed line.
    pub start: u32,
    pub end: u32,
    pub svg_path: String,
    pub inkj_path: String,
    pub editable: bool,
}
