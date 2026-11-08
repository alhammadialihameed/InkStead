// SPDX-License-Identifier: GPL-3.0-or-later

//! Signs a model list (`manifest.json`) for the apps' model downloads.
//!
//! ```text
//! INKSTEAD_MODEL_MANIFEST_SEED=<64 hex digits> \
//!   cargo run -p inkstead-core --example sign_model_manifest -- path/to/manifest.json
//! ```
//!
//! Writes `manifest.json.sig` next to it and prints the public key to build
//! the core with (`INKSTEAD_MODEL_MANIFEST_KEY`). The project's own seed is
//! the owner's; for a test list use the test seed in `tools/models/README.md`.

use std::process::ExitCode;

fn main() -> ExitCode {
    let Some(path) = std::env::args().nth(1) else {
        eprintln!("usage: sign_model_manifest <manifest.json>");
        return ExitCode::FAILURE;
    };
    let seed_hex = std::env::var("INKSTEAD_MODEL_MANIFEST_SEED").unwrap_or_default();
    let seed: Vec<u8> = (0..seed_hex.len() / 2)
        .filter_map(|i| u8::from_str_radix(seed_hex.get(2 * i..2 * i + 2)?, 16).ok())
        .collect();
    let Ok(seed) = <[u8; 32]>::try_from(seed) else {
        eprintln!("INKSTEAD_MODEL_MANIFEST_SEED must be 64 hex digits");
        return ExitCode::FAILURE;
    };
    let json = match std::fs::read(&path) {
        Ok(j) => j,
        Err(e) => {
            eprintln!("{path}: {e}");
            return ExitCode::FAILURE;
        }
    };
    let (sig, public) = inkstead_core::speech::models::sign_manifest(&json, &seed);
    if let Err(e) = std::fs::write(format!("{path}.sig"), &sig) {
        eprintln!("{path}.sig: {e}");
        return ExitCode::FAILURE;
    }
    // The core checks the list it is given before keeping it.
    if let Err(e) = inkstead_core::speech::models::verify_manifest(
        &json,
        &sig,
        &[<[u8; 32]>::try_from(inkstead_core_b64(&public)).unwrap_or([0; 32])],
    ) {
        eprintln!("the list does not verify: {e}");
        return ExitCode::FAILURE;
    }
    println!("INKSTEAD_MODEL_MANIFEST_KEY={public}");
    ExitCode::SUCCESS
}

/// Base64 back to bytes (standard alphabet, with padding).
fn inkstead_core_b64(s: &str) -> Vec<u8> {
    const A: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = Vec::new();
    let mut acc = 0u32;
    let mut bits = 0;
    for c in s.bytes().filter(|c| *c != b'=') {
        let Some(v) = A.iter().position(|a| *a == c) else {
            continue;
        };
        acc = (acc << 6) | v as u32;
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push((acc >> bits) as u8);
        }
    }
    out
}
