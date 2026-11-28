// SPDX-License-Identifier: GPL-3.0-or-later

//! The sources of a note's views (flow 14, S5): what a view is made from,
//! and the legend of the numbers it cites.
//!
//! A note's sources are its own text (a note), its pages (a notebook) or
//! the file (a PDF or picture), plus web pages added to its views. A web
//! source is kept as a Markdown file in `<Note>.views/Sources/`, with the
//! properties `source` (the address) and `added` (milliseconds), then the
//! page's readable part without pictures. It syncs like the views and is
//! encrypted when the note is.
//!
//! Adding a web source fetches the page once, the way "Save as note"
//! does, and only when the person asked for that page (see
//! [`Assistant::add_web_source`]). The core only takes public addresses,
//! also after redirects ([`crate::document::webnote::check_web_url`]).

use serde::{Deserialize, Serialize};

use super::model::AiError;
use super::plan::PlanItem;
use super::sources::Anchor;
use super::switches::AiSwitch;
use super::view_media::MediaKind;
use super::views::{body_of, properties, property, views_folder};
use super::{Assistant, lock};
use crate::document::webnote::{
    MAX_PAGE, PageFetcher, article_markdown, check_web_url, host_of, no_readable_part, readable,
    source_of,
};
use crate::paths;
use crate::tree::ItemKind;

/// The folder inside `<Note>.views` that keeps the web sources.
pub const SOURCES_DIR: &str = "Sources";

/// What a source of a note is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum NoteSourceKind {
    /// The text of a Markdown note.
    Note,
    /// A page of a notebook.
    Page,
    /// A PDF, picture or other file the note is.
    Pdf,
    /// A recording of a notebook: its transcript.
    Recording,
    /// A picture on a page or in a note: the text read from it, or its
    /// alt text.
    Picture,
    /// A web page added to the views.
    Web,
}

impl NoteSourceKind {
    pub fn as_str(self) -> &'static str {
        match self {
            NoteSourceKind::Note => "note",
            NoteSourceKind::Page => "page",
            NoteSourceKind::Pdf => "pdf",
            NoteSourceKind::Recording => "recording",
            NoteSourceKind::Picture => "picture",
            NoteSourceKind::Web => "web",
        }
    }
}

/// One source in the Views panel's list.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NoteSource {
    /// `note`, `pdf`, `page:<page id>`, `recording:<audio path>`,
    /// `picture:<picture path>` or `web:<file name>`.
    pub id: String,
    pub kind: NoteSourceKind,
    /// The note's name, "Page 3" (the apps write their own from `page_id`)
    /// or the web page's title.
    pub title: String,
    /// The item path: the note, the notebook, the recording's or picture's
    /// file, or the web source's file.
    pub path: String,
    pub page_id: Option<String>,
    /// A web source's address.
    pub url: Option<String>,
    pub added_ms: i64,
}

/// One number of a view's legend.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ViewSource {
    pub n: u32,
    pub title: String,
    /// The item path the number points into.
    pub path: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub page_id: Option<String>,
}

impl ViewSource {
    pub(super) fn of(item: &PlanItem) -> ViewSource {
        ViewSource {
            n: item.n,
            title: item.label.clone(),
            path: item.path.clone(),
            page_id: match &item.anchor {
                Anchor::Page { page_id, .. } => Some(page_id.clone()),
                _ => None,
            },
        }
    }
}

/// The numbers one line of a view cites.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ViewLine {
    /// The line of the view's text after its properties, from 0 (the
    /// `# Name` heading is line 0).
    pub line: u32,
    pub refs: Vec<u32>,
}

/// A view's legend and the numbers on each of its lines.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ViewSources {
    /// By number.
    pub legend: Vec<ViewSource>,
    /// Only the lines that cite something.
    pub lines: Vec<ViewLine>,
}

/// A web source's text, for the view's passages and version.
pub(super) struct WebText {
    pub path: String,
    pub title: String,
    pub text: String,
}

/// `Biology/Cells.md` keeps its web sources in `Biology/Cells.views/Sources`.
pub fn sources_folder(note_path: &str) -> String {
    paths::join(&views_folder(note_path), SOURCES_DIR)
}

