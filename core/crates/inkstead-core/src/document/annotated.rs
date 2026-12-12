// SPDX-License-Identifier: GPL-3.0-or-later
use super::*;
use serde::{Deserialize, de::IgnoredAny};
use std::collections::BTreeSet;

// Inspect the arrays without decoding point streams or creating page editors.
#[derive(Deserialize)]
struct Marks {
    #[serde(default)]
    strokes: Vec<IgnoredAny>,
    #[serde(default)]
    objects: Vec<IgnoredAny>,
}

impl Marks {
    fn present(&self) -> bool {
        !self.strokes.is_empty() || !self.objects.is_empty()
    }
}

// Save only the presence bit and file stamp, in the app-private cache.
// A copied library or an external edit falls back to the file, never
// populating the cache during a query.
fn stamp(path: &Path) -> Option<String> {
    let meta = fs::metadata(path).ok()?;
    let nanos = meta
        .modified()
        .ok()?
        .duration_since(std::time::UNIX_EPOCH)
        .ok()?
        .as_nanos();
    Some(format!("{}-{nanos}", meta.len()))
}

pub(crate) fn remember_marks(cache: &Cache, path: &Path, bytes: &[u8]) {
    if path.extension().is_some_and(|e| e == "inkj")
        && let Some(id) = path.file_stem().and_then(|s| s.to_str())
        && page_of_ink_id(id).is_some()
        && let Some(stamp) = stamp(path)
        && let Ok(marks) = serde_json::from_slice::<Marks>(bytes)
    {
        let _ = cache.set(
            &format!("pdf.marks:{id}"),
            format!("{stamp}:{}", marks.present()).as_bytes(),
        );
    }
}

fn saved_marks(cache: &Cache, path: PathBuf, id: &str) -> Result<bool> {
    if let Some(stamp) = stamp(&path)
        && let Some(saved) = cache.get_str(&format!("pdf.marks:{id}"))
        && let Some((old, flag)) = saved.split_once(':')
        && old == stamp
        && let Ok(present) = flag.parse::<bool>()
    {
        return Ok(present);
    }
    let bytes = crate::vault::files::read_file(&path)?;
    let marks: Marks =
        serde_json::from_slice(&bytes).map_err(|source| Error::Json { path, source })?;
    Ok(marks.present())
}

impl Document {
    /// Zero-based PDF pages with Inkstead annotations or ink, excluding empty
    /// companion pages, bookmarks and inserted notebook pages.
    pub fn annotated_pages(&self) -> Result<Vec<u32>> {
        let count = self.pdf()?.page_count();
        self.log.require_document_write(&ann_doc_id(&self.item))?;
        let mut pages: BTreeSet<_> = lock(&self.ann)
            .annotations()
            .into_iter()
            .filter_map(|a| a.page)
            .collect();
        let dir = companion(&self.abs(), ".ink");
        let ink = lock(&self.ink).clone();
        let book = ink.as_ref().map(|b| lock(b));
        let entries = if let Some(nb) = &book {
            nb.pages()
        } else {
            let path = dir.join(BOOK_FILE);
            match crate::vault::files::read_file(&path) {
                Ok(bytes) => crate::book::BookFile::parse(&bytes, &path)?.pages,
                Err(Error::Io { source, .. }) if source.kind() == std::io::ErrorKind::NotFound => {
                    vec![]
                }
                Err(e) => return Err(e),
            }
        };
        for entry in entries.into_iter().filter(|e| e.deleted_at.is_none()) {
            let Some(index) = page_of_ink_id(entry.id.as_str()) else {
                continue;
            };
            if pages.contains(&index) || (count != 0 && index >= count) {
                continue;
            }
            self.log
                .require_document_write(&crate::doc::page::page_doc_id(&entry.id))?;
            let marked = if let Some(ed) = book.as_ref().and_then(|b| b.cached_editor(&entry.id)) {
                let ed = lock(&ed);
                ed.page().stroke_count() != 0 || !ed.page().objects().is_empty()
            } else {
                let path = dir.join(format!("{}.inkj", entry.id));
                saved_marks(&self.cache, path, entry.id.as_str())?
            };
            if marked {
                pages.insert(index);
            }
        }
        Ok(pages
            .into_iter()
            .filter(|&p| count == 0 || p < count)
            .collect())
    }
}
