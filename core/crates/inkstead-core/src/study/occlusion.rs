// SPDX-License-Identifier: GPL-3.0-or-later

//! Occlusion cards (LRN-07): shapes over an image, each shape (or group of
//! shapes with the same id) its own card. In the deck file the image is
//! followed by an `inkstead-occlusion` code block with the shapes in
//! coordinates relative to the image, so Obsidian shows the image and a
//! readable list:
//!
//! ````markdown
//! ![[_media/heart-e5f6.png]]
//! ```inkstead-occlusion
//! mode: hide-all-guess-one
//! masks:
//!   - { id: 1, shape: rect, box: [0.12, 0.3, 0.2, 0.06], label: "Left atrium" }
//!   - { id: 3, shape: path, d: "M0.4 0.7 L0.52 0.71 L0.5 0.8 Z", label: "Apex" }
//! ```
//! ````
//!
//! Tape already on a page (PEN-22) turns into shapes in one go: the image
//! is the page without its tape, each strip a shape.

use crate::edit::StrokeView;
use crate::error::{Error, Result};
use crate::ink::Tool;
use crate::library::Library;
use crate::paths;

use super::cards::{self, CardForm, HIDE_ALL, HIDE_ONE, OcclusionMask};
use super::ink::{InkSelection, MadeCard, slug, strokes_bbox, strokes_svg};

/// The picture an occlusion card covers.
#[derive(Clone, Debug, PartialEq)]
pub enum OcclusionImage {
    /// A PNG the app made (a PDF figure, a photo).
    Png(Vec<u8>),
    /// Strokes lassoed on a page, drawn as SVG by the core (tape left out).
    Selection(InkSelection),
    /// An image already in the library, by item path.
    Existing(String),
}

/// A new occlusion card.
#[derive(Clone, Debug, PartialEq)]
pub struct NewOcclusionCard {
    pub image: OcclusionImage,
    pub masks: Vec<OcclusionMask>,
    /// `hide-all-guess-one` (default) or `hide-one-guess-one`.
    pub mode: String,
    /// The deck file; empty for the notebook's (or `Flashcards/Occlusion.md`).
    pub deck_file: String,
    /// For a name and the default deck when the image is not a selection.
    pub notebook: Option<String>,
}

fn mode_of(m: &str) -> &'static str {
    if m == HIDE_ONE { HIDE_ONE } else { HIDE_ALL }
}

/// Simplifies a freeform outline (Ramer-Douglas-Peucker) to a polygon with
/// at most `tolerance` of deviation.
pub fn simplify(points: &[(f64, f64)], tolerance: f64) -> Vec<(f64, f64)> {
    fn rdp(p: &[(f64, f64)], tol: f64, out: &mut Vec<(f64, f64)>) {
        if p.len() < 3 {
            out.extend_from_slice(&p[..p.len().saturating_sub(1)]);
            return;
        }
        let (a, b) = (p[0], p[p.len() - 1]);
        let (dx, dy) = (b.0 - a.0, b.1 - a.1);
        let len = (dx * dx + dy * dy).sqrt();
        let dist = |q: (f64, f64)| {
            if len == 0.0 {
                ((q.0 - a.0).powi(2) + (q.1 - a.1).powi(2)).sqrt()
            } else {
                ((q.0 - a.0) * dy - (q.1 - a.1) * dx).abs() / len
            }
        };
        let (idx, max) = p[1..p.len() - 1]
            .iter()
            .enumerate()
            .map(|(i, q)| (i + 1, dist(*q)))
            .fold((0, 0.0), |acc, x| if x.1 > acc.1 { x } else { acc });
        if max > tol {
            rdp(&p[..=idx], tol, out);
            rdp(&p[idx..], tol, out);
        } else {
            out.push(a);
        }
    }
    if points.len() < 3 {
        return points.to_vec();
    }
    let mut out = Vec::new();
    rdp(points, tolerance.max(0.0), &mut out);
    out.push(points[points.len() - 1]);
    out.dedup();
    if out.len() > 1 && out.first() == out.last() {
        out.pop();
    }
    out
}

/// A closed path in relative coordinates from a freeform outline in image
/// coordinates of an image `width` × `height`.
pub fn freeform_path(points: &[(f64, f64)], width: f64, height: f64) -> String {
    let w = width.max(1e-9);
    let h = height.max(1e-9);
    let rel: Vec<(f64, f64)> = points
        .iter()
        .map(|(x, y)| ((x / w).clamp(0.0, 1.0), (y / h).clamp(0.0, 1.0)))
        .collect();
    let poly = simplify(&rel, 0.004);
    let mut d = String::new();
    for (i, (x, y)) in poly.iter().enumerate() {
        if i > 0 {
            d.push(' ');
        }
        d.push_str(&format!(
            "{}{} {}",
            if i == 0 { 'M' } else { 'L' },
            round4(*x),
            round4(*y)
        ));
    }
    d.push_str(" Z");
    d
}

