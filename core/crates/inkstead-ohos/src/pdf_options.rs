// SPDX-License-Identifier: GPL-3.0-or-later

//! The options of a notebook's PDF export, from what the app sends to what the core takes. Without N-API, so they are
//! tested on any host (tests/pdf_options.rs).

use inkstead_core::pdf::notebook::PdfOptions;
use inkstead_core::{LayerId, PageId};

/// The switches of `exportPdfWith`.
#[derive(Clone, Copy, Debug)]
pub struct PdfSwitches {
    pub tape: bool,
    pub template: bool,
    pub bookmarks: bool,
    pub links: bool,
    pub recognized_text: bool,
}

/// `exportPdf`: without links or hidden text. The error is an id that isn't one.
pub fn plain(page_ids: &[String], layer_ids: &[String], tape: bool) -> Result<PdfOptions, String> {
    Ok(PdfOptions::plain(
        pages(page_ids)?,
        layers(layer_ids)?,
        tape,
    ))
}

/// `exportPdfWith`: every option of the export sheet.
pub fn chosen(
    page_ids: &[String],
    layer_ids: &[String],
    on: PdfSwitches,
) -> Result<PdfOptions, String> {
    Ok(PdfOptions {
        pages: pages(page_ids)?,
        layers: layers(layer_ids)?,
        tape: on.tape,
        template: on.template,
        bookmarks: on.bookmarks,
        links: on.links,
        recognized_text: on.recognized_text,
    })
}

fn pages(ids: &[String]) -> Result<Vec<PageId>, String> {
    ids.iter()
        .map(|id| PageId::parse(id).map_err(|e| e.to_string()))
        .collect()
}

fn layers(ids: &[String]) -> Result<Vec<LayerId>, String> {
    ids.iter()
        .map(|id| LayerId::parse(id).map_err(|e| e.to_string()))
        .collect()
}
