// SPDX-License-Identifier: GPL-3.0-or-later

//! Cards from handwriting (LRN-06): a lassoed part of a notebook page
//! becomes a side of a card, as an SVG of its strokes (or a PNG the app
//! made, when the selection holds a PDF or a picture), in a deck file with
//! a link back to the page. A card is a snapshot (Q-LRN-9): "Update from
//! source" draws its image again from the same strokes.
//!
//! The deck file's card table remembers each side's source:
//! `{"q":{"book":"Courses/Biology.ink","page":"p-…","strokes":["s-…"],
//! "bbox":[x0,y0,x1,y1],"file":"_media/….svg"},"a":{…}}`.

use std::collections::BTreeMap;
use std::fmt::Write as _;

use serde::{Deserialize, Serialize};

use crate::doc::note::{Note, note_doc_id};
use crate::edit::StrokeView;
use crate::error::{Error, Result};
use crate::ids::{NotebookId, PageId, StrokeId};
use crate::ink::{InkPoint, StrokeStyle};
use crate::library::{Library, NotebookKind};
use crate::paths;

/// Folder of card images, below the deck file's folder.
pub const MEDIA_DIR: &str = "_media";

/// Margin around a selection's image, pt.
const PAD: f64 = 4.0;

/// Part of a page picked with the lasso.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct InkSelection {
    pub notebook: String,
    pub page: String,
    pub strokes: Vec<String>,
    /// `[x0, y0, x1, y1]` on the page, pt.
    pub bbox: [f64; 4],
    /// The app's picture of the selection when it holds a PDF or an image
    /// (the core draws only ink), at most 2,048 px on the long side.
    pub png: Option<Vec<u8>>,
}

/// One side of a new card.
#[derive(Clone, Debug, PartialEq)]
pub enum InkSide {
    /// Lassoed on a page. With `text`, the recognized (and corrected)
    /// text goes on the card instead of the image.
    Selection {
        selection: InkSelection,
        text: Option<String>,
    },
    /// Typed.
    Text(String),
    /// Written in the panel's small writing area: strokes in its own
    /// coordinates (pt).
    Written(Vec<(StrokeStyle, Vec<InkPoint>)>),
}

/// A card to make from handwriting.
#[derive(Clone, Debug, PartialEq)]
pub struct NewInkCard {
    pub question: InkSide,
    pub answer: InkSide,
    /// The deck file; empty for the notebook's (`Flashcards/<notebook>.md`).
    pub deck_file: String,
    pub both_ways: bool,
    /// Draw the page's lines or grid behind the strokes.
    pub include_background: bool,
}

/// A card that was made.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct MadeCard {
    pub deck_file: String,
    pub block: String,
    /// First line of the card in the deck file.
    pub line: u32,
}

/// A card made from strokes on a page, for its icon on that page.
#[derive(Clone, Debug, PartialEq)]
pub struct PageCardMark {
    pub deck_file: String,
    pub block: String,
    /// `question` or `answer`.
    pub side: String,
    pub bbox: [f64; 4],
}

/// Where one side of a card came from.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub(crate) struct SideSource {
    pub book: String,
    pub page: String,
    pub strokes: Vec<String>,
    pub bbox: [f64; 4],
    /// The image, relative to the deck file's folder.
    pub file: String,
    #[serde(default)]
    pub background: bool,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub(crate) struct CardSource {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub q: Option<SideSource>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub a: Option<SideSource>,
}

/// An SVG of strokes inside `bbox` (page coordinates), with a little
/// margin, and the page's lines behind them when `pattern` is given.
pub fn strokes_svg(strokes: &[StrokeView], bbox: [f64; 4], pattern: Option<String>) -> String {
    let x0 = bbox[0] - PAD;
    let y0 = bbox[1] - PAD;
    let w = (bbox[2] - bbox[0]).max(1.0) + 2.0 * PAD;
    let h = (bbox[3] - bbox[1]).max(1.0) + 2.0 * PAD;
    let n = crate::ink::svg::num_pub;
    let mut out = String::new();
    let _ = writeln!(
        out,
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{}pt\" height=\"{}pt\" viewBox=\"{} {} {} {}\">",
        n(w),
        n(h),
        n(x0),
        n(y0),
        n(w),
        n(h)
    );
    if let Some(p) = pattern {
        let _ = writeln!(
            out,
            "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" fill=\"{}\"/>",
            n(x0),
            n(y0),
            n(w),
            n(h),
            crate::template::SVG_PAPER_COLOR
        );
        out.push_str(&p);
        out.push('\n');
    }
    for s in strokes {
        crate::ink::svg::write_stroke(&mut out, s);
    }
    out.push_str("</svg>\n");
    out
}

