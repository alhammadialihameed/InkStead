// SPDX-License-Identifier: GPL-3.0-or-later

//! With the `whisper` feature: compiles `csrc/whisper_shim.c` and links
//! the static whisper.cpp libraries. Their folder (with `include/` and
//! `lib/`, as `scripts/build-whisper.sh` writes it) comes from
//! `WHISPER_DIR_<target>` (the target triple with `-` as `_`) or
//! `WHISPER_DIR`. The `llama` feature does the same for llama.cpp with
//! `csrc/llama_shim.c`, `scripts/build-llama.sh` and `LLAMA_DIR`. Both can
//! be on when whisper.cpp was built against llama.cpp's ggml. Without the
//! features this does nothing.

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
    let on: Vec<(&Engine, PathBuf)> = ENGINES
        .iter()
        .filter(|e| {
            println!("cargo:rerun-if-changed=csrc/{}.c", e.shim);
            println!("cargo:rerun-if-env-changed={}", e.dir_var);
            env::var_os(e.feature).is_some()
        })
        .map(|e| (e, engine_dir(e, &target)))
        .collect();
    if on.is_empty() {
        return;
    }
    // A core links one ggml. With both engines on, whisper.cpp must be
    // built against llama.cpp's (WHISPER_GGML=llama scripts/build-whisper.sh),
    // and the ggml libraries come from the llama.cpp folder.
    let ggml_dir = &on.last().expect("one engine at least").1;
    if on.len() > 1 && !ggml_libs(&on[0].1).is_empty() {
        panic!(
            "whisper.cpp in {} brings its own ggml; with the llama feature on too, build it \
             against llama.cpp's: WHISPER_GGML=llama scripts/build-whisper.sh <target>",
            on[0].1.display()
        );
    }
    for (engine, _) in &on {
        let mut build = cc::Build::new();
        build.file(format!("csrc/{}.c", engine.shim)).warnings(true);
        // whisper.h includes ggml.h, which then lives in the llama.cpp folder.
        for (_, dir) in &on {
            build.include(dir.join("include"));
        }
        build.compile(&format!("inkstead_{}", engine.shim));
    }
    // The engines first, then the ggml backends, then ggml-base and ggml.
    for (engine, dir) in &on {
        println!(
            "cargo:rustc-link-search=native={}",
            dir.join("lib").display()
        );
        println!("cargo:rustc-link-lib=static={}", engine.lib);
    }
    let mut libs = ggml_libs(ggml_dir);
    let rank = |n: &str| match n {
        "ggml" => 2,
        "ggml-base" => 1,
        _ => 0,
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
        // Built with the static libc++ (see scripts/build-whisper.sh). Not
        // bundled into the rlib: the NDK's clang finds it in its own
        // sysroot when it links the library.
        println!("cargo:rustc-link-lib=static:-bundle=c++_static");
        println!("cargo:rustc-link-lib=static:-bundle=c++abi");
    } else {
        println!("cargo:rustc-link-lib=stdc++");
    }
}

/// The folder of `engine`'s build for `target`.
fn engine_dir(engine: &Engine, target: &str) -> PathBuf {
    let per_target = format!("{}_{}", engine.dir_var, target.replace('-', "_"));
    println!("cargo:rerun-if-env-changed={per_target}");
    let Some(dir) = env::var_os(&per_target).or_else(|| env::var_os(engine.dir_var)) else {
        panic!(
            "the {} feature needs {} (or {per_target}): run {}",
            engine.lib, engine.dir_var, engine.script
        );
    };
    let dir = PathBuf::from(dir);
    // A rebuilt engine (another version or backend) links again.
    println!("cargo:rerun-if-changed={}", dir.join("lib").display());
    dir
}

/// The ggml libraries in `dir`/lib (`ggml`, `ggml-base`, the backends).
fn ggml_libs(dir: &std::path::Path) -> Vec<String> {
    std::fs::read_dir(dir.join("lib"))
        .map(|entries| {
            entries
                .filter_map(|e| e.ok())
                .filter_map(|e| e.file_name().to_str().map(str::to_owned))
                .filter_map(|n| n.strip_prefix("lib")?.strip_suffix(".a").map(str::to_owned))
                .filter(|n| n.starts_with("ggml"))
                .collect()
        })
        .unwrap_or_default()
}
