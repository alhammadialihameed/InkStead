// SPDX-License-Identifier: GPL-3.0-or-later

//! Knowledge base (M6), the same API as the UniFFI bindings: rich Markdown
//! blocks, code highlighting, the render cache, callout types and KaTeX
//! macros, templates, daily notes, database views (Bases), quick capture
//! and handwriting blocks in notes. Text offsets are UTF-16 code units.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use std::collections::HashMap;

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::Buffer;

use crate::library::LibraryItem;
use crate::{InkLibrary, to_js_error};

#[napi(string_enum = "lowercase")]
pub enum MdBlockKind {
    Math,
    Mermaid,
    Code,
    Callout,
    Columns,
    Div,
    Base,
    Dataview,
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

#[napi(object)]
pub struct MdColumn {
    pub start: u32,
    pub end: u32,
    /// Share of the width, 0 to 1.
    pub width: f64,
}

#[napi(object)]
pub struct MdBlock {
    pub start: u32,
    pub end: u32,
    pub content_start: u32,
    pub content_end: u32,
    pub kind: MdBlockKind,
    pub info: String,
    pub title: String,
    /// -1 folded, 0 not foldable, 1 foldable and open.
    pub fold: i32,
    pub color: Option<String>,
    pub depth: u32,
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
        fold: i32::from(b.fold),
        color: b.color,
        depth: u32::from(b.depth),
        columns: b
            .columns
            .into_iter()
            .map(|c| MdColumn {
                start: c.start,
                end: c.end,
                width: f64::from(c.width),
            })
            .collect(),
    }
}

#[napi]
pub fn markdown_blocks(text: String) -> Vec<MdBlock> {
    core::markdown::blocks::blocks(&text)
        .into_iter()
        .map(block)
        .collect()
}

#[napi(object)]
pub struct CodeSpan {
    pub start: u32,
    pub end: u32,
    pub color: String,
    pub bold: bool,
    pub italic: bool,
}

#[napi]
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

#[napi]
pub fn code_languages() -> Vec<String> {
    core::markdown::highlight::languages()
}

/// Empty when the SVG cannot be read.
#[napi]
pub fn svg_to_png(svg: String, scale: f64) -> Buffer {
    core::render::svg_to_png(&svg, scale as f32).into()
}

#[napi]
pub fn format_date(pattern: String, ms: i64, lang: String) -> String {
    core::templates::format_date(&pattern, ms, &lang)
}

#[napi(object)]
pub struct CalloutType {
    pub name: String,
    pub aliases: Vec<String>,
    pub icon: String,
    pub color: String,
}

#[napi(object)]
pub struct TemplatePrompt {
    pub key: String,
    pub question: String,
    pub options: Vec<String>,
}

#[napi(object)]
pub struct TemplateContext {
    pub title: String,
    pub folder: String,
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

#[napi(object)]
pub struct TemplateResult {
    pub text: String,
    pub cursor: Option<u32>,
    pub prompts: Vec<TemplatePrompt>,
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

#[napi(object)]
pub struct BaseView {
    pub name: String,
    pub kind: String,
    pub group_by: Option<String>,
}

#[napi(object)]
pub struct BaseRow {
    pub path: String,
    pub cells: Vec<String>,
    pub group: String,
    pub cover: Option<String>,
}

#[napi(object)]
pub struct BaseResult {
    pub views: Vec<BaseView>,
    pub columns: Vec<String>,
    pub titles: Vec<String>,
    pub rows: Vec<BaseRow>,
    pub groups: Vec<String>,
    pub unsupported: Option<String>,
    pub read_only: bool,
}

#[napi(object)]
pub struct InkBlockRef {
    pub start: u32,
    pub end: u32,
    pub svg_path: String,
    pub inkj_path: String,
    pub editable: bool,
}

fn items(list: Vec<core::LibraryItem>) -> Vec<LibraryItem> {
    list.into_iter().map(Into::into).collect()
}

#[napi]
impl InkLibrary {
    /// With this library's custom callouts.
    #[napi]
    pub fn markdown_blocks(&self, text: String) -> Vec<MdBlock> {
        self.with(|lib| {
            core::markdown::blocks::blocks_with(&text, &lib.custom_callouts())
                .into_iter()
                .map(block)
                .collect()
        })
    }

    #[napi]
    pub fn render_cache_get(&self, key: String) -> Option<String> {
        self.with(|lib| lib.render_cache_get(&key))
    }

