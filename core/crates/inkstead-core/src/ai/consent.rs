// SPDX-License-Identifier: GPL-3.0-or-later

//! Consent for external engines (AUD-20 step 2). Consent is kept in memory
//! on each device: another device of the same library asks again.

use std::collections::HashSet;

use super::config::ConsentMode;

#[derive(Debug, Default)]
pub struct ConsentState {
    /// "Ask once per session": given until the app goes to the background.
    session: bool,
    /// "Ask once per note": notes the user approved while the app runs.
    notes: HashSet<String>,
}

impl ConsentState {
    /// Whether sending text from `paths` needs no new question.
    pub fn covers(&self, mode: ConsentMode, paths: &[String]) -> bool {
        match mode {
            ConsentMode::Request => false,
            ConsentMode::Session => self.session,
            ConsentMode::Note => !paths.is_empty() && paths.iter().all(|p| self.notes.contains(p)),
        }
    }

    /// The user pressed "Send".
    pub fn grant(&mut self, mode: ConsentMode, paths: &[String]) {
        match mode {
            ConsentMode::Request => {}
            ConsentMode::Session => self.session = true,
            ConsentMode::Note => self.notes.extend(paths.iter().cloned()),
        }
    }

    pub fn end_session(&mut self) {
        self.session = false;
    }
}