/// The bounding box of strokes, pt.
pub fn strokes_bbox(strokes: &[StrokeView]) -> Option<[f64; 4]> {
    let mut b: Option<[f64; 4]> = None;
    for s in strokes {
        let r = s.bbox;
        b = Some(match b {
            None => r,
            Some(o) => [
                o[0].min(r[0]),
                o[1].min(r[1]),
                o[2].max(r[2]),
                o[3].max(r[3]),
            ],
        });
    }
    b
}

/// Strokes drawn in the panel, as views to render.
fn written_views(strokes: &[(StrokeStyle, Vec<InkPoint>)]) -> Vec<StrokeView> {
    strokes
        .iter()
        .filter_map(|(style, points)| {
            let outline = crate::ink::geometry::outline(style, points, None);
            if outline.len() < 6 {
                return None;
            }
            let mut bbox = [f64::MAX, f64::MAX, f64::MIN, f64::MIN];
            for p in outline.chunks_exact(2) {
                bbox[0] = bbox[0].min(f64::from(p[0]));
                bbox[1] = bbox[1].min(f64::from(p[1]));
                bbox[2] = bbox[2].max(f64::from(p[0]));
                bbox[3] = bbox[3].max(f64::from(p[1]));
            }
            Some(StrokeView {
                id: StrokeId::generate(),
                style: style.clone(),
                bbox,
                outline,
                opacity: (crate::ink::geometry::tool_opacity(&style.tool)
                    * style.opacity.unwrap_or(1.0))
                .clamp(0.0, 1.0),
                layer: crate::ids::LayerId::main(),
                z: String::new(),
                shape: None,
                fill_outline: Vec::new(),
                fill_color: None,
                pattern: None,
                mirror_of: None,
                group: None,
            })
        })
        .collect()
}

/// A short slug for file names: letters and digits, lower case.
pub(crate) fn slug(s: &str) -> String {
    let mut out = String::new();
    for c in s.chars() {
        if c.is_alphanumeric() {
            out.extend(c.to_lowercase());
        } else if !out.ends_with('-') && !out.is_empty() {
            out.push('-');
        }
    }
    let out = out.trim_end_matches('-').to_owned();
    if out.is_empty() {
        "card".into()
    } else {
        out.chars().take(40).collect()
    }
}

/// A deck tag for a notebook name: `#flashcards/<name>` without spaces.
fn deck_tag_for(tag: &str, name: &str) -> String {
    let part: String = name
        .chars()
        .map(|c| if c.is_whitespace() { '-' } else { c })
        .filter(|c| c.is_alphanumeric() || matches!(c, '-' | '_'))
        .collect();
    if part.is_empty() {
        format!("#{tag}")
    } else {
        format!("#{tag}/{part}")
    }
}

/// What a page tells about itself for a card.
pub(crate) struct PageInfo {
    pub book_path: String,
    pub title: String,
    /// From 1.
    pub number: u32,
    pub template: String,
    pub width: f64,
    pub height: f64,
    pub rtl: bool,
    pub strokes: Vec<StrokeView>,
}

impl Library {
    /// A notebook's page: its place, template and strokes.
    pub(crate) fn page_info(&self, notebook: &str, page: &str) -> Result<PageInfo> {
        let id = NotebookId::parse(notebook).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        let page_id = PageId::parse(page).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        let book_path = self
            .list_notebooks()?
            .into_iter()
            .find(|n| n.kind == NotebookKind::Ink && n.id == notebook)
            .map(|n| n.path)
            .ok_or_else(|| Error::NotFound(format!("notebook {notebook}")))?;
        let book = self.open_notebook_shared(&id)?;
        let book = book.lock().unwrap_or_else(|e| e.into_inner());
        let summary = book.page_summary(&page_id)?;
        let editor = book.open_editor(&page_id)?;
        let strokes = editor.lock().unwrap_or_else(|e| e.into_inner()).strokes();
        Ok(PageInfo {
            book_path,
            title: book.title(),
            number: summary.index + 1,
            template: summary.template,
            width: summary.width,
            height: summary.height,
            rtl: book.direction() == crate::book::Direction::Rtl,
            strokes,
        })
    }

