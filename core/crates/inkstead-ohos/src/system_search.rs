// SPDX-License-Identifier: GPL-3.0-or-later

//! "Titles in system search" (ORG-08, Q-ORG-10), per library and synced. HarmonyOS has no system
//! search index, so nothing is indexed there; the switch reads and syncs the same on every device.

use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, to_js_error};

#[napi]
impl InkLibrary {
    #[napi]
    pub fn system_search_on(&self) -> bool {
        self.inner.system_search_on()
    }

    #[napi]
    pub fn set_system_search_on(&self, on: bool) -> Result<()> {
        self.inner.set_system_search_on(on).map_err(to_js_error)
    }
}
