// SPDX-License-Identifier: GPL-3.0-or-later
use super::*;
use crate::{
    Error,
    ink::svg::{self, Drawable},
    pdf::notebook::PdfOptions,
};

impl Notebook {
    /// Area is x, y, width, height in points. None fits content with a 36 pt border.
    /// Background means the board's paper color, transparent otherwise.
    pub fn export_whiteboard(
        &self,
        id: &PageId,
        area: Option<[f64; 4]>,
        background: bool,
        format: &str,
    ) -> Result<Vec<u8>> {
        if self.log.vault().book_closed(self.id().as_str()) {
            return Err(Error::Locked);
        }
        self.log
            .require_document_write(&crate::doc::notebook::book_doc_id(self.id()))?;
        self.log
            .require_document_write(&crate::doc::page::page_doc_id(id))?;
        if self.page_summary(id)?.kind != SIZE {
            return Err(Error::InvalidArgument("expected a whiteboard".into()));
        }
        let editor = if let Some(editor) = self.cached_editor(id) {
            editor
        } else {
            let (_, entry) = self.live_entry(id)?;
            let page =
                crate::doc::page::Page::snapshot(self.log.clone(), id.clone(), self.page_path(id))?;
            let mut editor = PageEditor::new(
                page,
                entry.template.as_deref().unwrap_or("blank"),
                self.is_rtl(),
            );
            editor.set_layers(self.layer_states(id));
            editor.set_paper_color(crate::paper::color_of(&entry));
            std::sync::Arc::new(std::sync::Mutex::new(editor))
        };
        let ed = editor.lock().unwrap_or_else(|e| e.into_inner());
        let rect = area.unwrap_or_else(|| {
            let [x, y, r, b] = ed.content_bounds().unwrap_or([0., 0., 595.28, 841.89]);
            [x - 36., y - 36., r - x + 72., b - y + 72.]
        });
        let [x, y, w, h] = rect;
        if !rect.iter().all(|n| n.is_finite())
            || w < 0.01
            || h < 0.01
            || w > EXTENT + 144.
            || h > EXTENT + 144.
            || x.abs() > LIMIT + 144.
            || y.abs() > LIMIT + 144.
        {
            return Err(Error::InvalidArgument("invalid whiteboard area".into()));
        }
        match format {
            "pdf" => self.pdf_region(
                &PdfOptions {
                    pages: vec![id.clone()],
                    tape: true,
                    ..Default::default()
                },
                Some(crate::pdf::notebook::BoardRegion {
                    editor: &ed,
                    area: rect,
                    background,
                }),
            ),
            "png" => {
                let mut out = format!(
                    r#"<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{x} {y} {w} {h}">"#
                );
                if background {
                    let color = ed.paper_color().unwrap_or("#FFFFFF");
                    out.push_str(&format!(
                        r#"<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{color}"/>"#
                    ));
                }
                let views = ed.visible_strokes();
                let objects = ed.visible_objects();
                for item in ed.draw_order(&views, &objects) {
                    match item {
                        Drawable::Stroke(s) => svg::write_stroke(&mut out, s),
                        Drawable::Object(o) => svg::write_object(&mut out, o),
                    }
                }
                drop(ed);
                out.push_str("</svg>");
                let scale = (8192.0 / w.max(h)).min(1.0) as f32;
                let png = crate::render::svg_to_png_in(&out, scale, Some(&self.dir()));
                if png.is_empty() {
                    return Err(Error::InvalidArgument("cannot render board".into()));
                }
                Ok(png)
            }
            _ => Err(Error::InvalidArgument("expected pdf or png".into())),
        }
    }
}
