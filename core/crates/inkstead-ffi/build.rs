// SPDX-License-Identifier: GPL-3.0-or-later

fn main() {
    // Crash reports name the core by its GNU build id (debug_meta, PLT-14),
    // and the symbol scripts file it under the same id; rustc doesn't ask
    // the linker for one on Android.
    let os = std::env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();
    if os == "android" || os == "linux" {
        println!("cargo:rustc-cdylib-link-arg=-Wl,--build-id=sha1");
    }
}
