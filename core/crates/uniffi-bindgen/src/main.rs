// SPDX-License-Identifier: GPL-3.0-or-later

//! `cargo run -p uniffi-bindgen -- generate --library <lib> --language swift --out-dir <dir>`
//! Kept in its own crate so the bindgen dependencies never end up in the
//! app libraries.

fn main() {
    uniffi::uniffi_bindgen_main()
}