/// The file of a web source.
pub fn web_source_markdown(url: &str, title: &str, added_ms: i64, body: &str) -> String {
    format!(
        "---\nsource: {url}\nadded: {added_ms}\n---\n# {}\n\n{}\n",
        title.trim(),
        body.trim()
    )
}

/// Leaves out pictures that point at the web, `![alt](https://…)`: a
/// source keeps text only, and showing it must not reach the network.
pub fn strip_web_pictures(markdown: &str) -> String {
    let mut out = String::with_capacity(markdown.len());
    let mut rest = markdown;
    while let Some(start) = rest.find("![") {
        out.push_str(&rest[..start]);
        let after = &rest[start..];
        let target = after
            .find("](")
            .filter(|i| !after[..*i].contains('\n'))
            .and_then(|i| after[i + 2..].find(')').map(|j| (i, i + 2 + j)));
        match target {
            Some((open, close))
                if after[open + 2..close]
                    .trim()
                    .trim_start_matches('<')
                    .starts_with("http") =>
            {
                rest = &after[close + 1..];
            }
            _ => {
                out.push_str("![");
                rest = &after[2..];
            }
        }
    }
    out.push_str(rest);
    out
}

/// The title of a source file: its first `# ` heading, else `fallback`.
fn heading_of(text: &str, fallback: &str) -> String {
    body_of(text)
        .lines()
        .find_map(|l| l.strip_prefix("# "))
        .map(|t| t.trim().to_owned())
        .filter(|t| !t.is_empty())
        .unwrap_or_else(|| fallback.to_owned())
}

/// The `[[target|n]]` numbers of one line, in order, each once.
fn refs_of(line: &str) -> Vec<(u32, String)> {
    let mut out: Vec<(u32, String)> = Vec::new();
    let mut rest = line;
    while let Some(start) = rest.find("[[") {
        let after = &rest[start + 2..];
        let Some(end) = after.find("]]") else { break };
        let inner = &after[..end];
        if let Some((target, n)) = inner.rsplit_once('|')
            && let Ok(n) = n.trim().parse::<u32>()
            && !out.iter().any(|(m, _)| *m == n)
        {
            out.push((n, target.to_owned()));
        }
        rest = &after[end + 2..];
    }
    out
}

fn file_stem(path: &str) -> Option<&str> {
    let name = paths::name(path);
    name.strip_suffix(".md.age")
        .or_else(|| name.strip_suffix(".md"))
}

impl Assistant {
    /// The web sources added to the views of `note`, with their text. A
    /// locked one has no text and is left out.
    pub(super) fn web_source_texts(&self, note: &str) -> Vec<WebText> {
        self.web_sources(note)
            .into_iter()
            .filter_map(|(source, text)| {
                let text = text?;
                Some(WebText {
                    path: source.path,
                    title: source.title,
                    text,
                })
            })
            .collect()
    }

    fn web_sources(&self, note: &str) -> Vec<(NoteSource, Option<String>)> {
        let folder = sources_folder(note);
        let Ok(items) = self
            .lib
            .list_folder(&folder, crate::tree::SortOrder::default())
        else {
            return Vec::new();
        };
        let mut out = Vec::new();
        for item in items {
            let Some(stem) = file_stem(&item.path).map(str::to_owned) else {
                continue;
            };
            let text = self.lib.open_note(&item.path).ok().map(|n| n.text());
            let (url, added, title) = match &text {
                Some(t) => {
                    let added = property(&properties(t), "added").parse().ok();
                    (source_of(t), added, heading_of(t, &stem))
                }
                None => (None, None, stem.clone()),
            };
            out.push((
                NoteSource {
                    id: format!("web:{stem}"),
                    kind: NoteSourceKind::Web,
                    title,
                    path: item.path.clone(),
                    page_id: None,
                    url,
                    added_ms: added.unwrap_or(item.created_ms),
                },
                text,
            ));
        }
        out.sort_by_key(|(s, _)| (s.added_ms, s.id.clone()));
        out
    }

