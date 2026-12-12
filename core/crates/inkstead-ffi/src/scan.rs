// SPDX-License-Identifier: GPL-3.0-or-later

use crate::core::scan;

#[derive(uniffi::Record)]
pub struct ScanBoundary {
    pub corners: Vec<f32>,
    pub sharp: bool,
    pub fold: Option<f32>,
}

#[uniffi::export]
pub fn scan_boundary(gray: Vec<u8>, width: u32, height: u32, book: bool) -> Option<ScanBoundary> {
    scan::detect(&gray, width as usize, height as usize, book).map(|p| ScanBoundary {
        corners: p.corners.to_vec(),
        sharp: p.sharp,
        fold: p.fold,
    })
}

#[uniffi::export]
pub fn scan_colour(mut pixels: Vec<u8>, board: bool) -> Vec<u8> {
    scan::colour(&mut pixels, board);
    pixels
}