fn round4(v: f64) -> String {
    let s = format!("{v:.4}");
    let s = s.trim_end_matches('0').trim_end_matches('.');
    if s.is_empty() {
        "0".into()
    } else {
        s.to_owned()
    }
}

/// Tape strips as rectangles relative to `area` (`[x0, y0, x1, y1]`),
/// numbered in reading order (top to bottom, then along the line; from the
/// right on right-to-left pages).
pub fn tape_masks(strokes: &[StrokeView], area: [f64; 4], rtl: bool) -> Vec<OcclusionMask> {
    let w = (area[2] - area[0]).max(1e-9);
    let h = (area[3] - area[1]).max(1e-9);
    let mut tapes: Vec<&StrokeView> = strokes
        .iter()
        .filter(|s| s.style.tool == Tool::Tape)
        .filter(|s| {
            s.bbox[0] < area[2] && s.bbox[2] > area[0] && s.bbox[1] < area[3] && s.bbox[3] > area[1]
        })
        .collect();
    let row = crate::template::LINE_SPACING;
    tapes.sort_by(|a, b| {
        let ra = (a.bbox[1] / row).floor() as i64;
        let rb = (b.bbox[1] / row).floor() as i64;
        let along = if rtl {
            b.bbox[2].total_cmp(&a.bbox[2])
        } else {
            a.bbox[0].total_cmp(&b.bbox[0])
        };
        ra.cmp(&rb).then(along)
    });
    tapes
        .iter()
        .enumerate()
        .map(|(i, s)| {
            let x0 = ((s.bbox[0] - area[0]) / w).clamp(0.0, 1.0);
            let y0 = ((s.bbox[1] - area[1]) / h).clamp(0.0, 1.0);
            let x1 = ((s.bbox[2] - area[0]) / w).clamp(0.0, 1.0);
            let y1 = ((s.bbox[3] - area[1]) / h).clamp(0.0, 1.0);
            OcclusionMask {
                id: i as u32 + 1,
                shape: "rect".into(),
                rect: [x0, y0, x1 - x0, y1 - y0],
                d: String::new(),
                label: None,
            }
        })
        .collect()
}

impl Library {
    /// Makes an occlusion card and adds it to its deck file.
    pub fn make_occlusion_card(&self, card: &NewOcclusionCard) -> Result<MadeCard> {
        if card.masks.is_empty() {
            return Err(Error::InvalidArgument(
                "an occlusion card needs a shape".into(),
            ));
        }
        let notebook = match &card.image {
            OcclusionImage::Selection(s) => Some(s.notebook.clone()),
            _ => card.notebook.clone(),
        };
        let deck_file = if !card.deck_file.trim().is_empty() {
            card.deck_file.trim().to_owned()
        } else if let Some(nb) = &notebook {
            self.default_deck_file(nb)?
        } else {
            "Flashcards/Occlusion.md".to_owned()
        };
        let deck_name = match &notebook {
            Some(nb) => self.notebook_title(nb)?,
            None => paths::name(&deck_file).trim_end_matches(".md").to_owned(),
        };
        let deck_file = self.ensure_deck(&deck_file, &deck_name)?;
        let embed = match &card.image {
            OcclusionImage::Existing(path) => {
                let rel = paths::normalize(path)?;
                if !paths::fs_path(self.root(), &rel).is_file() {
                    return Err(Error::NotFound(format!("image {rel}")));
                }
                format!("![[{rel}]]")
            }
            OcclusionImage::Png(png) => {
                let file = self.write_media(&deck_file, &slug(&deck_name), "png", png)?;
                format!("![[{file}]]")
            }
            OcclusionImage::Selection(sel) => {
                let info = self.page_info(&sel.notebook, &sel.page)?;
                let picked: Vec<StrokeView> = info
                    .strokes
                    .iter()
                    .filter(|s| s.style.tool != Tool::Tape)
                    .filter(|s| sel.strokes.iter().any(|id| id == s.id.as_str()))
                    .cloned()
                    .collect();
                let Some(bbox) = strokes_bbox(&picked) else {
                    return Err(Error::InvalidArgument("nothing selected".into()));
                };
                let svg = strokes_svg(&picked, bbox, None);
                let stem = format!("{}-p{:03}", slug(&info.title), info.number);
                let file = self.write_media(&deck_file, &stem, "svg", svg.as_bytes())?;
                format!("![[{file}]]")
            }
        };
        let block = cards::format_occlusion(&embed, mode_of(&card.mode), &card.masks);
        let (id, line) = self.append_block(&deck_file, &block)?;
        Ok(MadeCard {
            deck_file,
            block: id,
            line,
        })
    }

