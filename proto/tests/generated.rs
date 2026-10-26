// SPDX-License-Identifier: MIT OR Apache-2.0

//! Checks that `src/inkstead.sync.v1.rs` matches `sync.proto`. With
//! `INKSTEAD_REGENERATE=1` it rewrites the file instead.

use std::path::PathBuf;

#[test]
fn generated_code_is_current() {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let fds = protox::compile([root.join("sync.proto")], [&root]).expect("compile sync.proto");
    let out = tempdir();
    prost_build::Config::new()
        .out_dir(&out)
        .compile_fds(fds)
        .expect("generate Rust code");
    let fresh = std::fs::read_to_string(out.join("inkstead.sync.v1.rs")).expect("read generated");
    let committed_path = root.join("src/inkstead.sync.v1.rs");
    if std::env::var_os("INKSTEAD_REGENERATE").is_some() {
        std::fs::write(&committed_path, &fresh).expect("write generated");
        return;
    }
    let committed = std::fs::read_to_string(&committed_path).unwrap_or_default();
    assert!(
        committed == fresh,
        "src/inkstead.sync.v1.rs is out of date; run INKSTEAD_REGENERATE=1 cargo test --test generated"
    );
}

fn tempdir() -> PathBuf {
    let dir = std::env::temp_dir().join(format!("inkstead-proto-gen-{}", std::process::id()));
    std::fs::create_dir_all(&dir).expect("temp dir");
    dir
}
