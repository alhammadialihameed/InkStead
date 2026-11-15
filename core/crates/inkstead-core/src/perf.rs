// SPDX-License-Identifier: GPL-3.0-or-later

//! Fixed content for performance runs: a long notebook full of handwriting,
//! the same on every device, so scrolling, zooming and opening pages are
//! measured against the same work everywhere (see
//! `docs/perf/measuring.md`).

use crate::error::{Error, Result};
use crate::ids::NotebookId;
use crate::ink::{Color, InkPoint, StrokeStyle, Tool};
use crate::library::{Library, NotebookSummary};

/// The notebook's title; the apps look for it before seeding again.
pub const PERF_NOTEBOOK_TITLE: &str = "Performance notebook";

/// Lines of writing per page, and words per line.
const LINES: usize = 24;
const WORDS: usize = 9;

/// A small deterministic generator, so every device gets the same strokes.
struct Lcg(u64);

impl Lcg {
    fn next(&mut self) -> f64 {
        self.0 = self
            .0
            .wrapping_mul(6_364_136_223_846_793_005)
            .wrapping_add(1_442_695_040_888_963_407);
        (self.0 >> 11) as f64 / (1u64 << 53) as f64
    }
}

/// One handwritten-looking word: loops moving right, 4 ms between samples
/// as from a pen at 240 Hz.
fn word(rng: &mut Lcg, x0: f64, baseline: f64) -> (Vec<InkPoint>, f64) {
    let letters = 2 + (rng.next() * 5.0) as usize;
    let n = letters * 14;
    let height = 7.0 + rng.next() * 4.0;
    let points = (0..n)
        .map(|i| {
            let t = i as f64 / 14.0 * std::f64::consts::TAU;
            let x = x0 + i as f64 * 0.8 + 3.0 * t.cos();
            let y = baseline - height * (0.5 + 0.5 * t.sin()) + 1.5 * (t * 0.31).sin();
            InkPoint::new(x, y, i as u32 * 4)
                .with_pressure(0.45 + 0.2 * (t * 0.5).sin())
                .with_altitude(55.0)
                .with_azimuth(40.0)
        })
        .collect();
    (points, n as f64 * 0.8 + 8.0 + rng.next() * 6.0)
}

/// The strokes of one full page of writing on an A4 page (595 x 842 pt).
pub fn page_of_writing(seed: u64) -> Vec<Vec<InkPoint>> {
    let mut rng = Lcg(seed.wrapping_add(1));
    let mut strokes = Vec::with_capacity(LINES * WORDS);
    for line in 0..LINES {
        let baseline = 90.0 + line as f64 * 30.0;
        let mut x = 48.0 + rng.next() * 10.0;
        for _ in 0..WORDS {
            let (points, advance) = word(&mut rng, x, baseline);
            if x + advance > 560.0 {
                break;
            }
            strokes.push(points);
            x += advance;
        }
    }
    strokes
}

impl Library {
    /// Creates [`PERF_NOTEBOOK_TITLE`] with `pages` pages, each a full page
    /// of handwriting, or returns it when the library already has it.
    pub fn seed_perf_notebook(&self, pages: u32) -> Result<NotebookSummary> {
        if let Some(found) = self
            .list_notebooks()?
            .into_iter()
            .find(|n| n.title == PERF_NOTEBOOK_TITLE)
        {
            return Ok(found);
        }
        let summary = self.create_notebook(PERF_NOTEBOOK_TITLE)?;
        let id =
            NotebookId::parse(&summary.id).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        let notebook = self.open_notebook(&id)?;
        while (notebook.pages().len() as u32) < pages.max(1) {
            notebook.insert_page(usize::MAX, "")?;
        }
        let style = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(26, 26, 26, 255), 1.4);
        for (i, entry) in notebook.pages().iter().enumerate() {
            let editor = notebook.open_editor(&entry.id)?;
            let mut editor = editor.lock().unwrap_or_else(|e| e.into_inner());
            for points in page_of_writing(i as u64) {
                editor.add_stroke(style.clone(), points)?;
            }
            editor.save()?;
        }
        notebook.save()?;
        Ok(self
            .list_notebooks()?
            .into_iter()
            .find(|n| n.id == summary.id)
            .unwrap_or(summary))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_page_is_full_and_the_same_every_time() {
        let a = page_of_writing(3);
        assert!(a.len() > 150, "{} strokes", a.len());
        assert_eq!(a, page_of_writing(3));
        assert_ne!(a, page_of_writing(4));
    }

    #[test]
    fn the_notebook_is_made_once() {
        let dir = tempfile::tempdir().unwrap();
        let library = Library::open(dir.path()).unwrap();
        let first = library.seed_perf_notebook(3).unwrap();
        let again = library.seed_perf_notebook(3).unwrap();
        assert_eq!(first.id, again.id);
        let notebook = library
            .open_notebook(&NotebookId::parse(&first.id).unwrap())
            .unwrap();
        assert_eq!(notebook.pages().len(), 3);
        let editor = notebook.open_editor(&notebook.pages()[2].id).unwrap();
        assert!(editor.lock().unwrap().strokes().len() > 150);
    }
}
