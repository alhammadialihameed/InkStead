// SPDX-License-Identifier: GPL-3.0-or-later

//! With the `whisper` feature: compiles `csrc/whisper_shim.c` and links
//! the static whisper.cpp libraries. Their folder (with `include/` and
//! `lib/`, as `scripts/build-whisper.sh` writes it) comes from
//! `WHISPER_DIR_<target>` (the target triple with `-` as `_`) or
//! `WHISPER_DIR`. Without the feature this does nothing.

use std::env;
use std::path::PathBuf;

fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    println!("cargo:rerun-if-changed=csrc/whisper_shim.c");
    println!("cargo:rerun-if-env-changed=WHISPER_DIR");
    if env::var_os("CARGO_FEATURE_WHISPER").is_none() {
        return;
    }
    let target = env::var("TARGET").unwrap_or_default();
    let per_target = format!("WHISPER_DIR_{}", target.replace('-', "_"));
    println!("cargo:rerun-if-env-changed={per_target}");
    let Some(dir) = env::var_os(&per_target).or_else(|| env::var_os("WHISPER_DIR")) else {
        panic!(
            "the whisper feature needs WHISPER_DIR (or {per_target}): run scripts/build-whisper.sh"
        );
    };
    let dir = PathBuf::from(dir);
    cc::Build::new()
        .file("csrc/whisper_shim.c")
        .include(dir.join("include"))
        .warnings(true)
        .compile("inkstead_whisper_shim");
    let lib = dir.join("lib");
    println!("cargo:rustc-link-search=native={}", lib.display());
    // whisper first, then the ggml backends, then ggml-base and ggml.
    let mut libs: Vec<String> = std::fs::read_dir(&lib)
        .map(|entries| {
            entries
                .filter_map(|e| e.ok())
                .filter_map(|e| e.file_name().to_str().map(str::to_owned))
                .filter_map(|n| n.strip_prefix("lib")?.strip_suffix(".a").map(str::to_owned))
                .filter(|n| n == "whisper" || n.starts_with("ggml"))
                .collect()
        })
        .unwrap_or_default();
    let rank = |n: &str| match n {
        "whisper" => 0,
        "ggml" => 3,
        "ggml-base" => 2,
        _ => 1,
    };
    libs.sort_by_key(|n| (rank(n), n.clone()));
    for name in &libs {
        println!("cargo:rustc-link-lib=static={name}");
    }
    if target.contains("apple") {
        println!("cargo:rustc-link-lib=c++");
        for fw in ["Foundation", "Accelerate", "Metal", "MetalKit"] {
            println!("cargo:rustc-link-lib=framework={fw}");
        }
    } else if target.contains("android") || target.contains("ohos") {
        // Built with the static libc++ (see scripts/build-whisper.sh).
        println!("cargo:rustc-link-lib=static=c++_static");
        println!("cargo:rustc-link-lib=static=c++abi");
    } else {
        println!("cargo:rustc-link-lib=stdc++");
    }
}