    pub(crate) fn notebook_title(&self, notebook: &str) -> Result<String> {
        let id = NotebookId::parse(notebook).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        let book = self.open_notebook_shared(&id)?;
        let title = book.lock().unwrap_or_else(|e| e.into_inner()).title();
        Ok(title)
    }

    /// The deck file of a notebook: `Flashcards/<title>.md`.
    pub fn default_deck_file(&self, notebook: &str) -> Result<String> {
        let title = self.notebook_title(notebook)?;
        Ok(format!(
            "Flashcards/{}.md",
            crate::util::safe_file_stem(&title)
        ))
    }

    /// Makes sure a deck file exists, with the deck tag on its first line.
    pub(crate) fn ensure_deck(&self, deck_file: &str, deck_name: &str) -> Result<String> {
        let rel = paths::normalize(deck_file)?;
        if self.item_id(&rel).is_none() {
            let parent = paths::parent(&rel).to_owned();
            if !parent.is_empty() && self.item_id(&parent).is_none() {
                let (grand, name) = (paths::parent(&parent), paths::name(&parent));
                self.create_folder(grand, name)?;
            }
            let name = paths::name(&rel);
            let title = name.strip_suffix(".md").unwrap_or(name);
            let item = self.create_note(&parent, title)?;
            let tag = deck_tag_for(&self.card_syntax().deck_tag, deck_name);
            self.edit_text(&item.path, |_| Some(format!("{tag}\n")))?;
            return Ok(item.path);
        }
        Ok(rel)
    }

    /// Writes a side's image next to the deck file and returns its embed
    /// and source.
    fn write_side(
        &self,
        deck_file: &str,
        side: &InkSide,
        include_background: bool,
        label: &str,
    ) -> Result<(String, Option<SideSource>)> {
        match side {
            InkSide::Text(t) => Ok((t.trim().to_owned(), None)),
            InkSide::Selection { text: Some(t), .. } if !t.trim().is_empty() => {
                Ok((t.trim().to_owned(), None))
            }
            InkSide::Written(strokes) => {
                let views = written_views(strokes);
                let Some(bbox) = strokes_bbox(&views) else {
                    return Err(Error::InvalidArgument("nothing written".into()));
                };
                let svg = strokes_svg(&views, bbox, None);
                let file = self.write_media(
                    deck_file,
                    &format!("{label}-written"),
                    "svg",
                    svg.as_bytes(),
                )?;
                Ok((format!("![[{file}]]"), None))
            }
            InkSide::Selection { selection, .. } => {
                let info = self.page_info(&selection.notebook, &selection.page)?;
                let stem = format!("{}-p{:03}", slug(&info.title), info.number);
                let (file, strokes) = match &selection.png {
                    Some(png) => (
                        self.write_media(deck_file, &stem, "png", png)?,
                        selection.strokes.clone(),
                    ),
                    None => {
                        let picked: Vec<StrokeView> = info
                            .strokes
                            .iter()
                            .filter(|s| selection.strokes.iter().any(|id| id == s.id.as_str()))
                            .cloned()
                            .collect();
                        let Some(bbox) = strokes_bbox(&picked) else {
                            return Err(Error::InvalidArgument("nothing selected".into()));
                        };
                        let pattern = include_background.then(|| {
                            crate::template::svg_pattern(
                                &info.template,
                                info.width,
                                info.height,
                                info.rtl,
                            )
                        });
                        let svg = strokes_svg(&picked, bbox, pattern);
                        (
                            self.write_media(deck_file, &stem, "svg", svg.as_bytes())?,
                            picked.iter().map(|s| s.id.as_str().to_owned()).collect(),
                        )
                    }
                };
                Ok((
                    format!("![[{file}]]"),
                    Some(SideSource {
                        book: info.book_path,
                        page: selection.page.clone(),
                        strokes,
                        bbox: selection.bbox,
                        file,
                        background: include_background,
                    }),
                ))
            }
        }
    }

    /// Writes an image to `_media/` next to the deck file, named by its
    /// content: `<stem>-<hash>.<ext>`. Returns the path from the deck
    /// file's folder.
    pub(crate) fn write_media(
        &self,
        deck_file: &str,
        stem: &str,
        ext: &str,
        bytes: &[u8],
    ) -> Result<String> {
        let hash = crate::util::hex(&blake3::hash(bytes).as_bytes()[..2]);
        let name = format!("{stem}-{hash}.{ext}");
        let folder = paths::parent(deck_file);
        let media = if folder.is_empty() {
            MEDIA_DIR.to_owned()
        } else {
            format!("{folder}/{MEDIA_DIR}")
        };
        let abs = paths::fs_path(self.root(), &media);
        std::fs::create_dir_all(&abs).map_err(|e| Error::Io {
            path: abs.clone(),
            source: e,
        })?;
        crate::util::write_atomic(&abs.join(&name), bytes)?;
        Ok(format!("{MEDIA_DIR}/{name}"))
    }

