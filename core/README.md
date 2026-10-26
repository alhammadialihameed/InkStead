# Inkstead core

The Rust core shared by the iPadOS, Android and HarmonyOS apps: the library folder, the ink format and the CRDT document model. The file formats are specified in [docs/formats/ink-format.md](../docs/formats/ink-format.md) and [docs/formats/library-format.md](../docs/formats/library-format.md).

## Crates

| Crate | What |
|---|---|
| `crates/inkstead-core` | Pure Rust. Library on disk, `.inkj` and `book.json`, Yrs documents for notebooks, pages and notes, per-device CRDT log. |
| `crates/inkstead-ffi` | UniFFI bindings (proc-macro style) for Swift and Kotlin. Library name `inkstead_ffi`. |
| `crates/inkstead-ohos` | N-API bindings for ArkTS through ohos-rs (`napi-ohos`). Library name `inkstead_ohos`. |
| `crates/uniffi-bindgen` | The `uniffi-bindgen` command, in its own crate so its dependencies stay out of the app libraries. |

All four are default workspace members. `inkstead-ohos` compiles on Linux and macOS (the N-API symbols are resolved by the HarmonyOS runtime when the library is loaded), so `cargo clippy` checks it everywhere. Its test binary cannot link outside HarmonyOS, so the crate has `test = false`. Building the real `.so` needs the OpenHarmony NDK (see below).

The toolchain is pinned in `rust-toolchain.toml` (Rust 1.97.0). Dependencies are pinned with `=` in the workspace `Cargo.toml`, and `Cargo.lock` is committed.

## Checks

```sh
cd core
cargo fmt --all --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test
```

The tests cover ids, order keys, point encodings, the `.inkj` and `book.json` round trip (byte for byte), the CRDT log (torn and damaged records), opening a library, listing, creating notebooks and notes, adding, erasing, recoloring and moving strokes, saving and reloading, importing files when the log is missing, keeping unknown fields, and two devices editing apart and merging (strokes, a concurrent move and recolor, new pages, a title change, and a Markdown note), ending with byte-identical files on both.

## API exported to the apps (M0)

Swift (module `InksteadCore`, built on the Clang module `InksteadFFI`) and Kotlin (package `org.inkstead.core`):

| Rust | Swift | Kotlin | Throws |
|---|---|---|---|
| `core_version() -> String` | `coreVersion() -> String` | `coreVersion(): String` | no |
| `open_library(path) -> InkLibrary` | `openLibrary(path:) throws -> InkLibrary` | `openLibrary(path): InkLibrary` | yes |
| `open_library_as_device(path, device_id) -> InkLibrary` | `openLibraryAsDevice(path:deviceId:) throws` | `openLibraryAsDevice(path, deviceId)` | yes |
| `new_device_id() -> String` | `newDeviceId()` | `newDeviceId()` | no |
| `InkLibrary.list_notebooks() -> Vec<NotebookSummary>` | `listNotebooks() throws -> [NotebookSummary]` | `listNotebooks(): List<NotebookSummary>` | yes |
| `InkLibrary.create_notebook(title) -> NotebookSummary` | `createNotebook(title:) throws` | `createNotebook(title)` | yes |
| `InkLibrary.id()`, `name()`, `device_id()` | `id()`, `name()`, `deviceId()` | same | no |

- `NotebookSummary` is a record: `id: String`, `title: String`, `kind: NotebookKind`, `modified_ms: i64` (`modifiedMs` in Swift and Kotlin; Unix milliseconds).
- `NotebookKind` is `ink` (a `Name.ink/` notebook) or `markdown` (a `.md` note). `list_notebooks` returns both kinds, newest first.
- Errors are `InksteadError` in Swift and `InksteadException` in Kotlin, with the cases `Io`, `Format`, `NewerVersion`, `NotFound`, `InvalidArgument` and `Sync`. Each carries `detail: String`, a readable English message. In Kotlin the exception's `message` is the generated `detail=<text>`; show `detail` to people.
- `open_library` throws when the folder cannot be created or read (`Io`), when the path is a file (`Io` or `InvalidArgument`), when `.inkstead/library.json` is damaged (`Format`) or newer (`NewerVersion`). It creates the folder and `.inkstead/` when they are missing.
- `list_notebooks` throws only when a folder in the library cannot be listed (`Io`). Damaged notebooks are skipped, not reported.
- `create_notebook` throws on write errors (`Io`).
- `InkLibrary` is thread-safe; calls are serialized inside.
- Device id: apps should call `new_device_id()` once per installation, keep the value in app-private storage and open with `open_library_as_device`. `open_library` falls back to an id stored in `.inkstead/local/device.json`, which is fine for the M0 shells but wrong once a library syncs through a cloud folder.

