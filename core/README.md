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

The tests cover stroke outlines (widths per pen, pressure simulation, tilt, loops, transforms, speed), the erasers, lasso, transforms and 1,000-step undo/redo, page operations, templates, bookmarks, SVG previews, the pen box, ids, order keys, point encodings, the `.inkj` and `book.json` round trip (byte for byte), the CRDT log (torn and damaged records), opening a library, listing, creating notebooks and notes, adding, erasing, recoloring and moving strokes, saving and reloading, importing files when the log is missing, keeping unknown fields, and two devices editing apart and merging (strokes, a concurrent move and recolor, new pages, a title change, and a Markdown note), ending with byte-identical files on both.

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

## API added in M1

Same naming rules (Swift and Kotlin camelCase; ArkTS through `crates/inkstead-ohos/index.d.ts`). Records: `PenTool` (`ballpoint`, `fountain`, `pencil`, `highlighter`), `InkPoint`, `StrokeStyle`, `StrokeView`, `Rect`, `PageSummary`, `PenPreset`, `PageChange`, `Affine`.

| Call | What it does |
|---|---|
| `stroke_outline(style, points) -> [f32]` | Outline of the stroke being drawn, from the points so far. Equal to the committed stroke's outline for the same points. |
| `builtin_templates() -> [String]` | `blank`, `lined`, `dotted`, `grid`. |
| `InkLibrary.open_notebook(id) -> InkNotebook` | Throws `NotFound` for an unknown id. |
| `InkLibrary.pen_presets()`, `set_pen_presets(list)` | The pen box. Six defaults until it is first saved; at most 24; new presets pass an empty id. |
| `InkNotebook.id()`, `title()`, `pages()` | `pages()` lists the pages that are not deleted, in order. |
| `InkNotebook.add_page(at, template)`, `move_page(from, to)`, `duplicate_page(id)`, `delete_page(id)`, `set_template(id, template)`, `set_bookmark(id, on)` | Page operations; each writes `book.json`. Positions count from 0. |
| `InkNotebook.open_page(id) -> InkPage` | Opening the same page twice gives objects sharing one state. |
| `InkNotebook.page_svg(id) -> String` | The saved SVG preview (written first if missing). |
| `InkPage.summary()`, `strokes()` | Strokes in draw order, highlights first. |
| `InkPage.add_stroke(style, points) -> StrokeView` | Commits a stroke. |
| `InkPage.erase_strokes_at(path, radius)`, `erase_partial(path, radius)` | Whole-stroke and precise eraser for one eraser motion (radius in pt). |
| `InkPage.select_lasso(polygon) -> [String]` | Strokes with at least 60 % of their points inside. |
| `InkPage.transform(ids, m)`, `delete(ids)` | Lasso edits. Call `transform` once when the gesture ends. |
| `InkPage.undo()`, `redo()`, `can_undo()`, `can_redo()` | Per page, in memory, unlimited (oldest steps go above 64 MB). |
| `InkPage.save()` | Writes the CRDT log, the `.inkj` and the `.svg`. Call it debounced, off the main thread, and when the app pauses. |

Conventions:

- `InkPoint`: `x`, `y` in pt from the top left; `pressure` 0 to 1 (negative or NaN when the pen has none); `altitude` in radians, 0 flat to pi/2 upright (negative or NaN when unknown); `azimuth` in radians clockwise from the page's +x axis (NaN when unknown); `t_ms` since the stroke started. The core rounds to the file's units before computing anything, so live and stored strokes match.
- `StrokeView.outline` is a closed polygon `x0, y0, x1, y1, ...` in page pt. Fill it with the nonzero winding rule in `style.color` at `opacity` (on top of the color's alpha). The pencil grain is the app's job.
- Every edit, eraser motion and transform is one undo step and returns a `PageChange`: remove `removed`, then draw `added`. A moved stroke is in both.
- Stroke geometry, template geometry and the SVG preview are specified in [ink-format.md](../docs/formats/ink-format.md#stroke-geometry-formula-1) and [library-format.md](../docs/formats/library-format.md#templates).

Errors as in M0. `InkPage` methods other than `add_stroke`, `summary` and `save` do not throw; ids that are not on the page are ignored.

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

## What the core adds in M1

- Stroke outlines per pen (pressure, tilt, speed, smoothing, tapers), about 0.2 ms for 1,000 points in a release build.
- A page editor that keeps outlines in memory and does the erasers, lasso selection, transforms, deletion and undo/redo, one Yrs transaction per step.
- Page operations (insert, move, duplicate, soft delete), templates, bookmarks and SVG previews.
- The pen box in the library's `settings` document.

Not yet: the manifest and stable note ids, external-change detection, compaction, sync transport, restoring deleted pages, notebook-wide undo, and the JSON Schemas.