    /// Makes a card from handwriting and adds it to its deck file.
    pub fn make_ink_card(&self, card: &NewInkCard) -> Result<MadeCard> {
        let notebook = match (&card.question, &card.answer) {
            (InkSide::Selection { selection, .. }, _)
            | (_, InkSide::Selection { selection, .. }) => Some(selection.clone()),
            _ => None,
        };
        let (deck_file, deck_name, source_link) = match &notebook {
            Some(sel) => {
                let info = self.page_info(&sel.notebook, &sel.page)?;
                let file = if card.deck_file.trim().is_empty() {
                    self.default_deck_file(&sel.notebook)?
                } else {
                    card.deck_file.trim().to_owned()
                };
                let link = format!(
                    "[[{}#page={}|Source: {}, p. {}]]",
                    info.book_path, sel.page, info.title, info.number
                );
                (file, info.title, Some(link))
            }
            None => {
                if card.deck_file.trim().is_empty() {
                    return Err(Error::InvalidArgument("a deck file is needed".into()));
                }
                let f = card.deck_file.trim().to_owned();
                let name = paths::name(&f).trim_end_matches(".md").to_owned();
                (f, name, None)
            }
        };
        let deck_file = self.ensure_deck(&deck_file, &deck_name)?;
        let (q, qsrc) =
            self.write_side(&deck_file, &card.question, card.include_background, "q")?;
        let (a, asrc) = self.write_side(&deck_file, &card.answer, card.include_background, "a")?;
        if q.is_empty() || a.is_empty() {
            return Err(Error::InvalidArgument(
                "a card needs a question and an answer".into(),
            ));
        }
        let syntax = self.card_syntax();
        let sep = if card.both_ways {
            syntax.multi_both
        } else {
            syntax.multi
        };
        let mut block = format!("{q}\n{sep}\n{a}");
        if let Some(link) = source_link {
            block.push('\n');
            block.push_str(&link);
        }
        let block_id = self.append_block(&deck_file, &block)?;
        if qsrc.is_some() || asrc.is_some() {
            let src = CardSource { q: qsrc, a: asrc };
            self.set_block_source(
                &deck_file,
                &block_id.0,
                &serde_json::to_string(&src).unwrap_or_default(),
            )?;
        }
        Ok(MadeCard {
            deck_file,
            block: block_id.0,
            line: block_id.1,
        })
    }

    /// Adds a card block at the end of a deck file and returns its id and
    /// first line.
    pub(crate) fn append_block(&self, deck_file: &str, block: &str) -> Result<(String, u32)> {
        self.edit_text(deck_file, |text| {
            let mut t = text.trim_end_matches('\n').to_owned();
            if !t.is_empty() {
                t.push_str("\n\n");
            }
            t.push_str(block);
            t.push('\n');
            Some(t)
        })?;
        let cards = self.file_cards(deck_file)?;
        let (b, a) = cards
            .parsed
            .blocks
            .iter()
            .zip(&cards.ids)
            .next_back()
            .ok_or_else(|| Error::InvalidArgument("the card was not read back".into()))?;
        Ok((a.id.clone(), b.lines.start))
    }

    /// Takes a card that was just made out of its deck file again (Undo
    /// on the "Added to …" toast): its block and the blank line before it.
    /// False when the deck file has no such card any more.
    pub fn remove_card(&self, deck_file: &str, block: &str) -> Result<bool> {
        let rel = paths::normalize(deck_file)?;
        let cards = self.file_cards(&rel)?;
        let Some(range) = cards
            .parsed
            .blocks
            .iter()
            .zip(&cards.ids)
            .find(|(_, id)| id.id == block)
            .map(|(b, _)| b.range.clone())
        else {
            return Ok(false);
        };
        self.edit_text(&rel, |text| {
            let (start, end) = (range.start.min(text.len()), range.end.min(text.len()));
            let before = text[..start].trim_end_matches('\n');
            let after = text[end..].trim_start_matches('\n');
            let mut t = before.to_owned();
            if !after.is_empty() {
                if !t.is_empty() {
                    t.push_str("\n\n");
                }
                t.push_str(after);
            }
            if !t.is_empty() && !t.ends_with('\n') {
                t.push('\n');
            }
            Some(t)
        })?;
        Ok(true)
    }