    #[napi]
    pub fn render_cache_put(&self, key: String, value: String) -> Result<()> {
        self.with(|lib| lib.render_cache_put(&key, &value).map_err(to_js_error))
    }

    #[napi]
    pub fn render_key(&self, kind: String, source: String, theme: String) -> Result<String> {
        self.with(|lib| lib.render_key(&kind, &source, &theme).map_err(to_js_error))
    }

    #[napi]
    pub fn markdown_html_themed(
        &self,
        text: String,
        note_path: String,
        theme: String,
    ) -> Result<String> {
        self.with(|lib| {
            lib.markdown_html_themed(&text, &note_path, &theme)
                .map_err(to_js_error)
        })
    }

    #[napi]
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

    #[napi]
    pub fn set_custom_callouts(&self, json: String) -> Result<()> {
        self.with(|lib| lib.set_custom_callouts(&json).map_err(to_js_error))
    }

    #[napi]
    pub fn katex_macros(&self) -> String {
        self.with(|lib| lib.katex_macros())
    }

    #[napi]
    pub fn set_katex_macros(&self, json: String) -> Result<()> {
        self.with(|lib| lib.set_katex_macros(&json).map_err(to_js_error))
    }

    #[napi]
    pub fn templates(&self) -> Result<Vec<LibraryItem>> {
        self.with(|lib| lib.templates().map(items).map_err(to_js_error))
    }

    #[napi]
    pub fn expand_template(
        &self,
        template_path: String,
        ctx: TemplateContext,
    ) -> Result<TemplateResult> {
        self.with(|lib| {
            lib.expand_template(&template_path, &ctx.into())
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn create_note_from_template(
        &self,
        parent: String,
        title: String,
        template_path: String,
        ctx: TemplateContext,
    ) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.create_note_from_template(&parent, &title, &template_path, &ctx.into())
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn insert_template(
        &self,
        note_path: String,
        at: u32,
        template_path: String,
        ctx: TemplateContext,
    ) -> Result<TemplateResult> {
        self.with(|lib| {
            lib.insert_template(&note_path, at, &template_path, &ctx.into())
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn set_folder_template(&self, folder: String, template_path: String) -> Result<()> {
        self.with(|lib| {
            lib.set_folder_template(&folder, &template_path)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn daily_note(&self, date: String) -> Result<LibraryItem> {
        self.with(|lib| lib.daily_note(&date).map(Into::into).map_err(to_js_error))
    }

    #[napi]
    pub fn daily_note_dates(&self, month: String) -> Result<Vec<String>> {
        self.with(|lib| lib.daily_note_dates(&month).map_err(to_js_error))
    }

    #[napi]
    pub fn adjacent_daily(&self, path: String, step: i32) -> Result<Option<LibraryItem>> {
        self.with(|lib| {
            lib.adjacent_daily(&path, step)
                .map(|i| i.map(Into::into))
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn base_query(
        &self,
        source: String,
        view: String,
        offset: u32,
        limit: u32,
    ) -> Result<BaseResult> {
        self.with(|lib| {
            let r = lib
                .base_query(&source, &view, offset, limit)
                .map_err(to_js_error)?;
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

    #[napi]
    pub fn set_note_property(&self, path: String, key: String, value: String) -> Result<()> {
        self.with(|lib| {
            lib.set_note_property(&path, &key, &value)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn create_note_in_group(
        &self,
        source: String,
        view: String,
        group: String,
        title: String,
    ) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.create_note_in_group(&source, &view, &group, &title)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn new_base(&self, parent: String, name: String, scope: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.new_base(&parent, &name, &scope)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn quick_capture(&self, kind: String, via: String) -> Result<LibraryItem> {
        self.with(|lib| {
            lib.quick_capture(&kind, &via)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    #[napi]
    pub fn ink_block_refs(&self, note_path: String, text: String) -> Result<Vec<InkBlockRef>> {
        self.with(|lib| {
            lib.ink_block_refs(&note_path, &text)
                .map(|list| {
                    list.into_iter()
                        .map(|r| InkBlockRef {
                            start: r.start,
                            end: r.end,
                            svg_path: r.svg_path,
                            inkj_path: r.inkj_path,
                            editable: r.editable,
                        })
                        .collect()
                })
                .map_err(to_js_error)
        })
    }
}
