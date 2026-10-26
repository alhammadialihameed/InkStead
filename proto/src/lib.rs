// SPDX-License-Identifier: MIT OR Apache-2.0

//! Messages of the Inkstead sync protocol, version 1.
//!
//! Generated from `proto/sync.proto` by `tests/generated.rs`; do not edit
//! `src/inkstead.sync.v1.rs` by hand. Run
//! `INKSTEAD_REGENERATE=1 cargo test --test generated` after changing the
//! `.proto` file. The prose specification is `docs/sync-protocol.md`.

#![allow(clippy::all, missing_docs)]

/// Version 1 of the protocol.
pub mod v1 {
    include!("inkstead.sync.v1.rs");
}

pub mod signing;

pub use prost::Message;

/// The protocol version this crate describes.
pub const PROTOCOL_VERSION: u32 = 1;