    fn deck_note(&self, deck_file: &str) -> Result<(Note, Option<std::sync::Arc<Note>>)> {
        let id = self
            .item_id(deck_file)
            .ok_or_else(|| Error::NotFound(format!("note {deck_file}")))?;
        let note = Note::open(
            std::sync::Arc::clone(self.log()),
            note_doc_id(&id),
            deck_file.to_owned(),
            paths::fs_path(self.root(), deck_file),
            None,
        )?;
        Ok((note, self.open_note_if_live(deck_file)))
    }

    fn set_block_source(&self, deck_file: &str, block: &str, json: &str) -> Result<()> {
        let (note, live) = self.deck_note(deck_file)?;
        let update = note.set_card_source(block, json)?;
        if let Some(open) = live {
            open.apply_own_update(&update)?;
        }
        Ok(())
    }

    fn block_source(&self, deck_file: &str, block: &str) -> Result<Option<CardSource>> {
        let (note, _) = self.deck_note(deck_file)?;
        Ok(note
            .card_anchors()
            .into_iter()
            .find(|a| a.id == block)
            .and_then(|a| a.source)
            .and_then(|s| serde_json::from_str(&s).ok()))
    }

    /// Draws a handwriting card's images again from the same strokes.
    /// Fails, keeping the old images, when the strokes are gone.
    pub fn update_ink_card(&self, deck_file: &str, block: &str) -> Result<()> {
        let rel = paths::normalize(deck_file)?;
        let src = self
            .block_source(&rel, block)?
            .ok_or_else(|| Error::NotFound(format!("source of card {block}")))?;
        let mut renders: Vec<(String, String)> = Vec::new();
        for side in [&src.q, &src.a].into_iter().flatten() {
            if side.file.ends_with(".png") {
                return Err(Error::InvalidArgument(
                    "a card with a PDF or picture is updated by the app".into(),
                ));
            }
            let notebook = self
                .list_notebooks()?
                .into_iter()
                .find(|n| n.kind == NotebookKind::Ink && n.path == side.book)
                .ok_or_else(|| Error::NotFound("Source not found".into()))?;
            let info = self.page_info(&notebook.id, &side.page)?;
            let picked: Vec<StrokeView> = info
                .strokes
                .iter()
                .filter(|s| side.strokes.iter().any(|id| id == s.id.as_str()))
                .cloned()
                .collect();
            let Some(bbox) = strokes_bbox(&picked) else {
                return Err(Error::InvalidArgument("the source is empty".into()));
            };
            let pattern = side.background.then(|| {
                crate::template::svg_pattern(&info.template, info.width, info.height, info.rtl)
            });
            renders.push((side.file.clone(), strokes_svg(&picked, bbox, pattern)));
        }
        let folder = paths::parent(&rel);
        for (file, svg) in renders {
            let path = if folder.is_empty() {
                file
            } else {
                format!("{folder}/{file}")
            };
            crate::util::write_if_changed(&paths::fs_path(self.root(), &path), svg.as_bytes())?;
        }
        self.notify(crate::library::ChangeKind::Document, Some(rel));
        Ok(())
    }

    /// Cards made from strokes on a page, with where they are on it.
    pub fn page_card_marks(&self, notebook: &str, page: &str) -> Result<Vec<PageCardMark>> {
        let book_path = self
            .list_notebooks()?
            .into_iter()
            .find(|n| n.kind == NotebookKind::Ink && n.id == notebook)
            .map(|n| n.path)
            .ok_or_else(|| Error::NotFound(format!("notebook {notebook}")))?;
        let mut out = Vec::new();
        for (path, cards) in self.all_file_cards()? {
            if !cards
                .parsed
                .blocks
                .iter()
                .any(|b| b.question.contains("![[") || b.answer.contains("![["))
            {
                continue;
            }
            let Ok((note, _)) = self.deck_note(&path) else {
                continue;
            };
            let live: BTreeMap<&str, ()> = cards.ids.iter().map(|a| (a.id.as_str(), ())).collect();
            for a in note.card_anchors() {
                if !live.contains_key(a.id.as_str()) {
                    continue;
                }
                let Some(src) = a
                    .source
                    .and_then(|s| serde_json::from_str::<CardSource>(&s).ok())
                else {
                    continue;
                };
                for (side, s) in [("question", src.q), ("answer", src.a)] {
                    if let Some(s) = s
                        && s.book == book_path
                        && s.page == page
                    {
                        out.push(PageCardMark {
                            deck_file: path.clone(),
                            block: a.id.clone(),
                            side: side.to_owned(),
                            bbox: s.bbox,
                        });
                    }
                }
            }
        }
        Ok(out)
    }
}