    /// The sources of the note at `path`, for the Views panel: the note
    /// itself, or a notebook's pages, or the file, then the web sources in
    /// the order they were added.
    pub fn note_sources(&self, path: &str) -> Result<Vec<NoteSource>, AiError> {
        let rel = paths::normalize(path)?;
        let item = self.lib.item(&rel)?;
        let mut out = Vec::new();
        match item.kind {
            ItemKind::Note | ItemKind::Text => out.push(NoteSource {
                id: "note".into(),
                kind: NoteSourceKind::Note,
                title: item.name.clone(),
                path: item.path.clone(),
                page_id: None,
                url: None,
                added_ms: item.created_ms,
            }),
            ItemKind::Notebook => {
                if let Some(id) = &item.notebook_id {
                    let id = crate::ids::NotebookId::parse(id)
                        .map_err(|e| AiError::Invalid(e.to_string()))?;
                    let book = self.lib.open_notebook_shared(&id)?;
                    let pages = lock(&book).pages();
                    for (i, page) in pages.iter().enumerate() {
                        out.push(NoteSource {
                            id: format!("page:{}", page.id.as_str()),
                            kind: NoteSourceKind::Page,
                            title: format!("Page {}", i + 1),
                            path: item.path.clone(),
                            page_id: Some(page.id.as_str().to_owned()),
                            url: None,
                            added_ms: item.created_ms,
                        });
                    }
                }
            }
            ItemKind::File => out.push(NoteSource {
                id: "pdf".into(),
                kind: NoteSourceKind::Pdf,
                title: item.name.clone(),
                path: item.path.clone(),
                page_id: None,
                url: None,
                added_ms: item.created_ms,
            }),
            ItemKind::Folder | ItemKind::InkBlock => {
                return Err(AiError::Invalid("only a note has sources".into()));
            }
        }
        out.extend(self.media_of(&item).into_iter().map(|m| NoteSource {
            id: m.id,
            kind: match m.kind {
                MediaKind::Recording => NoteSourceKind::Recording,
                MediaKind::Picture => NoteSourceKind::Picture,
            },
            title: m.title,
            path: m.file,
            page_id: m.page_id,
            url: None,
            added_ms: item.created_ms,
        }));
        out.extend(self.web_sources(&item.path).into_iter().map(|(s, _)| s));
        Ok(out)
    }

    /// "Add a web page" to the views of the note at `path`: fetches `url`
    /// once and keeps its readable part, without pictures, in
    /// `<Note>.views/Sources/`. The same address twice gives the source
    /// already there. Fails with "no-readable-part" for a page that is
    /// mostly script, and with "network: …" when it could not be fetched.
    ///
    /// Consent: call it only on the person's own request, when they typed
    /// or pasted the address under "Add a web page" in the note's sources
    /// and tapped Add (DOC-16 step 1). That Add is the consent: the page is
    /// kept as text only, so no "Save as PDF" choice is shown there. Never
    /// call it on your own (no prefetching, no refresh in the background).
    /// Only what an anonymous visitor sees is fetched, with no cookies, and
    /// only public addresses: every redirect is checked too, and names
    /// that resolve to a local address are refused
    /// ([`HttpFetcher`](crate::document::webnote::HttpFetcher)).
    ///
    /// Blocking, up to 30 seconds: never call it on the main thread.
    pub fn add_web_source(
        &self,
        path: &str,
        url: &str,
        fetcher: &dyn PageFetcher,
    ) -> Result<NoteSource, AiError> {
        self.check_switch(AiSwitch::NoteViews)?;
        let rel = paths::normalize(path)?;
        let note = self.lib.item(&rel)?;
        if matches!(note.kind, ItemKind::Folder | ItemKind::InkBlock) {
            return Err(AiError::Invalid("only a note has sources".into()));
        }
        let encrypted = self.check_unlocked_for(&note.path)?;
        let url = url.trim();
        check_web_url(url)?;
        if let Some((same, _)) = self
            .web_sources(&note.path)
            .into_iter()
            .find(|(s, _)| s.url.as_deref() == Some(url))
        {
            return Ok(same);
        }
        let page = fetcher.get(url, MAX_PAGE)?;
        let html = String::from_utf8_lossy(&page.bytes).into_owned();
        let article = readable(&html, &page.url).ok_or_else(no_readable_part)?;
        let body = strip_web_pictures(&article_markdown(
            &article,
            &page.url,
            &mut |_: &str| -> Option<String> { None },
        ));
        let title = if article.title.trim().is_empty() {
            host_of(url)
        } else {
            article.title.trim().to_owned()
        };
        let views = self.ensure_views_folder(&note.path, encrypted)?;
        let folder = paths::join(&views, SOURCES_DIR);
        if self.lib.item(&folder).is_err() {
            self.lib.create_folder(&views, SOURCES_DIR)?;
        }
        let item = self
            .lib
            .create_note(&folder, &crate::util::safe_file_stem(&title))?;
        if encrypted && !item.path.ends_with(crate::vault::ENCRYPTED_EXT) {
            let _ = self.lib.trash_item(&item.path);
            return Err(AiError::Blocked(
                "The page would not be encrypted, so it was not added.".into(),
            ));
        }
        let added = crate::util::now_ms();
        let file = self.lib.open_note(&item.path)?;
        file.set_text(&web_source_markdown(url, &title, added, &body));
        file.save()?;
        let stem = file_stem(&item.path).unwrap_or_default().to_owned();
        Ok(NoteSource {
            id: format!("web:{stem}"),
            kind: NoteSourceKind::Web,
            title,
            path: item.path,
            page_id: None,
            url: Some(url.to_owned()),
            added_ms: added,
        })
    }

