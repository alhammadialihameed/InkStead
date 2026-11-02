// SPDX-License-Identifier: GPL-3.0-or-later

//! With the `whisper` feature: compiles `csrc/whisper_shim.c` and links
//! the static whisper.cpp libraries. Their folder (with `include/` and
//! `lib/`, as `scripts/build-whisper.sh` writes it) comes from
//! `WHISPER_DIR_<target>` (the target triple with `-` as `_`) or
//! `WHISPER_DIR`. The `llama` feature does the same for llama.cpp with
//! `csrc/llama_shim.c`, `scripts/build-llama.sh` and `LLAMA_DIR`. Without
//! the features this does nothing.

use std::env;
use std::path::PathBuf;

/// One of the ggml-based engines: its feature, the variable that names
/// its folder, the shim and its main library.
struct Engine {
    feature: &'static str,
    dir_var: &'static str,
    script: &'static str,
    shim: &'static str,
    lib: &'static str,
}

const ENGINES: [Engine; 2] = [
    Engine {
        feature: "CARGO_FEATURE_WHISPER",
        dir_var: "WHISPER_DIR",
        script: "scripts/build-whisper.sh",
        shim: "whisper_shim",
        lib: "whisper",
    },
    Engine {
        feature: "CARGO_FEATURE_LLAMA",
        dir_var: "LLAMA_DIR",
        script: "scripts/build-llama.sh",
        shim: "llama_shim",
        lib: "llama",
    },
];

fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    let target = env::var("TARGET").unwrap_or_default();
    let on: Vec<&Engine> = ENGINES
        .iter()
        .filter(|e| {
            println!("cargo:rerun-if-changed=csrc/{}.c", e.shim);
            println!("cargo:rerun-if-env-changed={}", e.dir_var);
            env::var_os(e.feature).is_some()
        })
        .collect();
    if on.is_empty() {
        return;
    }
    // Each build brings its own copy of ggml, and two copies of one static
    // library cannot be linked into one core.
    if on.len() > 1 {
        panic!(
            "the whisper and llama features each link their own ggml; turn on one of them \
             until both are built against one ggml"
        );
    }
    let engine = on[0];
    let per_target = format!("{}_{}", engine.dir_var, target.replace('-', "_"));
    println!("cargo:rerun-if-env-changed={per_target}");
    let Some(dir) = env::var_os(&per_target).or_else(|| env::var_os(engine.dir_var)) else {
        panic!(
            "the {} feature needs {} (or {per_target}): run {}",
            engine.lib, engine.dir_var, engine.script
        );
    };
    let dir = PathBuf::from(dir);
    cc::Build::new()
        .file(format!("csrc/{}.c", engine.shim))
        .include(dir.join("include"))
        .warnings(true)
        .compile(&format!("inkstead_{}", engine.shim));
    let lib = dir.join("lib");
    println!("cargo:rustc-link-search=native={}", lib.display());
    // The engine first, then the ggml backends, then ggml-base and ggml.
    let mut libs: Vec<String> = std::fs::read_dir(&lib)
        .map(|entries| {
            entries
                .filter_map(|e| e.ok())
                .filter_map(|e| e.file_name().to_str().map(str::to_owned))
                .filter_map(|n| n.strip_prefix("lib")?.strip_suffix(".a").map(str::to_owned))
                .filter(|n| n == engine.lib || n.starts_with("ggml"))
                .collect()
        })
        .unwrap_or_default();
    let rank = |n: &str| match n {
        n if n == engine.lib => 0,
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