/// A question and its answer found on a Cornell page.
#[derive(Clone, Debug, PartialEq)]
pub struct CornellBlock {
    pub question: InkSelection,
    pub answer: InkSelection,
}

/// Splits a Cornell page into cards (LRN-06 step 7): each block of strokes
/// in the cue column (left, or right on a mirrored page) is a question;
/// the strokes in the notes column from its top to the next block's top
/// are its answer. Blocks are separated by at least one line height of
/// space. `cue` is the cue column's share of the page width (0.3 on the
/// usual template); strokes below `summary` (share of the height, 1 for
/// none) belong to the summary and are left out.
#[allow(clippy::too_many_arguments)]
pub fn cornell_blocks(
    notebook: &str,
    page: &str,
    strokes: &[StrokeView],
    width: f64,
    height: f64,
    cue: f64,
    summary: f64,
    rtl: bool,
) -> Vec<CornellBlock> {
    let split = width * cue.clamp(0.05, 0.95);
    let bottom = height * summary.clamp(0.1, 1.0);
    let center_x = |s: &StrokeView| (s.bbox[0] + s.bbox[2]) / 2.0;
    let in_cue = |s: &StrokeView| {
        if rtl {
            center_x(s) > width - split
        } else {
            center_x(s) < split
        }
    };
    let mut cue_strokes: Vec<&StrokeView> = strokes
        .iter()
        .filter(|s| s.bbox[1] < bottom && in_cue(s))
        .collect();
    cue_strokes.sort_by(|a, b| a.bbox[1].total_cmp(&b.bbox[1]));
    // Blocks: a gap of a line height between one stroke's bottom and the
    // next stroke's top starts a new one.
    let gap = crate::template::LINE_SPACING;
    let mut blocks: Vec<Vec<&StrokeView>> = Vec::new();
    let mut bottom_of_block = f64::MIN;
    for s in cue_strokes {
        if blocks.is_empty() || s.bbox[1] - bottom_of_block >= gap {
            blocks.push(Vec::new());
            bottom_of_block = f64::MIN;
        }
        bottom_of_block = bottom_of_block.max(s.bbox[3]);
        if let Some(b) = blocks.last_mut() {
            b.push(s);
        }
    }
    let tops: Vec<f64> = blocks
        .iter()
        .map(|b| b.iter().map(|s| s.bbox[1]).fold(f64::MAX, f64::min))
        .collect();
    let views = |list: &[&StrokeView]| -> (Vec<String>, [f64; 4]) {
        let owned: Vec<StrokeView> = list.iter().map(|s| (*s).clone()).collect();
        (
            owned.iter().map(|s| s.id.as_str().to_owned()).collect(),
            strokes_bbox(&owned).unwrap_or_default(),
        )
    };
    let mut out = Vec::new();
    for (i, block) in blocks.iter().enumerate() {
        let top = tops[i];
        let next = tops.get(i + 1).copied().unwrap_or(bottom);
        let answer: Vec<&StrokeView> = strokes
            .iter()
            .filter(|s| !in_cue(s) && s.bbox[1] < bottom)
            .filter(|s| {
                let cy = (s.bbox[1] + s.bbox[3]) / 2.0;
                cy >= top - gap / 2.0 && cy < next - gap / 2.0
            })
            .collect();
        if answer.is_empty() {
            continue;
        }
        let (qs, qb) = views(block);
        let (a_s, ab) = views(&answer);
        out.push(CornellBlock {
            question: InkSelection {
                notebook: notebook.to_owned(),
                page: page.to_owned(),
                strokes: qs,
                bbox: qb,
                png: None,
            },
            answer: InkSelection {
                notebook: notebook.to_owned(),
                page: page.to_owned(),
                strokes: a_s,
                bbox: ab,
                png: None,
            },
        });
    }
    out
}

impl Library {
    /// The cards a Cornell page gives, to preview before making them.
    pub fn cornell_cards(
        &self,
        notebook: &str,
        page: &str,
        cue: f64,
        summary: f64,
    ) -> Result<Vec<CornellBlock>> {
        let info = self.page_info(notebook, page)?;
        Ok(cornell_blocks(
            notebook,
            page,
            &info.strokes,
            info.width,
            info.height,
            cue,
            summary,
            info.rtl,
        ))
    }
}