    /// Takes a web source off the note's views (to the trash). The note's
    /// own text, pages and file are not sources that can be removed.
    pub fn remove_source(&self, path: &str, id: &str) -> Result<(), AiError> {
        let rel = paths::normalize(path)?;
        if !id.starts_with("web:") {
            return Err(AiError::Invalid(
                "only a web page added to the views can be removed".into(),
            ));
        }
        let Some((source, _)) = self.web_sources(&rel).into_iter().find(|(s, _)| s.id == id) else {
            return Err(AiError::Invalid("no such source".into()));
        };
        self.lib.trash_item(&source.path)?;
        Ok(())
    }

    /// The legend of the view at `view_path` and the numbers each of its
    /// lines cites. A view numbers the sources it cites 1, 2, 3… in the
    /// order its text first cites them, with no gaps, and the numbers in
    /// its text are the same (f14-views: "1 · Pendulum lab, p. 2"). A view
    /// made before the legend was saved gets one from its links, with the
    /// numbers its links have.
    pub fn view_sources(&self, view_path: &str) -> Result<ViewSources, AiError> {
        let rel = paths::normalize(view_path)?;
        let text = self.lib.open_note(&rel)?.text();
        let mut legend: Vec<ViewSource> =
            serde_json::from_str(&property(&properties(&text), "sources")).unwrap_or_default();
        let mut lines = Vec::new();
        let mut targets: Vec<(u32, String)> = Vec::new();
        let mut fence = false;
        for (i, line) in body_of(&text).lines().enumerate() {
            if line.trim_start().starts_with("```") {
                fence = !fence;
                continue;
            }
            if fence {
                continue;
            }
            let refs = refs_of(line);
            if refs.is_empty() {
                continue;
            }
            lines.push(ViewLine {
                line: u32::try_from(i).unwrap_or(u32::MAX),
                refs: refs.iter().map(|(n, _)| *n).collect(),
            });
            for (n, target) in refs {
                if !targets.iter().any(|(m, _)| *m == n) {
                    targets.push((n, target));
                }
            }
        }
        if legend.is_empty() {
            legend = targets
                .into_iter()
                .map(|(n, target)| self.legend_from_link(n, &target))
                .collect();
        }
        legend.sort_by_key(|s| s.n);
        legend.dedup_by_key(|s| s.n);
        Ok(ViewSources { legend, lines })
    }

    /// A legend entry from a link target: `Biology/Cells#Heading`,
    /// `Biology.ink#p-…`, `Chapter3.pdf#page=4`.
    fn legend_from_link(&self, n: u32, target: &str) -> ViewSource {
        let (item, spot) = target.split_once('#').unwrap_or((target, ""));
        // Markdown links leave out `.md`.
        let path = [
            item.to_owned(),
            format!("{item}.md"),
            format!("{item}.md.age"),
        ]
        .into_iter()
        .find(|p| self.lib.item(p).is_ok())
        .unwrap_or_else(|| item.to_owned());
        let page_id = spot.starts_with("p-").then(|| spot.to_owned());
        let title = file_stem(&path)
            .unwrap_or_else(|| paths::name(&path))
            .to_owned();
        ViewSource {
            n,
            title,
            path,
            page_id,
        }
    }
}