    /// Changes the shapes or mode of an occlusion card. Shapes that are
    /// gone take their cards with them; the history stays.
    pub fn set_occlusion_masks(
        &self,
        deck_file: &str,
        block: &str,
        masks: &[OcclusionMask],
        mode: &str,
    ) -> Result<()> {
        let rel = paths::normalize(deck_file)?;
        let cards = self.file_cards(&rel)?;
        let (b, _) = cards
            .parsed
            .blocks
            .iter()
            .zip(&cards.ids)
            .find(|(b, a)| a.id == block && b.form == CardForm::Occlusion)
            .ok_or_else(|| Error::NotFound(format!("occlusion card {block}")))?;
        let range = b.range.clone();
        let new = cards::format_occlusion(&b.question, mode_of(mode), masks);
        self.edit_text(&rel, |text| {
            text.get(range.clone())?;
            let mut t = text.to_owned();
            t.replace_range(range.clone(), &new);
            Some(t)
        })?;
        Ok(())
    }

    /// The tape strips on a page (in `area`, or the whole page) as shapes
    /// relative to that area.
    pub fn page_tape_masks(
        &self,
        notebook: &str,
        page: &str,
        area: Option<[f64; 4]>,
    ) -> Result<Vec<OcclusionMask>> {
        let info = self.page_info(notebook, page)?;
        let area = area.unwrap_or([0.0, 0.0, info.width, info.height]);
        Ok(tape_masks(&info.strokes, area, info.rtl))
    }

    /// "Make occlusion cards from tape": the page without its tape becomes
    /// the image, each strip a shape. `png` is the app's picture of the
    /// page without tape when it has a PDF or pictures behind the ink.
    pub fn occlusion_from_tape(
        &self,
        notebook: &str,
        page: &str,
        deck_file: &str,
        png: Option<Vec<u8>>,
    ) -> Result<MadeCard> {
        let info = self.page_info(notebook, page)?;
        let area = [0.0, 0.0, info.width, info.height];
        let masks = tape_masks(&info.strokes, area, info.rtl);
        if masks.is_empty() {
            return Err(Error::InvalidArgument("no tape on this page".into()));
        }
        let image = match png {
            Some(p) => OcclusionImage::Png(p),
            None => {
                let rest: Vec<StrokeView> = info
                    .strokes
                    .iter()
                    .filter(|s| s.style.tool != Tool::Tape)
                    .cloned()
                    .collect();
                // The whole page, so the shapes line up with it.
                let pattern =
                    crate::template::svg_pattern(&info.template, info.width, info.height, info.rtl);
                let svg = page_without_tape(&rest, info.width, info.height, &pattern);
                let deck = if deck_file.trim().is_empty() {
                    self.default_deck_file(notebook)?
                } else {
                    deck_file.trim().to_owned()
                };
                let deck = self.ensure_deck(&deck, &info.title)?;
                let stem = format!("{}-p{:03}-tape", slug(&info.title), info.number);
                let file = self.write_media(&deck, &stem, "svg", svg.as_bytes())?;
                let folder = paths::parent(&deck);
                OcclusionImage::Existing(if folder.is_empty() {
                    file
                } else {
                    format!("{folder}/{file}")
                })
            }
        };
        self.make_occlusion_card(&NewOcclusionCard {
            image,
            masks,
            mode: HIDE_ALL.into(),
            deck_file: deck_file.to_owned(),
            notebook: Some(notebook.to_owned()),
        })
    }
}

/// A whole page as SVG, without the tape.
fn page_without_tape(strokes: &[StrokeView], width: f64, height: f64, pattern: &str) -> String {
    let n = crate::ink::svg::num_pub;
    let mut out = format!(
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{w}pt\" height=\"{h}pt\" viewBox=\"0 0 {w} {h}\">\n<rect width=\"{w}\" height=\"{h}\" fill=\"{}\"/>\n",
        crate::template::SVG_PAPER_COLOR,
        w = n(width),
        h = n(height)
    );
    if !pattern.is_empty() {
        out.push_str(pattern);
        out.push('\n');
    }
    for s in strokes {
        crate::ink::svg::write_stroke(&mut out, s);
    }
    out.push_str("</svg>\n");
    out
}