ArkTS gets the same API through N-API, with camelCase names; see `crates/inkstead-ohos/index.d.ts`. `kind` is the string `"ink"` or `"markdown"`, `modifiedMs` a number, and failures throw an `Error` whose `message` is the detail text.

## Building for the apps

### Swift and Kotlin sources only

```sh
scripts/gen-bindings.sh            # writes target/bindings/{swift,kotlin}
```

It builds the host library and runs `cargo run -p uniffi-bindgen -- generate --library <lib> --language swift|kotlin`. The output is:

- `target/bindings/swift/InksteadCore.swift`, `InksteadFFI.h`, `InksteadFFI.modulemap`
- `target/bindings/kotlin/org/inkstead/core/inkstead_ffi.kt`

### iPadOS and iOS (on a Mac)

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios
scripts/build-apple.sh             # PROFILE=debug for a debug build
```

It builds static libraries for the device (`aarch64-apple-ios`) and the simulator (`aarch64-apple-ios-sim` and `x86_64-apple-ios`, joined with `lipo`) with `IPHONEOS_DEPLOYMENT_TARGET=18.0`, then writes exactly:

- `core/target/apple/InksteadFFI.xcframework`: the static library `libinkstead_ffi.a` per platform, with `InksteadFFI.h` and `module.modulemap` (Clang module `InksteadFFI`) as headers.
- `core/target/apple/swift/InksteadCore.swift`: the generated Swift API. Add it to the app target (or a local Swift package) next to the XCFramework; it does `import InksteadFFI`.

### Android

```sh
cargo install cargo-ndk
rustup target add aarch64-linux-android x86_64-linux-android armv7-linux-androideabi
export ANDROID_NDK_HOME=/path/to/ndk
scripts/build-android.sh ../android/app/src/main/jniLibs
```

It writes `libinkstead_ffi.so` for `arm64-v8a`, `x86_64` and `armeabi-v7a` (API level 29) into the given `jniLibs` folder (default `target/android/jniLibs`) and the Kotlin bindings into `target/android/kotlin/`. The Kotlin code loads the library through JNA: add `net.java.dev.jna:jna:5.18.1@aar` to the app.

The Kotlin bindings were checked in this repository's Linux container: generated from the host library, compiled with Kotlin 2.3.20 against JNA 5.18.1 on the JVM, and called (`coreVersion`, `openLibrary`, `createNotebook`, `listNotebooks`, and an `InksteadException.InvalidArgument` with its `detail`).

### HarmonyOS NEXT

```sh
rustup target add aarch64-unknown-linux-ohos
export OHOS_NDK_HOME=<HarmonyOS SDK>/default/openharmony/native
scripts/build-ohos.sh ../harmony/entry/libs
```

It cross-compiles `inkstead-ohos` with the NDK's clang and sysroot and copies `libinkstead_ohos.so` to `<libs>/arm64-v8a/`. ArkTS imports it as `import core from 'libinkstead_ohos.so'`. `ohrs build` from ohos-rs works as well and also generates type declarations.

## What the core does in M0

- Opens a library folder, creating `.inkstead/library.json` (id, name, format, created).
- Lists notebooks (`*.ink/` with `book.json`) and Markdown notes, skipping hidden entries and PDF or EPUB companions.
- Creates notebooks (one layer, one A4 page) and notes.
- Notebooks, pages and notes are Yrs documents. Adding a stroke is one transaction; erasing, recoloring and moving change separate keys, so concurrent edits merge.
- Saving appends the new changes to `.inkstead/crdt/<device-id>/seg-*.log` and then rewrites `book.json`, `<page>.inkj` or the `.md` file atomically, only when its content changed.
- Reloading replays the logs of all devices. A document with no log records is imported from its file.
- Unknown fields in `.inkj` and `book.json` survive the round trip through the CRDT.

Not yet: the manifest and stable note ids, SVG previews, external-change detection, compaction, sync transport, trash, and the JSON Schemas.
