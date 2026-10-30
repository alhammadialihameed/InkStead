// SPDX-License-Identifier: GPL-3.0-or-later

//! Study (M7): flashcards in Markdown (LRN-03), in the syntax of the
//! Obsidian Spaced Repetition plugin.

pub mod cards;
pub mod sr;

pub use cards::{CardForm, CardSyntax, CardWarning, ClozeGap, ParsedBlock, ParsedFile};

#[cfg(test)]
mod tests;
